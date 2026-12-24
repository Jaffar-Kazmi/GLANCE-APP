"""Calls the inference service (Modal first, the demo laptop container as backup).

The backend sends ONLY the photo, the surface type and a photo id. It sends no patient data.

    INFERENCE_URLS     comma list, tried in order, e.g. "https://xxx.modal.run,http://192.168.1.50:9000"
    INFERENCE_API_KEY  same value as the service has
"""
import base64
import logging
import os

import httpx

log = logging.getLogger("glance.inference_client")

# App / database surface_type  ->  name the inference service uses
MODEL_SURFACE = {"oral_cavity": "oral", "fingernails": "nail", "conjunctiva": "eye"}  # tongue and palm have no model yet


class InferenceError(Exception):
    """The analysis of one photo failed on every service."""


class BadPhotoError(InferenceError):
    """The service answered 4xx: retrying will not help (unreadable photo, wrong key, wrong surface)."""


class InferenceClient:
    def __init__(self, urls=None, api_key=None, connect_timeout=10.0, read_timeout=300.0, transport=None):
        urls = urls if urls is not None else os.environ.get("INFERENCE_URLS", "")
        if isinstance(urls, str):
            urls = [u.strip() for u in urls.split(",") if u.strip()]
        if not urls:
            raise RuntimeError("Set INFERENCE_URLS (comma separated, Modal first, the laptop second).")
        self.urls = [u.rstrip("/") for u in urls]
        self.api_key = api_key if api_key is not None else os.environ["INFERENCE_API_KEY"]
        # A cold Modal start loads the models: allow a long read time.
        self.timeout = httpx.Timeout(connect=connect_timeout, read=read_timeout, write=60.0, pool=10.0)
        self._transport = transport  # for tests

    def infer(self, surface_type, photo_bytes, photo_id):
        """Returns {"block": dict, "heatmaps": {heatmap id: PNG bytes}, "log": dict}.

        The "log" part (it holds the nail margin in g/dL) is for the backend log ONLY. Never send it to the app.
        """
        surface = MODEL_SURFACE.get(surface_type)
        if surface is None:
            raise InferenceError(f"no model for surface_type {surface_type!r}")
        last = None
        for url in self.urls:
            try:
                with httpx.Client(timeout=self.timeout, transport=self._transport) as c:
                    r = c.post(
                        url + "/infer",
                        headers={"X-Inference-Key": self.api_key},
                        data={"surface": surface, "photo_id": str(photo_id)},
                        files={"photo": ("photo.jpg", photo_bytes, "application/octet-stream")},
                    )
            except httpx.HTTPError as e:  # no connection, timeout, ...: try the next service
                last = f"{url}: {type(e).__name__}"
                log.warning("inference service %s not reachable (%s)", url, type(e).__name__)
                continue
            if 400 <= r.status_code < 500:
                raise BadPhotoError(f"{url}: HTTP {r.status_code} {_detail(r)}")
            if r.status_code >= 500:
                last = f"{url}: HTTP {r.status_code}"
                log.warning("inference service %s answered %s", url, r.status_code)
                continue
            j = r.json()
            return {
                "block": j["block"],
                "heatmaps": {k: base64.b64decode(v) for k, v in j["heatmaps"].items()},
                "log": j.get("log", {}),
            }
        raise InferenceError(f"all inference services failed (last: {last})")


def _detail(r):
    try:
        return r.json().get("detail", "")
    except Exception:
        return ""
