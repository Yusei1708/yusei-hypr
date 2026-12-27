"""Media gallery scanning, thumbnail caching, clipboard & trash helpers."""

from __future__ import annotations

import hashlib
import os
import shutil
import subprocess
from dataclasses import dataclass
from pathlib import Path
from typing import List, Optional

from PIL import Image, ImageOps

PHOTO_EXTS = {".jpg", ".jpeg", ".png", ".webp"}
VIDEO_EXTS = {".mp4", ".mkv", ".webm", ".mov"}


@dataclass(frozen=True)
class MediaItem:
    path: Path
    media_type: str  # "photo" | "video"
    mtime: float
    size_bytes: int


def format_file_size(size_bytes: int) -> str:
    size = float(max(0, size_bytes))
    for unit in ("B", "KB", "MB", "GB"):
        if size < 1024.0 or unit == "GB":
            return f"{size:.1f} {unit}" if unit != "B" else f"{int(size)} B"
        size /= 1024.0
    return f"{size:.1f} GB"


def scan_media(photo_dir: Path, video_dir: Path, limit: int = 120) -> List[MediaItem]:
    """Scan photo and video directories, returning newest items first."""
    items: List[MediaItem] = []
    seen = set()

    for directory, exts, mtype in (
        (photo_dir, PHOTO_EXTS, "photo"),
        (video_dir, VIDEO_EXTS, "video"),
    ):
        if not directory.exists() or not directory.is_dir():
            continue
        for entry in directory.iterdir():
            if not entry.is_file() or entry.name.startswith("."):
                continue
            if entry.suffix.lower() not in exts:
                continue
            resolved = entry.resolve()
            if resolved in seen:
                continue
            try:
                st = entry.stat()
            except OSError:
                continue
            if st.st_size <= 0:
                continue
            seen.add(resolved)
            items.append(MediaItem(path=entry, media_type=mtype, mtime=st.st_mtime, size_bytes=st.st_size))

    items.sort(key=lambda i: i.mtime, reverse=True)
    return items[:limit]


def get_default_cache_dir() -> Path:
    xdg = os.environ.get("XDG_CACHE_HOME")
    base = Path(xdg) if xdg else Path.home() / ".cache"
    target = base / "yusei-camera" / "thumbs"
    target.mkdir(parents=True, exist_ok=True)
    return target


def get_thumbnail_path(item: MediaItem, cache_dir: Optional[Path] = None, size: int = 240) -> Optional[Path]:
    """Generate and cache a JPEG thumbnail for a photo or video item."""
    if not item.path.exists():
        return None
    cdir = cache_dir if cache_dir is not None else get_default_cache_dir()
    cdir.mkdir(parents=True, exist_ok=True)

    key = hashlib.sha1(f"{item.path}|{item.mtime}|{item.size_bytes}|{size}".encode("utf-8")).hexdigest()
    thumb = cdir / f"{key}.jpg"
    if thumb.exists() and thumb.stat().st_size > 0:
        return thumb

    try:
        if item.media_type == "photo":
            with Image.open(item.path) as img:
                img = ImageOps.exif_transpose(img).convert("RGB")
                img = ImageOps.fit(img, (size, size), method=Image.Resampling.BILINEAR)
                img.save(thumb, format="JPEG", quality=85)
            return thumb if thumb.exists() else None
        else:
            if not shutil.which("ffmpeg"):
                return None
            res = subprocess.run(
                [
                    "ffmpeg",
                    "-hide_banner",
                    "-loglevel",
                    "error",
                    "-nostdin",
                    "-ss",
                    "00:00:00.2",
                    "-i",
                    str(item.path),
                    "-frames:v",
                    "1",
                    "-vf",
                    f"scale={size}:{size}:force_original_aspect_ratio=increase,crop={size}:{size}",
                    "-y",
                    str(thumb),
                ],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=6.0,
                check=False,
            )
            return thumb if res.returncode == 0 and thumb.exists() and thumb.stat().st_size > 0 else None
    except Exception:
        return None


def copy_image_to_clipboard(path: Path) -> bool:
    if not path.exists() or not shutil.which("wl-copy"):
        return False
    try:
        import io

        buf = io.BytesIO()
        with Image.open(path) as img:
            img.save(buf, format="PNG")
        res = subprocess.run(
            ["wl-copy", "--type", "image/png"],
            input=buf.getvalue(),
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=3.0,
            check=False,
        )
        return res.returncode == 0
    except Exception:
        return False


def open_path(path: Path) -> None:
    if not path.exists():
        return
    try:
        subprocess.Popen(
            ["xdg-open", str(path)],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
    except Exception:
        pass


def trash_media(path: Path) -> bool:
    if not path.exists():
        return False
    if shutil.which("gio"):
        try:
            res = subprocess.run(
                ["gio", "trash", str(path)],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=3.0,
                check=False,
            )
            if res.returncode == 0:
                return True
        except Exception:
            pass
    try:
        path.unlink()
        return True
    except OSError:
        return False


def play_shutter_sound(enabled: bool = True) -> None:
    if not enabled:
        return
    script = Path.home() / ".config" / "hypr" / "scripts" / "Sounds.sh"
    if not script.is_file() or not os.access(script, os.X_OK):
        return
    try:
        subprocess.Popen(
            [str(script), "--screenshot"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
    except Exception:
        pass
