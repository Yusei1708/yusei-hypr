"""Persistent JSON configuration store for Yusei Camera."""

from __future__ import annotations

import json
import os
import tempfile
from pathlib import Path
from typing import Any, Dict, Optional

DEFAULT_CONFIG: Dict[str, Any] = {
    "device": "/dev/video0",
    "input_format": "mjpeg",
    "width": 1280,
    "height": 720,
    "fps": 30,
    "photo_format": "jpg",
    "photo_quality": 92,
    "photo_dir": "~/Pictures/Camera",
    "video_dir": "~/Videos/Webcam",
    "record_audio": True,
    "mic_source": "default",
    "mirror_preview": True,
    "mirror_saved": False,
    "grid_mode": "off",
    "timer_seconds": 0,
    "shutter_sound": True,
    "document_ocr": True,
    "power_line_frequency": 1,
    "mode": "photo",
}

VALID_INPUT_FORMATS = {"mjpeg", "yuyv422"}
VALID_PHOTO_FORMATS = {"jpg", "png"}
VALID_GRID_MODES = {"off", "thirds", "crosshair", "square"}
VALID_TIMERS = {0, 2, 5, 10}
VALID_MODES = {"photo", "video", "document"}
VALID_FLICKER = {0, 1, 2}


def _to_int(val: Any, default: int) -> int:
    if isinstance(val, bool):
        return default
    try:
        return int(val)
    except (TypeError, ValueError):
        return default


def _clamp(val: int, lo: int, hi: int) -> int:
    return max(lo, min(hi, val))


def validate_config(raw: Optional[Dict[str, Any]]) -> Dict[str, Any]:
    """Return a clean config dict merged with defaults and bounds-checked."""
    cfg = dict(DEFAULT_CONFIG)
    if not isinstance(raw, dict):
        return cfg

    if isinstance(raw.get("device"), str) and raw["device"].strip():
        cfg["device"] = raw["device"].strip()

    fmt = str(raw.get("input_format", cfg["input_format"])).lower()
    cfg["input_format"] = fmt if fmt in VALID_INPUT_FORMATS else DEFAULT_CONFIG["input_format"]

    cfg["width"] = _clamp(_to_int(raw.get("width"), cfg["width"]), 160, 7680)
    cfg["height"] = _clamp(_to_int(raw.get("height"), cfg["height"]), 120, 4320)
    cfg["fps"] = _clamp(_to_int(raw.get("fps"), cfg["fps"]), 1, 120)

    pfmt = str(raw.get("photo_format", cfg["photo_format"])).lower()
    if pfmt == "jpeg":
        pfmt = "jpg"
    cfg["photo_format"] = pfmt if pfmt in VALID_PHOTO_FORMATS else DEFAULT_CONFIG["photo_format"]
    cfg["photo_quality"] = _clamp(_to_int(raw.get("photo_quality"), cfg["photo_quality"]), 60, 100)

    for dir_key in ("photo_dir", "video_dir"):
        val = raw.get(dir_key)
        if isinstance(val, str) and val.strip():
            cfg[dir_key] = val.strip()

    for bool_key in ("record_audio", "mirror_preview", "mirror_saved", "shutter_sound", "document_ocr"):
        if isinstance(raw.get(bool_key), bool):
            cfg[bool_key] = raw[bool_key]

    mic = raw.get("mic_source")
    if isinstance(mic, str) and mic.strip():
        cfg["mic_source"] = mic.strip()

    grid = str(raw.get("grid_mode", cfg["grid_mode"])).lower()
    cfg["grid_mode"] = grid if grid in VALID_GRID_MODES else DEFAULT_CONFIG["grid_mode"]

    timer = _to_int(raw.get("timer_seconds"), cfg["timer_seconds"])
    cfg["timer_seconds"] = timer if timer in VALID_TIMERS else DEFAULT_CONFIG["timer_seconds"]

    flicker = _to_int(raw.get("power_line_frequency"), cfg["power_line_frequency"])
    cfg["power_line_frequency"] = flicker if flicker in VALID_FLICKER else DEFAULT_CONFIG["power_line_frequency"]

    mode = str(raw.get("mode", cfg["mode"])).lower()
    cfg["mode"] = mode if mode in VALID_MODES else DEFAULT_CONFIG["mode"]

    return cfg


class CameraConfigStore:
    """Atomic JSON configuration storage defaulting to ~/.config/yusei-camera/config.json."""

    def __init__(self, config_path: Optional[Path] = None) -> None:
        if config_path is None:
            xdg = os.environ.get("XDG_CONFIG_HOME")
            base = Path(xdg) if xdg else Path.home() / ".config"
            self.config_path = base / "yusei-camera" / "config.json"
        else:
            self.config_path = Path(config_path)

    def load(self) -> Dict[str, Any]:
        if not self.config_path.exists():
            return dict(DEFAULT_CONFIG)
        try:
            raw = json.loads(self.config_path.read_text(encoding="utf-8"))
        except Exception:
            return dict(DEFAULT_CONFIG)
        return validate_config(raw)

    def save(self, data: Dict[str, Any]) -> Dict[str, Any]:
        clean = validate_config(data)
        self.config_path.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp_name = tempfile.mkstemp(
            prefix=".config.",
            suffix=".tmp",
            dir=str(self.config_path.parent),
        )
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as f:
                json.dump(clean, f, indent=2, ensure_ascii=False)
                f.write("\n")
                f.flush()
                os.fsync(f.fileno())
            os.replace(tmp_name, self.config_path)
        except Exception:
            try:
                os.unlink(tmp_name)
            except OSError:
                pass
            raise
        return clean

    def resolve_dir(self, key: str, data: Optional[Dict[str, Any]] = None) -> Path:
        cfg = data if data is not None else self.load()
        raw_path = cfg.get(key, DEFAULT_CONFIG[key])
        target = Path(os.path.expanduser(str(raw_path)))
        target.mkdir(parents=True, exist_ok=True)
        return target
