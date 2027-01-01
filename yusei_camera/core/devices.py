"""V4L2 video device, hardware control, and PipeWire/PulseAudio discovery."""

from __future__ import annotations

import os
import re
import shutil
import subprocess
from dataclasses import dataclass, field
from typing import Dict, List, Optional, Set, Tuple

_FORMAT_MAP = {
    "MJPG": "mjpeg",
    "MJPEG": "mjpeg",
    "YUYV": "yuyv422",
}


@dataclass(frozen=True)
class VideoMode:
    input_format: str  # "mjpeg" | "yuyv422"
    width: int
    height: int
    fps: int

    @property
    def label(self) -> str:
        fmt_tag = "MJPG" if self.input_format == "mjpeg" else "YUYV"
        return f"{self.width}×{self.height} @ {self.fps}fps ({fmt_tag})"

    @property
    def resolution_key(self) -> Tuple[int, int]:
        return (self.width, self.height)


@dataclass
class CameraDevice:
    path: str
    name: str
    modes: List[VideoMode] = field(default_factory=list)


@dataclass
class V4L2Control:
    name: str
    ctrl_type: str  # "int" | "bool" | "menu"
    min_val: int = 0
    max_val: int = 0
    step: int = 1
    default: int = 0
    value: int = 0
    inactive: bool = False
    menu_items: Dict[int, str] = field(default_factory=dict)


@dataclass(frozen=True)
class AudioSource:
    name: str
    description: str
    is_monitor: bool = False


def parse_v4l2_devices(output: str) -> List[Tuple[str, List[str]]]:
    """Parse `v4l2-ctl --list-devices` output into [(device_label, ['/dev/video0', ...])]."""
    groups: List[Tuple[str, List[str]]] = []
    current_name: Optional[str] = None
    current_paths: List[str] = []

    for line in output.splitlines():
        if not line.strip():
            if current_name and current_paths:
                groups.append((current_name, current_paths))
            current_name = None
            current_paths = []
            continue

        if not line[0].isspace():
            if current_name and current_paths:
                groups.append((current_name, current_paths))
            current_name = line.strip().rstrip(":")
            # Clean redundant USB bus suffix like " (usb-0000:00:14.0-6)"
            current_name = re.sub(r"\s+\([^)]*usb-[^)]*\)$", "", current_name).strip()
            current_paths = []
        else:
            stripped = line.strip()
            if stripped.startswith("/dev/video"):
                current_paths.append(stripped)

    if current_name and current_paths:
        groups.append((current_name, current_paths))

    return groups


def parse_v4l2_formats_ext(output: str) -> List[VideoMode]:
    """Parse `v4l2-ctl -d /dev/videoX --list-formats-ext` into deduplicated VideoModes.

    Prefers MJPG over YUYV and higher FPS for the same resolution.
    """
    best_by_res: Dict[Tuple[int, int], VideoMode] = {}
    current_fmt: Optional[str] = None
    current_size: Optional[Tuple[int, int]] = None

    fmt_re = re.compile(r"\[\d+\]:\s*'([^']+)'")
    size_re = re.compile(r"Size:\s*Discrete\s+(\d+)x(\d+)")
    fps_re = re.compile(r"\(([\d.]+)\s*fps\)")

    for line in output.splitlines():
        m_fmt = fmt_re.search(line)
        if m_fmt:
            raw_fmt = m_fmt.group(1).strip().upper()
            current_fmt = _FORMAT_MAP.get(raw_fmt)
            current_size = None
            continue

        if current_fmt is None:
            continue

        m_size = size_re.search(line)
        if m_size:
            current_size = (int(m_size.group(1)), int(m_size.group(2)))
            continue

        if current_size is not None:
            m_fps = fps_re.search(line)
            if m_fps:
                fps = max(1, int(round(float(m_fps.group(1)))))
                cand = VideoMode(
                    input_format=current_fmt,
                    width=current_size[0],
                    height=current_size[1],
                    fps=fps,
                )
                prev = best_by_res.get(current_size)
                if prev is None:
                    best_by_res[current_size] = cand
                else:
                    # Prefer higher fps; on tie prefer mjpeg over yuyv422
                    cand_rank = (cand.fps, 1 if cand.input_format == "mjpeg" else 0)
                    prev_rank = (prev.fps, 1 if prev.input_format == "mjpeg" else 0)
                    if cand_rank > prev_rank:
                        best_by_res[current_size] = cand

    modes = list(best_by_res.values())
    modes.sort(key=lambda m: (m.width * m.height, m.fps, 1 if m.input_format == "mjpeg" else 0), reverse=True)
    return modes


def parse_v4l2_controls(output: str) -> Dict[str, V4L2Control]:
    """Parse `v4l2-ctl -d /dev/videoX --list-ctrls-menus` output."""
    controls: Dict[str, V4L2Control] = {}
    ctrl_re = re.compile(
        r"^\s+([a-z0-9_]+)\s+0x[0-9a-fA-F]+\s+\((int|bool|menu)\)\s*:\s*(.*)$"
    )
    menu_re = re.compile(r"^\s+(\d+):\s*(.+?)\s*$")
    last_ctrl: Optional[V4L2Control] = None

    for line in output.splitlines():
        m_ctrl = ctrl_re.match(line)
        if m_ctrl:
            name, ctype, rest = m_ctrl.group(1), m_ctrl.group(2), m_ctrl.group(3)
            kv: Dict[str, int] = {}
            for k in ("min", "max", "step", "default", "value"):
                m_kv = re.search(rf"\b{k}=(-?\d+)", rest)
                if m_kv:
                    kv[k] = int(m_kv.group(1))
            inactive = "inactive" in rest
            ctrl = V4L2Control(
                name=name,
                ctrl_type=ctype,
                min_val=kv.get("min", 0),
                max_val=kv.get("max", 1 if ctype == "bool" else 0),
                step=max(1, kv.get("step", 1)),
                default=kv.get("default", kv.get("value", 0)),
                value=kv.get("value", kv.get("default", 0)),
                inactive=inactive,
            )
            controls[name] = ctrl
            last_ctrl = ctrl
            continue

        if last_ctrl is not None and last_ctrl.ctrl_type == "menu":
            m_menu = menu_re.match(line)
            if m_menu:
                last_ctrl.menu_items[int(m_menu.group(1))] = m_menu.group(2)

    return controls


_VIRTUAL_SOURCE_PREFIXES = ("yusei_share_", "yusei_system_audio_", "yusei_mix_")


def _friendly_source_desc(name: str, is_mon: bool) -> str:
    short = name.removesuffix(".monitor")
    if "pci-" in short:
        return "Micro tích hợp (Internal Audio)" if not is_mon else "Monitor âm thanh hệ thống"
    if "usb-" in short:
        cleaned = re.sub(r"^alsa_(input|output)\.usb-", "", short)
        cleaned = re.sub(r"-\d+\..*$", "", cleaned).replace("_", " ").strip()
        return f"{cleaned} (Monitor)" if is_mon else cleaned
    return short


def parse_pactl_list_sources(output: str) -> List[AudioSource]:
    """Parse `pactl list sources` output into AudioSource objects with real descriptions."""
    sources: List[AudioSource] = []
    cur: Optional[Dict[str, str]] = None

    def _flush(block: Optional[Dict[str, str]]) -> None:
        if not block:
            return
        name = block.get("name", "").strip()
        if not name:
            return
        mon_of = block.get("monitor_of", "n/a").strip().lower()
        is_virtual_share = name.startswith(_VIRTUAL_SOURCE_PREFIXES)
        is_mon = name.endswith(".monitor") or (bool(mon_of) and mon_of != "n/a") or is_virtual_share
        desc = block.get("desc", "").strip() or _friendly_source_desc(name, is_mon)
        sources.append(AudioSource(name=name, description=desc, is_monitor=is_mon))

    for line in output.splitlines():
        if line.startswith("Source #"):
            _flush(cur)
            cur = {}
            continue
        if cur is None:
            continue
        s = line.strip()
        if s.startswith("Name: "):
            cur["name"] = s.split(": ", 1)[1].strip()
        elif s.startswith("Description: "):
            cur["desc"] = s.split(": ", 1)[1].strip()
        elif s.startswith("Monitor of Sink: "):
            cur["monitor_of"] = s.split(": ", 1)[1].strip()
    _flush(cur)
    return sources


def parse_pactl_sources(output: str) -> List[AudioSource]:
    """Parse `pactl list short sources` output into AudioSource objects."""
    sources: List[AudioSource] = []
    for line in output.splitlines():
        parts = line.strip().split("\t")
        if len(parts) < 2:
            continue
        name = parts[1].strip()
        if not name:
            continue
        is_mon = name.endswith(".monitor") or name.startswith(_VIRTUAL_SOURCE_PREFIXES)
        desc = _friendly_source_desc(name, is_mon)
        sources.append(AudioSource(name=name, description=desc, is_monitor=is_mon))
    return sources


def _run_cmd(args: List[str], timeout: float = 3.0) -> str:
    try:
        res = subprocess.run(
            args,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=timeout,
            check=False,
        )
        return res.stdout or ""
    except Exception:
        return ""


def list_cameras() -> List[CameraDevice]:
    """Discover real V4L2 video capture devices and their supported modes."""
    if not shutil.which("v4l2-ctl"):
        if os.path.exists("/dev/video0"):
            return [
                CameraDevice(
                    path="/dev/video0",
                    name="Camera (/dev/video0)",
                    modes=[VideoMode("mjpeg", 1280, 720, 30)],
                )
            ]
        return []

    raw_devs = _run_cmd(["v4l2-ctl", "--list-devices"])
    groups = parse_v4l2_devices(raw_devs)
    cameras: List[CameraDevice] = []
    seen_paths: Set[str] = set()

    for label, paths in groups:
        for path in paths:
            if path in seen_paths or not os.path.exists(path):
                continue
            fmt_out = _run_cmd(["v4l2-ctl", "-d", path, "--list-formats-ext"])
            modes = parse_v4l2_formats_ext(fmt_out)
            if not modes:
                # Metadata node (e.g., /dev/video1) — skip
                continue
            seen_paths.add(path)
            cameras.append(CameraDevice(path=path, name=label, modes=modes))

    return cameras


def list_controls(device: str) -> Dict[str, V4L2Control]:
    if not shutil.which("v4l2-ctl") or not os.path.exists(device):
        return {}
    out = _run_cmd(["v4l2-ctl", "-d", device, "--list-ctrls-menus"])
    return parse_v4l2_controls(out)


def set_control(device: str, name: str, value: int) -> bool:
    if not shutil.which("v4l2-ctl") or not os.path.exists(device):
        return False
    if not re.fullmatch(r"[a-z0-9_]+", name):
        return False
    try:
        res = subprocess.run(
            ["v4l2-ctl", "-d", device, "-c", f"{name}={int(value)}"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=2.0,
            check=False,
        )
        return res.returncode == 0
    except Exception:
        return False


def reset_controls_to_default(device: str) -> None:
    ctrls = list_controls(device)
    if not ctrls:
        return
    # Re-enable auto modes first so inactive sliders return to default cleanly
    for name in (
        "auto_exposure",
        "white_balance_automatic",
        "exposure_dynamic_framerate",
        "brightness",
        "contrast",
        "saturation",
        "sharpness",
        "backlight_compensation",
        "power_line_frequency",
    ):
        ctrl = ctrls.get(name)
        if ctrl is not None:
            set_control(device, name, ctrl.default)


def list_audio_sources(include_monitors: bool = False) -> List[AudioSource]:
    if not shutil.which("pactl"):
        return []
    out_full = _run_cmd(["pactl", "list", "sources"])
    sources = parse_pactl_list_sources(out_full) if out_full.strip() else []
    if not sources:
        out = _run_cmd(["pactl", "list", "short", "sources"])
        sources = parse_pactl_sources(out)
    if not include_monitors:
        sources = [s for s in sources if not s.is_monitor]
    return sources


def get_device_holders(device: str, exclude_pids: Optional[Set[int]] = None) -> List[Tuple[int, str]]:
    """Return [(pid, comm)] of processes currently holding the video device."""
    if not os.path.exists(device):
        return []
    exclude = exclude_pids or set()
    pids: Set[int] = set()

    if shutil.which("fuser"):
        out = _run_cmd(["fuser", device], timeout=2.0)
        for tok in out.split():
            tok_clean = re.sub(r"[^0-9]", "", tok)
            if tok_clean:
                pids.add(int(tok_clean))
    elif shutil.which("lsof"):
        out = _run_cmd(["lsof", "-t", device], timeout=2.0)
        for tok in out.splitlines():
            tok = tok.strip()
            if tok.isdigit():
                pids.add(int(tok))

    holders: List[Tuple[int, str]] = []
    for pid in sorted(pids):
        if pid in exclude:
            continue
        comm = ""
        try:
            with open(f"/proc/{pid}/comm", "r", encoding="utf-8") as f:
                comm = f.read().strip()
        except OSError:
            continue
        if comm:
            holders.append((pid, comm))
    return holders
