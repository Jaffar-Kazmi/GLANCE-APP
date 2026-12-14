import base64
import logging
import struct
import zlib
from abc import ABC, abstractmethod
from typing import Any, Dict

import httpx

from app.core.config import settings

logger = logging.getLogger(__name__)


def _generate_placeholder_png(width: int = 64, height: int = 64) -> bytes:
    """Generates a valid 64x64 RGBA PNG heatmap overlay without external imaging deps."""
    raw_rows = []
    for y in range(height):
        row = bytearray([0])
        for x in range(width):
            dist = ((x - width / 2) ** 2 + (y - height / 2) ** 2) ** 0.5
            intensity = max(0, min(255, int(255 - dist * 6)))
            row.extend([255, max(40, 200 - intensity), 30, 140])
        raw_rows.append(bytes(row))
    raw_data = b"".join(raw_rows)

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack("!IIBBBBB", width, height, 8, 6, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw_data)) + chunk(b"IEND", b"")


class InferenceClient(ABC):
    @abstractmethod
    def run_screening(self, surfaces: Dict[str, bytes]) -> Dict[str, Any]:
        pass


class MockGlanceInferenceClient(InferenceClient):
    """Fallback GLANCE-Net client when external GPU/CPU inference services are not configured."""
    def run_screening(self, surfaces: Dict[str, bytes]) -> Dict[str, Any]:
        num_surfaces = len(surfaces)
        base_uncertainty = round(max(0.08, 0.32 - (num_surfaces * 0.04)), 3)

        predictions = [
            {"condition_code": "ANEMIA", "risk_score": 0.72, "confidence": 0.86},
            {"condition_code": "JAUNDICE", "risk_score": 0.18, "confidence": 0.91},
            {"condition_code": "CYANOSIS", "risk_score": 0.12, "confidence": 0.89},
            {"condition_code": "DEHYDRATION", "risk_score": 0.44, "confidence": 0.78},
            {"condition_code": "PALMAR_ERYTHEMA", "risk_score": 0.15, "confidence": 0.84},
        ]

        surface_outputs = {}
        weight = round(1.0 / max(1, num_surfaces), 3)
        for surface_name in surfaces:
            surface_outputs[surface_name] = {
                "heatmap_png": _generate_placeholder_png(),
                "surface_contribution": weight,
                "surface_uncertainty": round(base_uncertainty + 0.02, 3),
            }

        return {
            "model_version": "glance-fusion-v0.1-mock",
            "risk_level": "Moderate",
            "uncertainty": base_uncertainty,
            "needs_referral": True,
            "predictions": predictions,
            "surfaces": surface_outputs,
        }


class FailoverGlanceInferenceClient(InferenceClient):
    """
    Checks GPU inference endpoint health first; automatically fails over to the
    CPU inference container if the GPU health check or request fails (NFR-8).
    """
    def __init__(self, gpu_url: str | None, cpu_url: str | None, timeout: float = 5.0):
        self.gpu_url = gpu_url.rstrip("/") if gpu_url else None
        self.cpu_url = cpu_url.rstrip("/") if cpu_url else None
        self.timeout = timeout

    def _is_healthy(self, base_url: str) -> bool:
        try:
            resp = httpx.get(f"{base_url}/health", timeout=2.0)
            return resp.status_code == 200
        except Exception as exc:
            logger.warning(f"Inference health check failed for {base_url}: {exc}")
            return False

    def _invoke(self, base_url: str, surfaces: Dict[str, bytes]) -> Dict[str, Any]:
        payload = {
            "surfaces": {
                name: base64.b64encode(img_bytes).decode("ascii")
                for name, img_bytes in surfaces.items()
            }
        }
        resp = httpx.post(f"{base_url}/predict", json=payload, timeout=self.timeout)
        resp.raise_for_status()
        data = resp.json()
        for surface_data in data.get("surfaces", {}).values():
            if isinstance(surface_data.get("heatmap_png"), str):
                surface_data["heatmap_png"] = base64.b64decode(surface_data["heatmap_png"])
        return data

    def run_screening(self, surfaces: Dict[str, bytes]) -> Dict[str, Any]:
        if self.gpu_url and self._is_healthy(self.gpu_url):
            try:
                return self._invoke(self.gpu_url, surfaces)
            except Exception as exc:
                logger.warning(f"GPU inference failed ({exc}); failing over to CPU container.")

        if self.cpu_url and self._is_healthy(self.cpu_url):
            return self._invoke(self.cpu_url, surfaces)

        raise RuntimeError("Both GPU and CPU inference endpoints are unavailable.")


def get_inference_client() -> InferenceClient:
    if settings.GPU_INFERENCE_URL or settings.CPU_INFERENCE_URL:
        return FailoverGlanceInferenceClient(
            gpu_url=settings.GPU_INFERENCE_URL,
            cpu_url=settings.CPU_INFERENCE_URL,
            timeout=settings.INFERENCE_TIMEOUT_SECONDS,
        )
    return MockGlanceInferenceClient()
