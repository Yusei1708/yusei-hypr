"""Libadwaita Preferences dialog for Yusei Camera."""

from __future__ import annotations

import os
from pathlib import Path
from typing import Any, Callable, Dict, List

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gtk

from yusei_camera.core.devices import AudioSource, CameraDevice, set_control
from yusei_camera.core.gallery import open_path


class CameraSettingsDialog(Adw.PreferencesDialog):
    """Preferences dialog mirroring Windows 11 Camera settings."""

    def __init__(
        self,
        config: Dict[str, Any],
        cameras: List[CameraDevice],
        audio_sources: List[AudioSource],
        *,
        on_change: Callable[[Dict[str, Any], bool], None],
    ) -> None:
        super().__init__()
        self._config = dict(config)
        self._cameras = cameras
        self._audio_sources = audio_sources
        self._on_change = on_change
        self._loading = True

        self.set_title("Cài đặt Camera")
        page = Adw.PreferencesPage(title="Chung", icon_name="camera-photo-symbolic")
        self.add(page)

        # ── Group 1: Camera & Quality ──
        cam_group = Adw.PreferencesGroup(title="Camera & Chất lượng")
        page.add(cam_group)

        self._cam_row = Adw.ComboRow(title="Thiết bị camera")
        cam_labels = [f"{c.name} ({c.path})" for c in cameras] or [self._config["device"]]
        self._cam_row.set_model(Gtk.StringList.new(cam_labels))
        cur_cam_idx = 0
        for i, c in enumerate(cameras):
            if c.path == self._config["device"]:
                cur_cam_idx = i
                break
        self._cam_row.set_selected(cur_cam_idx)
        self._cam_row.connect("notify::selected", self._on_camera_selected)
        cam_group.add(self._cam_row)

        self._res_row = Adw.ComboRow(title="Độ phân giải & FPS")
        self._modes_for_ui: List[Any] = []
        self._populate_modes(cameras[cur_cam_idx] if cameras else None)
        self._res_row.connect("notify::selected", self._on_mode_selected)
        cam_group.add(self._res_row)

        self._flicker_row = Adw.ComboRow(
            title="Chống nhấp nháy đèn (Flicker)",
            subtitle="Khuyến nghị 50 Hz tại Việt Nam",
        )
        self._flicker_row.set_model(Gtk.StringList.new(["Tắt", "50 Hz", "60 Hz"]))
        self._flicker_row.set_selected(int(self._config.get("power_line_frequency", 1)))
        self._flicker_row.connect("notify::selected", self._on_flicker_selected)
        cam_group.add(self._flicker_row)

        # ── Group 2: Photos & Document OCR ──
        photo_group = Adw.PreferencesGroup(title="Ảnh & Tài liệu")
        page.add(photo_group)

        self._photo_fmt_row = Adw.ComboRow(title="Định dạng ảnh")
        self._photo_fmt_row.set_model(Gtk.StringList.new(["JPG (Nhẹ, tương thích cao)", "PNG (Không nén)"]))
        self._photo_fmt_row.set_selected(1 if self._config.get("photo_format") == "png" else 0)
        self._photo_fmt_row.connect("notify::selected", self._on_photo_fmt_selected)
        photo_group.add(self._photo_fmt_row)

        self._mirror_saved_row = Adw.SwitchRow(
            title="Lật gương file đã lưu",
            subtitle="Lưu ảnh/video theo chiều gương giống khung xem trước",
        )
        self._mirror_saved_row.set_active(bool(self._config.get("mirror_saved", False)))
        self._mirror_saved_row.connect("notify::active", lambda r, *_: self._update("mirror_saved", r.get_active(), False))
        photo_group.add(self._mirror_saved_row)

        self._ocr_row = Adw.SwitchRow(
            title="Tự động OCR ở chế độ Tài liệu",
            subtitle="Trích xuất chữ Việt + Anh vào clipboard bằng Tesseract",
        )
        self._ocr_row.set_active(bool(self._config.get("document_ocr", True)))
        self._ocr_row.connect("notify::active", lambda r, *_: self._update("document_ocr", r.get_active(), False))
        photo_group.add(self._ocr_row)

        self._sound_row = Adw.SwitchRow(title="Âm thanh màn trập")
        self._sound_row.set_active(bool(self._config.get("shutter_sound", True)))
        self._sound_row.connect("notify::active", lambda r, *_: self._update("shutter_sound", r.get_active(), False))
        photo_group.add(self._sound_row)

        # ── Group 3: Video & Microphone ──
        vid_group = Adw.PreferencesGroup(title="Video & Micro")
        page.add(vid_group)

        self._audio_row = Adw.SwitchRow(title="Ghi âm micro khi quay video")
        self._audio_row.set_active(bool(self._config.get("record_audio", True)))
        self._audio_row.connect("notify::active", lambda r, *_: self._update("record_audio", r.get_active(), False))
        vid_group.add(self._audio_row)

        self._mic_values = ["default"] + [s.name for s in audio_sources]
        mic_labels = ["Mặc định hệ thống (PipeWire)"] + [s.description for s in audio_sources]
        self._mic_row = Adw.ComboRow(title="Nguồn micro")
        self._mic_row.set_model(Gtk.StringList.new(mic_labels))
        cur_mic = self._config.get("mic_source", "default")
        self._mic_row.set_selected(self._mic_values.index(cur_mic) if cur_mic in self._mic_values else 0)
        self._mic_row.connect("notify::selected", self._on_mic_selected)
        vid_group.add(self._mic_row)

        # ── Group 4: Storage Folders ──
        dir_group = Adw.PreferencesGroup(title="Thư mục lưu trữ")
        page.add(dir_group)

        for title, key in (
            ("Thư mục ảnh", "photo_dir"),
            ("Thư mục video", "video_dir"),
        ):
            raw_path = str(self._config.get(key, ""))
            expanded = Path(os.path.expanduser(raw_path))
            row = Adw.ActionRow(title=title, subtitle=raw_path)
            btn = Gtk.Button(label="Mở thư mục", valign=Gtk.Align.CENTER)
            btn.connect("clicked", lambda _, p=expanded: (p.mkdir(parents=True, exist_ok=True), open_path(p)))
            row.add_suffix(btn)
            dir_group.add(row)

        self._loading = False

    def _populate_modes(self, cam: CameraDevice | None) -> None:
        self._modes_for_ui = cam.modes if cam else []
        labels = [m.label for m in self._modes_for_ui] or [
            f"{self._config['width']}×{self._config['height']} @ {self._config['fps']}fps"
        ]
        self._res_row.set_model(Gtk.StringList.new(labels))
        sel = 0
        for i, m in enumerate(self._modes_for_ui):
            if m.width == int(self._config["width"]) and m.height == int(self._config["height"]):
                sel = i
                break
        self._res_row.set_selected(sel)

    def _update(self, key: str, value: Any, restart_stream: bool) -> None:
        self._config[key] = value
        if not self._loading:
            self._on_change(dict(self._config), restart_stream)

    def _on_camera_selected(self, row: Adw.ComboRow, *_) -> None:
        if self._loading or not self._cameras:
            return
        idx = int(row.get_selected())
        if idx < 0 or idx >= len(self._cameras):
            return
        cam = self._cameras[idx]
        self._config["device"] = cam.path
        self._loading = True
        self._populate_modes(cam)
        self._loading = False
        if cam.modes:
            m = cam.modes[0]
            self._config["input_format"] = m.input_format
            self._config["width"] = m.width
            self._config["height"] = m.height
            self._config["fps"] = m.fps
        self._on_change(dict(self._config), True)

    def _on_mode_selected(self, row: Adw.ComboRow, *_) -> None:
        if self._loading or not self._modes_for_ui:
            return
        idx = int(row.get_selected())
        if idx < 0 or idx >= len(self._modes_for_ui):
            return
        m = self._modes_for_ui[idx]
        self._config["input_format"] = m.input_format
        self._config["width"] = m.width
        self._config["height"] = m.height
        self._config["fps"] = m.fps
        self._on_change(dict(self._config), True)

    def _on_flicker_selected(self, row: Adw.ComboRow, *_) -> None:
        val = int(row.get_selected())
        self._config["power_line_frequency"] = val
        if not self._loading:
            set_control(self._config["device"], "power_line_frequency", val)
            self._on_change(dict(self._config), False)

    def _on_photo_fmt_selected(self, row: Adw.ComboRow, *_) -> None:
        self._update("photo_format", "png" if int(row.get_selected()) == 1 else "jpg", False)

    def _on_mic_selected(self, row: Adw.ComboRow, *_) -> None:
        idx = int(row.get_selected())
        if 0 <= idx < len(self._mic_values):
            self._update("mic_source", self._mic_values[idx], False)
