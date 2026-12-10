import io
import json
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path
from typing import Dict, Optional

import numpy as np
import onnxruntime as ort
from PIL import Image, ImageOps, UnidentifiedImageError

from app.core.config import settings

# Maps DB SurfaceTypeEnum values & aliases -> model class names in validator_config.json
SURFACE_TO_MODEL_CLASS: Dict[str, str] = {
    "palm": "palm",
    "fingernails": "nail",
    "nail": "nail",
    "tongue": "tongue",
    "conjunctiva": "eye",
    "eye": "eye",
    "oral_cavity": "oral",
    "oral": "oral",
}

# Maps model class names -> user-friendly DB SurfaceTypeEnum values
MODEL_CLASS_TO_SURFACE: Dict[str, str] = {
    "palm": "palm",
    "nail": "fingernails",
    "tongue": "tongue",
    "eye": "conjunctiva",
    "oral": "oral_cavity",
    "other": "other",
}


@dataclass
class ValidationResult:
    is_valid: bool
    expected_surface: str
    detected_surface: str
    detected_model_class: str
    confidence: float
    threshold: float
    probabilities: Dict[str, float]
    reason: str


def _resolve_artifact_dir() -> Path:
    if settings.VALIDATOR_MODEL_DIR:
        p = Path(settings.VALIDATOR_MODEL_DIR)
        if p.exists():
            return p

    # Check both Docker path (/app/models/validator_artifacts) and local repo path (../models/validator_artifacts)
    here = Path(__file__).resolve()
    candidates = [
        Path("/app/models/validator_artifacts"),
        here.parents[3] / "models" / "validator_artifacts",
        here.parents[2] / "models" / "validator_artifacts",
    ]
    for candidate in candidates:
        if (candidate / "glance_input_validator.onnx").exists():
            return candidate
    raise FileNotFoundError(
        "Validator ONNX artifact not found. Checked: " + ", ".join(str(c) for c in candidates)
    )


class SurfaceInputValidator:
    def __init__(self, artifact_dir: Optional[Path] = None):
        self.artifact_dir = artifact_dir or _resolve_artifact_dir()
        config_path = self.artifact_dir / "validator_config.json"
        onnx_path = self.artifact_dir / "glance_input_validator.onnx"

        with config_path.open("r", encoding="utf-8") as f:
            cfg = json.load(f)

        self.classes = cfg["classes"]
        self.img_size = int(cfg.get("img_size", 224))
        self.mean = np.array(cfg.get("mean", [0.485, 0.456, 0.406]), dtype=np.float32).reshape(1, 3, 1, 1)
        self.std = np.array(cfg.get("std", [0.229, 0.224, 0.225]), dtype=np.float32).reshape(1, 3, 1, 1)
        self.default_threshold = float(
            settings.VALIDATOR_CONFIDENCE_THRESHOLD
            or cfg.get("recommended_confidence_threshold", 0.75)
        )

        self.session = ort.InferenceSession(
            str(onnx_path),
            providers=["CPUExecutionProvider"],
        )
        self.input_name = self.session.get_inputs()[0].name

    def _preprocess(self, raw_bytes: bytes) -> np.ndarray:
        try:
            with Image.open(io.BytesIO(raw_bytes)) as img:
                img = ImageOps.exif_transpose(img).convert("RGB")
                img = img.resize((self.img_size, self.img_size), Image.Resampling.BILINEAR)
                arr = np.asarray(img, dtype=np.float32) / 255.0
        except (UnidentifiedImageError, OSError) as exc:
            raise ValueError("Uploaded file is not a valid image.") from exc

        # HWC -> NCHW and apply ImageNet normalization
        chw = np.transpose(arr, (2, 0, 1))[np.newaxis, ...]
        return (chw - self.mean) / self.std

    @staticmethod
    def _softmax(logits: np.ndarray) -> np.ndarray:
        shifted = logits - np.max(logits)
        exp = np.exp(shifted)
        return exp / np.sum(exp)

    def validate(
        self,
        raw_bytes: bytes,
        expected_surface: str,
        threshold: Optional[float] = None,
    ) -> ValidationResult:
        norm_expected = expected_surface.strip().lower()
        target_model_class = SURFACE_TO_MODEL_CLASS.get(norm_expected)
        if not target_model_class:
            raise ValueError(f"Unsupported surface type: {expected_surface}")

        conf_threshold = threshold if threshold is not None else self.default_threshold
        tensor = self._preprocess(raw_bytes)
        logits = self.session.run(None, {self.input_name: tensor})[0][0]
        probs = self._softmax(logits)

        top_idx = int(np.argmax(probs))
        detected_class = self.classes[top_idx]
        detected_surface = MODEL_CLASS_TO_SURFACE.get(detected_class, detected_class)
        top_conf = float(probs[top_idx])

        prob_map = {
            MODEL_CLASS_TO_SURFACE.get(cls_name, cls_name): round(float(probs[i]), 4)
            for i, cls_name in enumerate(self.classes)
        }

        if detected_class == "other":
            return ValidationResult(
                is_valid=False,
                expected_surface=norm_expected,
                detected_surface="other",
                detected_model_class=detected_class,
                confidence=round(top_conf, 4),
                threshold=conf_threshold,
                probabilities=prob_map,
                reason="Image does not appear to be a valid clinical surface. Please recapture clearly.",
            )

        if detected_class != target_model_class:
            return ValidationResult(
                is_valid=False,
                expected_surface=norm_expected,
                detected_surface=detected_surface,
                detected_model_class=detected_class,
                confidence=round(top_conf, 4),
                threshold=conf_threshold,
                probabilities=prob_map,
                reason=(
                    f"Expected '{norm_expected}' image, but detected '{detected_surface}' "
                    f"({top_conf * 100:.1f}% confidence)."
                ),
            )

        if top_conf < conf_threshold:
            return ValidationResult(
                is_valid=False,
                expected_surface=norm_expected,
                detected_surface=detected_surface,
                detected_model_class=detected_class,
                confidence=round(top_conf, 4),
                threshold=conf_threshold,
                probabilities=prob_map,
                reason=(
                    f"Low confidence ({top_conf * 100:.1f}% < {conf_threshold * 100:.0f}%). "
                    "Please retake in better lighting and focus."
                ),
            )

        return ValidationResult(
            is_valid=True,
            expected_surface=norm_expected,
            detected_surface=detected_surface,
            detected_model_class=detected_class,
            confidence=round(top_conf, 4),
            threshold=conf_threshold,
            probabilities=prob_map,
            reason=f"Valid {norm_expected} capture verified ({top_conf * 100:.1f}% confidence).",
        )


@lru_cache(maxsize=1)
def get_input_validator() -> SurfaceInputValidator:
    return SurfaceInputValidator()
