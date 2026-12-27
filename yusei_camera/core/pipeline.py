"""FFmpeg dual-output live preview + recording pipeline, photo capture & OCR."""

from __future__ import annotations

import os
import shutil
import signal
import subprocess
import tempfile
import threading
import time
from datetime import datetime
from pathlib import Path
from typing import Callable, List, Optional, Set, Tuple

from PIL import Image, ImageEnhance, ImageOps

from yusei_camera.core.devices import get_device_holders

WAYBAR_PID_FILE = Path("/tmp/yusei_webcamrecord.pid")
WAYBAR_META_FILE = Path("/tmp/yusei_webcamrecord.file")
WAYBAR_PAUSED_FILE = Path("/tmp/yusei_webcamrecord.paused")


def signal_waybar_webcam() -> None:
    try:
        subprocess.run(
            ["pkill", "-RTMIN+10", "-x", "waybar"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=1.0,
            check=False,
        )
    except Exception:
        pass


def format_duration(seconds: float) -> str:
    total = max(0, int(seconds))
    hrs, rem = divmod(total, 3600)
    mins, secs = divmod(rem, 60)
    if hrs > 0:
        return f"{hrs:02d}:{mins:02d}:{secs:02d}"
    return f"{mins:02d}:{secs:02d}"


def build_preview_cmd(
    device: str,
    input_format: str,
    width: int,
    height: int,
    fps: int,
) -> List[str]:
    """Build FFmpeg n9.1 preview command outputting raw RGB24 frames to stdout."""
    return [
        "ffmpeg",
        "-hide_banner",
        "-loglevel",
        "error",
        "-nostdin",
        "-f",
        "v4l2",
        "-input_format",
        str(input_format),
        "-video_size",
        f"{int(width)}x{int(height)}",
        "-framerate",
        str(int(fps)),
        "-i",
        str(device),
        "-an",
        "-f",
        "rawvideo",
        "-pix_fmt",
        "rgb24",
        "pipe:1",
    ]


def build_record_cmd(
    device: str,
    input_format: str,
    width: int,
    height: int,
    fps: int,
    output_path: str,
    *,
    record_audio: bool = True,
    mic_source: str = "default",
    mirror_saved: bool = False,
    zoom: float = 1.0,
) -> List[str]:
    """Build FFmpeg n9.1 dual-output command: live RGB24 pipe + H.264/AAC MP4 segment.

    NOTE: Never place -thread_queue_size before -i (FFmpeg n9.1 rejects it on input).
    """
    w, h = int(width), int(height)
    cmd: List[str] = [
        "ffmpeg",
        "-hide_banner",
        "-loglevel",
        "error",
        "-nostdin",
        "-f",
        "v4l2",
        "-input_format",
        str(input_format),
        "-video_size",
        f"{w}x{h}",
        "-framerate",
        str(int(fps)),
        "-i",
        str(device),
    ]
    if record_audio:
        cmd += ["-f", "pulse", "-i", str(mic_source or "default")]

    # Output 1: Live viewfinder RGB24 pipe
    cmd += [
        "-map",
        "0:v",
        "-f",
        "rawvideo",
        "-pix_fmt",
        "rgb24",
        "pipe:1",
    ]

    # Output 2: Encoded MP4 segment
    cmd += ["-map", "0:v"]
    if record_audio:
        cmd += ["-map", "1:a"]

    vf_filters: List[str] = []
    if zoom > 1.01:
        z = min(3.0, float(zoom))
        cw = max(2, int(round(w / z)) & ~1)
        ch = max(2, int(round(h / z)) & ~1)
        cx = max(0, (w - cw) // 2)
        cy = max(0, (h - ch) // 2)
        vf_filters.append(f"crop={cw}:{ch}:{cx}:{cy},scale={w}:{h}")
    if mirror_saved:
        vf_filters.append("hflip")
    if vf_filters:
        cmd += ["-vf", ",".join(vf_filters)]

    cmd += [
        "-c:v",
        "libx264",
        "-preset",
        "veryfast",
        "-crf",
        "23",
        "-pix_fmt",
        "yuv420p",
    ]
    if record_audio:
        cmd += ["-c:a", "aac", "-b:a", "128k"]

    cmd += ["-movflags", "+faststart", "-y", str(output_path)]
    return cmd


def build_concat_cmd(list_file_path: str, output_path: str) -> List[str]:
    """Lossless concat of recorded MP4 segments into final output."""
    return [
        "ffmpeg",
        "-hide_banner",
        "-loglevel",
        "error",
        "-nostdin",
        "-f",
        "concat",
        "-safe",
        "0",
        "-i",
        str(list_file_path),
        "-c",
        "copy",
        "-movflags",
        "+faststart",
        "-y",
        str(output_path),
    ]


def process_rgb_frame(
    raw: bytes,
    width: int,
    height: int,
    *,
    mirror: bool = False,
    zoom: float = 1.0,
    document_enhance: bool = False,
) -> bytes:
    """Apply optional mirror, digital zoom, and document contrast enhancement to RGB24."""
    if not mirror and zoom <= 1.01 and not document_enhance:
        return raw

    img = Image.frombytes("RGB", (width, height), raw)
    if zoom > 1.01:
        z = min(3.0, float(zoom))
        cw = max(1, int(round(width / z)))
        ch = max(1, int(round(height / z)))
        left = (width - cw) // 2
        top = (height - ch) // 2
        img = img.crop((left, top, left + cw, top + ch)).resize(
            (width, height),
            Image.Resampling.BILINEAR,
        )
    if mirror:
        img = ImageOps.mirror(img)
    if document_enhance:
        img = ImageEnhance.Contrast(img).enhance(1.35)
        img = ImageEnhance.Sharpness(img).enhance(1.4)
        img = ImageEnhance.Brightness(img).enhance(1.06)
    return img.tobytes()


def save_photo_from_rgb(
    raw: bytes,
    width: int,
    height: int,
    output_dir: Path,
    *,
    fmt: str = "jpg",
    quality: int = 92,
    mirror: bool = False,
    zoom: float = 1.0,
    document_mode: bool = False,
) -> Path:
    """Save an RGB24 frame as JPG or PNG atomically inside output_dir."""
    output_dir.mkdir(parents=True, exist_ok=True)
    processed = process_rgb_frame(
        raw,
        width,
        height,
        mirror=mirror,
        zoom=zoom,
        document_enhance=document_mode,
    )
    img = Image.frombytes("RGB", (width, height), processed)

    ext = "png" if fmt.lower() == "png" else "jpg"
    prefix = "DOC" if document_mode else "IMG"
    stamp = datetime.now().strftime("%Y-%m-%d_%H-%M-%S")
    target = output_dir / f"{prefix}_{stamp}.{ext}"
    counter = 1
    while target.exists():
        target = output_dir / f"{prefix}_{stamp}_{counter}.{ext}"
        counter += 1

    fd, tmp_name = tempfile.mkstemp(prefix=".cam_", suffix=f".{ext}", dir=str(output_dir))
    os.close(fd)
    try:
        if ext == "png":
            img.save(tmp_name, format="PNG")
        else:
            img.save(tmp_name, format="JPEG", quality=max(60, min(100, int(quality))))
        os.replace(tmp_name, target)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise
    return target


def run_document_ocr(image_path: Path) -> str:
    """Extract Vietnamese + English text via Tesseract and copy to Wayland clipboard."""
    if not shutil.which("tesseract") or not image_path.exists():
        return ""
    text = ""
    for lang in ("vie+eng", "eng"):
        try:
            res = subprocess.run(
                ["tesseract", str(image_path), "stdout", "-l", lang],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
                timeout=15.0,
                check=False,
            )
            if res.returncode == 0:
                text = (res.stdout or "").strip()
                break
        except Exception:
            continue

    if text and shutil.which("wl-copy"):
        try:
            subprocess.run(
                ["wl-copy"],
                input=text,
                text=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=2.0,
                check=False,
            )
        except Exception:
            pass
    return text


class CameraEngine:
    """Thread-safe controller for FFmpeg live preview, dual-output recording & Waybar sync."""

    def __init__(
        self,
        *,
        on_frame: Optional[Callable[[int, int, bytes], None]] = None,
        on_error: Optional[Callable[[str], None]] = None,
        on_state_change: Optional[Callable[[str], None]] = None,
    ) -> None:
        self._on_frame = on_frame
        self._on_error = on_error
        self._on_state_change = on_state_change

        self._lock = threading.RLock()
        self._proc: Optional[subprocess.Popen] = None
        self._reader_thread: Optional[threading.Thread] = None
        self._stopping = False
        self._gen = 0

        self.state: str = "idle"
        self.device: str = "/dev/video0"
        self.input_format: str = "mjpeg"
        self.width: int = 1280
        self.height: int = 720
        self.fps: int = 30
        self.record_audio: bool = True
        self.mic_source: str = "default"
        self.mirror_saved: bool = False
        self.zoom: float = 1.0

        self._latest_frame: Optional[Tuple[int, int, bytes]] = None
        self._seg_dir: Optional[Path] = None
        self._segments: List[Path] = []
        self._target_video_path: Optional[Path] = None
        self._accumulated_sec: float = 0.0
        self._seg_start_mono: float = 0.0

    def configure(
        self,
        *,
        device: str,
        input_format: str,
        width: int,
        height: int,
        fps: int,
        record_audio: bool = True,
        mic_source: str = "default",
        mirror_saved: bool = False,
        zoom: float = 1.0,
    ) -> None:
        with self._lock:
            self.device = device
            self.input_format = input_format
            self.width = int(width)
            self.height = int(height)
            self.fps = int(fps)
            self.record_audio = bool(record_audio)
            self.mic_source = mic_source or "default"
            self.mirror_saved = bool(mirror_saved)
            self.zoom = max(1.0, min(3.0, float(zoom)))

    def set_zoom(self, zoom: float) -> None:
        with self._lock:
            self.zoom = max(1.0, min(3.0, float(zoom)))

    def set_mirror_saved(self, mirror: bool) -> None:
        with self._lock:
            self.mirror_saved = bool(mirror)

    def _set_state(self, new_state: str) -> None:
        with self._lock:
            self.state = new_state
        if self._on_state_change:
            self._on_state_change(new_state)

    def _emit_error(self, message: str) -> None:
        if self._on_error:
            self._on_error(message)

    def _own_pids(self) -> Set[int]:
        pids: Set[int] = {os.getpid()}
        with self._lock:
            if self._proc is not None and self._proc.poll() is None:
                pids.add(self._proc.pid)
        return pids

    def _write_waybar_state(self, *, recording: bool, paused: bool = False) -> None:
        try:
            if recording:
                if self._target_video_path is not None:
                    WAYBAR_META_FILE.write_text(str(self._target_video_path), encoding="utf-8")
                if paused:
                    elapsed = format_duration(self.get_elapsed_seconds())
                    WAYBAR_PAUSED_FILE.write_text(f"{os.getpid()}|{elapsed}", encoding="utf-8")
                    WAYBAR_PID_FILE.unlink(missing_ok=True)
                else:
                    WAYBAR_PAUSED_FILE.unlink(missing_ok=True)
                    if self._proc is not None:
                        WAYBAR_PID_FILE.write_text(str(self._proc.pid), encoding="utf-8")
            else:
                WAYBAR_PID_FILE.unlink(missing_ok=True)
                WAYBAR_META_FILE.unlink(missing_ok=True)
                WAYBAR_PAUSED_FILE.unlink(missing_ok=True)
        except OSError:
            pass
        signal_waybar_webcam()

    def _check_available(self) -> Optional[str]:
        if not shutil.which("ffmpeg"):
            return "Chưa cài đặt 'ffmpeg' trên hệ thống."
        if not os.path.exists(self.device):
            return f"Không tìm thấy thiết bị camera {self.device}."
        if not os.access(self.device, os.R_OK):
            return f"Không có quyền truy cập camera {self.device}."
        holders = get_device_holders(self.device, exclude_pids=self._own_pids())
        if holders:
            desc = ", ".join(f"{comm} ({pid})" for pid, comm in holders)
            return f"Camera {self.device} đang được sử dụng bởi: {desc}.\nHãy đóng ứng dụng đó rồi nhấn Thử lại."
        return None

    def _spawn_ffmpeg(self, cmd: List[str], width: int, height: int, is_recording: bool) -> bool:
        self._stop_proc_only()
        with self._lock:
            self._gen += 1
            gen = self._gen
            self._stopping = False

        try:
            proc = subprocess.Popen(
                cmd,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                bufsize=0,
            )
        except Exception as exc:
            self._set_state("error")
            self._emit_error(f"Không thể khởi động ffmpeg: {exc}")
            return False

        with self._lock:
            self._proc = proc

        reader = threading.Thread(
            target=self._reader_loop,
            args=(proc, gen, width, height, is_recording),
            daemon=True,
        )
        with self._lock:
            self._reader_thread = reader
        reader.start()
        return True

    def _reader_loop(
        self,
        proc: subprocess.Popen,
        gen: int,
        width: int,
        height: int,
        is_recording: bool,
    ) -> None:
        frame_bytes = width * height * 3
        stdout = proc.stdout
        buf = bytearray(frame_bytes)
        mv = memoryview(buf)
        got_any = False

        try:
            if stdout is not None:
                while True:
                    got = 0
                    while got < frame_bytes:
                        n = stdout.readinto(mv[got:])
                        if not n:
                            break
                        got += n
                    if got < frame_bytes:
                        break
                    got_any = True
                    frame = bytes(buf)
                    with self._lock:
                        if gen != self._gen:
                            break
                        self._latest_frame = (width, height, frame)
                    if self._on_frame and not self._stopping:
                        self._on_frame(width, height, frame)
        finally:
            try:
                if stdout is not None:
                    stdout.close()
            except Exception:
                pass

        # If ffmpeg exited unexpectedly while not intentionally stopping
        with self._lock:
            still_current = gen == self._gen
            was_stopping = self._stopping
        if still_current and not was_stopping:
            stderr_txt = ""
            try:
                if proc.stderr is not None:
                    stderr_txt = (proc.stderr.read() or b"").decode(errors="replace").strip()
            except Exception:
                pass
            if proc.poll() is None:
                proc.wait(timeout=2.0)
            if is_recording:
                self._write_waybar_state(recording=False)
            if not got_any or (proc.returncode not in (0, None, -signal.SIGINT)):
                self._set_state("error")
                msg = stderr_txt.splitlines()[-1] if stderr_txt else f"Luồng camera bị ngắt ({self.device})."
                self._emit_error(msg)

    def _stop_proc_only(self) -> None:
        """Stop active FFmpeg cleanly: send SIGINT, wait for reader to drain stdout to EOF."""
        with self._lock:
            proc = self._proc
            reader = self._reader_thread
            self._stopping = True
            self._proc = None
            self._reader_thread = None

        if proc is None:
            return

        if proc.poll() is None:
            try:
                proc.send_signal(signal.SIGINT)
            except OSError:
                pass

        # Let reader thread drain remaining stdout so ffmpeg doesn't hit Broken Pipe
        if reader is not None and reader.is_alive() and reader is not threading.current_thread():
            reader.join(timeout=4.5)

        if proc.poll() is None:
            try:
                proc.terminate()
                proc.wait(timeout=2.0)
            except Exception:
                try:
                    proc.kill()
                    proc.wait(timeout=1.0)
                except Exception:
                    pass
        try:
            if proc.stderr is not None:
                proc.stderr.close()
        except Exception:
            pass

    def start_preview(self) -> bool:
        err = self._check_available()
        if err:
            self._set_state("error")
            self._emit_error(err)
            return False

        cmd = build_preview_cmd(
            self.device,
            self.input_format,
            self.width,
            self.height,
            self.fps,
        )
        self._set_state("preview")
        return self._spawn_ffmpeg(cmd, self.width, self.height, is_recording=False)

    def _cleanup_segments(self) -> None:
        if self._seg_dir and self._seg_dir.exists():
            shutil.rmtree(self._seg_dir, ignore_errors=True)
        self._seg_dir = None
        self._segments = []

    def _start_segment(self) -> bool:
        assert self._seg_dir is not None
        seg_path = self._seg_dir / f"seg_{len(self._segments):03d}.mp4"
        cmd = build_record_cmd(
            self.device,
            self.input_format,
            self.width,
            self.height,
            self.fps,
            str(seg_path),
            record_audio=self.record_audio,
            mic_source=self.mic_source,
            mirror_saved=self.mirror_saved,
            zoom=self.zoom,
        )
        ok = self._spawn_ffmpeg(cmd, self.width, self.height, is_recording=True)
        if ok:
            self._segments.append(seg_path)
            self._seg_start_mono = time.monotonic()
            self._set_state("recording")
            self._write_waybar_state(recording=True, paused=False)
        return ok

    def start_recording(self, video_dir: Path) -> bool:
        if self.state in ("recording", "paused"):
            return True

        # Release preview FFmpeg first so /dev/video0 is free for dual-output FFmpeg
        self._stop_proc_only()
        time.sleep(0.08)

        err = self._check_available()
        if err:
            self._set_state("error")
            self._emit_error(err)
            return False

        video_dir.mkdir(parents=True, exist_ok=True)
        stamp = datetime.now().strftime("%Y-%m-%d_%H-%M-%S")
        target = video_dir / f"Cam_{stamp}.mp4"
        counter = 1
        while target.exists():
            target = video_dir / f"Cam_{stamp}_{counter}.mp4"
            counter += 1

        self._cleanup_segments()
        self._seg_dir = Path(tempfile.mkdtemp(prefix="yusei_cam_segs_"))
        self._target_video_path = target
        self._accumulated_sec = 0.0

        return self._start_segment()

    def pause_recording(self) -> bool:
        if self.state != "recording":
            return False
        self._accumulated_sec += max(0.0, time.monotonic() - self._seg_start_mono)
        self._stop_proc_only()
        # Keep live preview running while paused!
        self._set_state("paused")
        self._write_waybar_state(recording=True, paused=True)
        cmd = build_preview_cmd(
            self.device,
            self.input_format,
            self.width,
            self.height,
            self.fps,
        )
        self._spawn_ffmpeg(cmd, self.width, self.height, is_recording=False)
        return True

    def resume_recording(self) -> bool:
        if self.state != "paused" or self._seg_dir is None:
            return False
        self._stop_proc_only()
        time.sleep(0.08)
        return self._start_segment()

    def stop_recording(self, *, restart_preview: bool = True) -> Optional[Path]:
        if self.state not in ("recording", "paused"):
            return None

        if self.state == "recording":
            self._accumulated_sec += max(0.0, time.monotonic() - self._seg_start_mono)

        self._stop_proc_only()
        valid_segs = [p for p in self._segments if p.exists() and p.stat().st_size > 0]
        target = self._target_video_path
        saved_path: Optional[Path] = None

        try:
            if target is not None and valid_segs:
                if len(valid_segs) == 1:
                    shutil.move(str(valid_segs[0]), str(target))
                    saved_path = target
                else:
                    list_file = self._seg_dir / "concat.txt" if self._seg_dir else target.with_suffix(".txt")
                    with open(list_file, "w", encoding="utf-8") as f:
                        for seg in valid_segs:
                            escaped = str(seg).replace("'", "'\\''")
                            f.write(f"file '{escaped}'\n")
                    res = subprocess.run(
                        build_concat_cmd(str(list_file), str(target)),
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.PIPE,
                        timeout=60.0,
                        check=False,
                    )
                    if res.returncode == 0 and target.exists() and target.stat().st_size > 0:
                        saved_path = target
                    else:
                        # Fallback: keep first segment rather than losing video
                        shutil.move(str(valid_segs[0]), str(target))
                        saved_path = target
        finally:
            self._cleanup_segments()
            self._target_video_path = None
            self._accumulated_sec = 0.0
            self._write_waybar_state(recording=False)

        if restart_preview:
            time.sleep(0.08)
            self.start_preview()
        else:
            self._set_state("idle")
        return saved_path

    def get_elapsed_seconds(self) -> float:
        with self._lock:
            if self.state == "recording":
                return self._accumulated_sec + max(0.0, time.monotonic() - self._seg_start_mono)
            if self.state == "paused":
                return self._accumulated_sec
            return 0.0

    def get_latest_frame(self) -> Optional[Tuple[int, int, bytes]]:
        with self._lock:
            return self._latest_frame

    def capture_photo(
        self,
        photo_dir: Path,
        *,
        fmt: str = "jpg",
        quality: int = 92,
        mirror: bool = False,
        zoom: float = 1.0,
        document_mode: bool = False,
    ) -> Optional[Path]:
        frame = self.get_latest_frame()
        if frame is None:
            return None
        w, h, raw = frame
        return save_photo_from_rgb(
            raw,
            w,
            h,
            photo_dir,
            fmt=fmt,
            quality=quality,
            mirror=mirror,
            zoom=zoom,
            document_mode=document_mode,
        )

    def stop_all(self) -> None:
        if self.state in ("recording", "paused"):
            self.stop_recording(restart_preview=False)
        else:
            self._stop_proc_only()
            self._cleanup_segments()
            self._write_waybar_state(recording=False)
            self._set_state("idle")
