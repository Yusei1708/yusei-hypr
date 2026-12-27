"""CLI entrypoint and single-instance Libadwaita application for Yusei Camera."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path
from typing import Optional

# Ensure repo or ~/.local/share/yusei-hypr is on sys.path
_PACKAGE_ROOT = Path(__file__).resolve().parent.parent
if str(_PACKAGE_ROOT) not in sys.path:
    sys.path.insert(0, str(_PACKAGE_ROOT))

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gio

from yusei_camera import APP_ID


def _parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        prog="yusei-camera",
        description="Yusei Camera — Ứng dụng chụp ảnh, quay video và quét tài liệu cho yusei-hypr",
    )
    parser.add_argument(
        "--mode",
        choices=("photo", "video", "document"),
        default=None,
        help="Chế độ mở mặc định (photo, video, document)",
    )
    parser.add_argument(
        "--stop-recording",
        action="store_true",
        help="Dừng quay video nếu Yusei Camera đang chạy",
    )
    parser.add_argument(
        "--focus",
        action="store_true",
        help="Đưa cửa sổ Yusei Camera đang mở lên trước",
    )
    return parser.parse_args(argv)


class YuseiCameraApp(Adw.Application):
    def __init__(self) -> None:
        super().__init__(
            application_id=APP_ID,
            flags=Gio.ApplicationFlags.HANDLES_COMMAND_LINE,
        )
        self._window = None

    def do_activate(self) -> None:  # noqa: D401
        self._ensure_window(None)

    def _ensure_window(self, mode: Optional[str]):
        if self._window is None:
            from yusei_camera.ui.window import CameraWindow

            self._window = CameraWindow(self, initial_mode=mode)
        elif mode is not None:
            self._window.set_mode_external(mode)
        self._window.present()
        return self._window

    def do_command_line(self, command_line: Gio.ApplicationCommandLine) -> int:
        raw_args = list(command_line.get_arguments())[1:]
        try:
            args = _parse_args(raw_args)
        except SystemExit as exc:
            return int(exc.code) if isinstance(exc.code, int) else 0

        if args.stop_recording:
            if self._window is not None:
                self._window.stop_recording_external()
            return 0

        self._ensure_window(args.mode)
        return 0


def main(argv: Optional[list[str]] = None) -> int:
    raw = list(sys.argv[1:] if argv is None else argv)
    # Answer --help before GTK initializes a display connection
    if "-h" in raw or "--help" in raw:
        _parse_args(raw)
        return 0
    app = YuseiCameraApp()
    return int(app.run([sys.argv[0], *raw]))


if __name__ == "__main__":
    raise SystemExit(main())
