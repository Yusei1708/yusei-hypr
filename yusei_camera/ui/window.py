"""Main GTK4 + Libadwaita Camera Window modeled after Windows 11 Camera."""

from __future__ import annotations

import threading
import time
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gdk, GLib, Gtk

from yusei_camera.core.config import CameraConfigStore
from yusei_camera.core.devices import (
    AudioSource,
    CameraDevice,
    V4L2Control,
    list_audio_sources,
    list_cameras,
    list_controls,
    reset_controls_to_default,
    set_control,
)
from yusei_camera.core.gallery import (
    get_default_cache_dir,
    get_thumbnail_path,
    play_shutter_sound,
    scan_media,
)
from yusei_camera.core.pipeline import (
    CameraEngine,
    format_duration,
    process_rgb_frame,
    run_document_ocr,
)
from yusei_camera.ui.gallery_dialog import GalleryDialog
from yusei_camera.ui.settings_dialog import CameraSettingsDialog

_GRID_CYCLE = ["off", "thirds", "crosshair", "square"]
_GRID_LABELS = {"off": "Lưới: Tắt", "thirds": "Lưới: 3×3", "crosshair": "Lưới: Tâm", "square": "Lưới: 1:1"}
_TIMER_CYCLE = [0, 2, 5, 10]


def _load_css() -> None:
    css_path = Path(__file__).with_name("style.css")
    if not css_path.exists():
        return
    provider = Gtk.CssProvider()
    provider.load_from_path(str(css_path))
    display = Gdk.Display.get_default()
    if display is not None:
        Gtk.StyleContext.add_provider_for_display(
            display,
            provider,
            Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
        )


class CameraWindow(Adw.ApplicationWindow):
    """Floating dark-studio Camera window with Windows 11 Camera controls."""

    def __init__(self, app: Adw.Application, initial_mode: Optional[str] = None) -> None:
        super().__init__(application=app)
        _load_css()

        self._store = CameraConfigStore()
        self._config: Dict[str, Any] = self._store.load()
        if initial_mode in ("photo", "video", "document"):
            self._config["mode"] = initial_mode
            self._store.save(self._config)

        self._cameras: List[CameraDevice] = []
        self._audio_sources: List[AudioSource] = []
        self._controls: Dict[str, V4L2Control] = {}
        self._zoom: float = 1.0
        self._cache_dir = get_default_cache_dir()

        self._frame_lock = threading.Lock()
        self._pending_frame: Optional[Tuple[int, int, bytes]] = None
        self._frame_scheduled = False

        self._countdown_remaining = 0
        self._countdown_source_id: Optional[int] = None
        self._flash_alpha = 0.0
        self._flash_source_id: Optional[int] = None
        self._timer_source_id: Optional[int] = None
        self._dot_phase = True
        self._closing = False

        self._engine = CameraEngine(
            on_frame=self._on_engine_frame,
            on_error=self._on_engine_error,
            on_state_change=self._on_engine_state_change,
        )

        self.set_title("Yusei Camera")
        self.set_default_size(1160, 700)
        self.set_size_request(760, 500)
        self.add_css_class("camera-window")

        self._build_ui()
        self.connect("close-request", self._on_close_request)

        key_ctrl = Gtk.EventControllerKey()
        key_ctrl.connect("key-pressed", self._on_key_pressed)
        self.add_controller(key_ctrl)

        self._discover_and_start()

    def _build_ui(self) -> None:
        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self._toast_overlay = Adw.ToastOverlay()
        self._toast_overlay.set_child(outer)
        self.set_content(self._toast_overlay)

        header = Adw.HeaderBar()
        header.add_css_class("camera-header")
        title_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        title_box.append(Gtk.Image.new_from_icon_name("camera-photo-symbolic"))
        title_lbl = Gtk.Label(label="Camera")
        title_lbl.add_css_class("title")
        title_box.append(title_lbl)
        self._cam_subtitle = Gtk.Label(label="")
        self._cam_subtitle.add_css_class("caption")
        self._cam_subtitle.add_css_class("dim-label")
        title_box.append(self._cam_subtitle)
        header.set_title_widget(title_box)
        outer.append(header)

        overlay = Gtk.Overlay()
        overlay.add_css_class("camera-canvas")
        overlay.set_vexpand(True)
        overlay.set_hexpand(True)
        outer.append(overlay)

        # Base layer: Live camera viewfinder
        self._picture = Gtk.Picture()
        self._picture.set_content_fit(Gtk.ContentFit.CONTAIN)
        self._picture.set_can_shrink(True)
        self._picture.set_hexpand(True)
        self._picture.set_vexpand(True)
        overlay.set_child(self._picture)

        # Overlay 1: Cairo grid / countdown / shutter flash
        self._canvas_overlay = Gtk.DrawingArea()
        self._canvas_overlay.set_can_target(False)
        self._canvas_overlay.set_hexpand(True)
        self._canvas_overlay.set_vexpand(True)
        self._canvas_overlay.set_draw_func(self._draw_overlay)
        overlay.add_overlay(self._canvas_overlay)

        # Overlay 2: Top floating bar
        top_bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=2)
        top_bar.add_css_class("glass-pill")
        top_bar.set_halign(Gtk.Align.CENTER)
        top_bar.set_valign(Gtk.Align.START)
        top_bar.set_margin_top(14)

        self._switch_cam_btn = Gtk.Button(icon_name="camera-switch-symbolic", tooltip_text="Đổi camera")
        self._switch_cam_btn.add_css_class("topbar-btn")
        self._switch_cam_btn.connect("clicked", self._on_switch_camera)
        self._switch_cam_btn.set_visible(False)
        top_bar.append(self._switch_cam_btn)

        self._timer_btn = Gtk.Button(label="Tắt", tooltip_text="Hẹn giờ chụp")
        self._timer_btn.set_icon_name("alarm-symbolic")
        self._timer_btn.add_css_class("topbar-btn")
        self._timer_btn.connect("clicked", self._on_cycle_timer)
        top_bar.append(self._timer_btn)

        self._grid_btn = Gtk.Button(tooltip_text="Lưới căn khung")
        self._grid_btn.add_css_class("topbar-btn")
        self._grid_btn.connect("clicked", self._on_cycle_grid)
        top_bar.append(self._grid_btn)

        self._mirror_btn = Gtk.ToggleButton(
            icon_name="object-flip-horizontal-symbolic",
            tooltip_text="Lật gương xem trước",
        )
        self._mirror_btn.add_css_class("topbar-btn")
        self._mirror_btn.set_active(bool(self._config.get("mirror_preview", True)))
        self._mirror_btn.connect("toggled", self._on_mirror_toggled)
        top_bar.append(self._mirror_btn)

        self._pro_btn = Gtk.ToggleButton(label="Pro", tooltip_text="Bật/tắt thanh chỉnh Pro")
        self._pro_btn.add_css_class("topbar-btn")
        self._pro_btn.connect("toggled", self._on_pro_toggled)
        top_bar.append(self._pro_btn)

        settings_btn = Gtk.Button(icon_name="emblem-system-symbolic", tooltip_text="Cài đặt Camera")
        settings_btn.add_css_class("topbar-btn")
        settings_btn.connect("clicked", self._on_open_settings)
        top_bar.append(settings_btn)

        overlay.add_overlay(top_bar)

        # Overlay 3: Left Pro Controls rail
        self._pro_panel = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        self._pro_panel.add_css_class("glass-panel")
        self._pro_panel.set_halign(Gtk.Align.START)
        self._pro_panel.set_valign(Gtk.Align.CENTER)
        self._pro_panel.set_margin_start(16)
        self._pro_panel.set_visible(False)
        overlay.add_overlay(self._pro_panel)

        # Overlay 4: Right Control Rail (Modes + Shutter + Recording aux)
        right_rail = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        right_rail.set_halign(Gtk.Align.END)
        right_rail.set_valign(Gtk.Align.CENTER)
        right_rail.set_margin_end(22)

        self._mode_buttons: Dict[str, Gtk.Button] = {}
        mode_defs = [
            ("photo", "camera-photo-symbolic", "Ảnh"),
            ("video", "camera-video-symbolic", "Video"),
            ("document", "document-properties-symbolic", "Tài liệu"),
        ]
        modes_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        modes_box.set_halign(Gtk.Align.CENTER)
        for mode_id, icon_name, caption in mode_defs:
            col = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
            col.set_halign(Gtk.Align.CENTER)
            btn = Gtk.Button(icon_name=icon_name, tooltip_text=f"Chế độ {caption}")
            btn.add_css_class("mode-btn")
            btn.connect("clicked", lambda _, m=mode_id: self._set_mode(m))
            lbl = Gtk.Label(label=caption)
            lbl.add_css_class("mode-caption")
            col.append(btn)
            col.append(lbl)
            modes_box.append(col)
            self._mode_buttons[mode_id] = btn
        right_rail.append(modes_box)

        # Signature circular Shutter / Record button
        self._shutter_btn = Gtk.Button()
        self._shutter_btn.add_css_class("shutter-outer")
        self._shutter_btn.set_halign(Gtk.Align.CENTER)
        self._shutter_inner = Gtk.Box()
        self._shutter_inner.add_css_class("shutter-inner")
        self._shutter_inner.set_halign(Gtk.Align.CENTER)
        self._shutter_inner.set_valign(Gtk.Align.CENTER)
        self._shutter_btn.set_child(self._shutter_inner)
        self._shutter_btn.connect("clicked", self._on_shutter_clicked)
        right_rail.append(self._shutter_btn)

        # Contextual recording controls (Pause/Resume + Snapshot while recording)
        self._rec_aux_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        self._rec_aux_box.set_halign(Gtk.Align.CENTER)
        self._rec_aux_box.set_visible(False)

        self._pause_btn = Gtk.Button(
            icon_name="media-playback-pause-symbolic",
            tooltip_text="Tạm dừng / Tiếp tục quay",
        )
        self._pause_btn.add_css_class("aux-circle-btn")
        self._pause_btn.connect("clicked", self._on_pause_resume_clicked)
        self._rec_aux_box.append(self._pause_btn)

        self._snap_while_rec_btn = Gtk.Button(
            icon_name="camera-photo-symbolic",
            tooltip_text="Chụp ảnh khi đang quay",
        )
        self._snap_while_rec_btn.add_css_class("aux-circle-btn")
        self._snap_while_rec_btn.connect("clicked", self._on_snap_while_recording)
        self._rec_aux_box.append(self._snap_while_rec_btn)

        right_rail.append(self._rec_aux_box)
        overlay.add_overlay(right_rail)

        # Overlay 5: Bottom-center recording status pill
        self._rec_pill = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        self._rec_pill.add_css_class("recording-pill")
        self._rec_pill.set_halign(Gtk.Align.CENTER)
        self._rec_pill.set_valign(Gtk.Align.END)
        self._rec_pill.set_margin_bottom(18)
        self._rec_pill.set_visible(False)

        self._rec_dot = Gtk.Label(label="●")
        self._rec_dot.add_css_class("recording-dot")
        self._rec_pill.append(self._rec_dot)

        self._rec_time_lbl = Gtk.Label(label="00:00")
        self._rec_time_lbl.add_css_class("recording-time")
        self._rec_pill.append(self._rec_time_lbl)

        self._rec_state_lbl = Gtk.Label(label="")
        self._rec_state_lbl.add_css_class("caption")
        self._rec_pill.append(self._rec_state_lbl)

        self._mic_icon = Gtk.Image.new_from_icon_name("audio-input-microphone-symbolic")
        self._rec_pill.append(self._mic_icon)
        overlay.add_overlay(self._rec_pill)

        # Overlay 6: Bottom-right Gallery Thumbnail Button
        self._gallery_btn = Gtk.Button(tooltip_text="Mở thư viện ảnh & video")
        self._gallery_btn.add_css_class("gallery-thumb-btn")
        self._gallery_btn.set_halign(Gtk.Align.END)
        self._gallery_btn.set_valign(Gtk.Align.END)
        self._gallery_btn.set_margin_end(22)
        self._gallery_btn.set_margin_bottom(18)
        self._gallery_pic = Gtk.Picture()
        self._gallery_pic.set_size_request(48, 48)
        self._gallery_pic.set_content_fit(Gtk.ContentFit.COVER)
        self._gallery_btn.set_child(Gtk.Image.new_from_icon_name("image-x-generic-symbolic"))
        self._gallery_btn.connect("clicked", self._on_open_gallery)
        overlay.add_overlay(self._gallery_btn)

        # Overlay 7: Error / Busy Card
        self._error_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        self._error_card.add_css_class("error-card")
        self._error_card.set_halign(Gtk.Align.CENTER)
        self._error_card.set_valign(Gtk.Align.CENTER)
        self._error_card.set_visible(False)

        err_icon = Gtk.Image.new_from_icon_name("camera-disabled-symbolic")
        err_icon.set_pixel_size(48)
        self._error_card.append(err_icon)

        self._error_title = Gtk.Label(label="Không thể mở camera")
        self._error_title.add_css_class("title-3")
        self._error_card.append(self._error_title)

        self._error_msg = Gtk.Label(label="", wrap=True, justify=Gtk.Justification.CENTER)
        self._error_msg.set_max_width_chars(48)
        self._error_card.append(self._error_msg)

        retry_btn = Gtk.Button(label="Thử lại")
        retry_btn.add_css_class("suggested-action")
        retry_btn.add_css_class("pill")
        retry_btn.set_halign(Gtk.Align.CENTER)
        retry_btn.connect("clicked", lambda *_: self._start_engine_preview())
        self._error_card.append(retry_btn)
        overlay.add_overlay(self._error_card)

        self._sync_topbar_labels()
        self._sync_mode_ui()

    def _discover_and_start(self) -> None:
        def worker() -> None:
            cams = list_cameras()
            mics = list_audio_sources(include_monitors=False)
            dev = self._config["device"]
            if cams and all(c.path != dev for c in cams):
                dev = cams[0].path
            ctrls = list_controls(dev)
            if "power_line_frequency" in ctrls:
                set_control(dev, "power_line_frequency", int(self._config.get("power_line_frequency", 1)))

            def apply() -> bool:
                self._cameras = cams
                self._audio_sources = mics
                self._controls = ctrls
                if cams:
                    matched = next((c for c in cams if c.path == dev), cams[0])
                    self._config["device"] = matched.path
                    self._cam_subtitle.set_text(matched.name)
                    if matched.modes and not any(
                        m.width == int(self._config["width"]) and m.height == int(self._config["height"])
                        for m in matched.modes
                    ):
                        # Pick best mode (prefer 1280x720@30 if available, else first)
                        m720 = next((m for m in matched.modes if m.width == 1280 and m.height == 720), matched.modes[0])
                        self._config["input_format"] = m720.input_format
                        self._config["width"] = m720.width
                        self._config["height"] = m720.height
                        self._config["fps"] = m720.fps
                    self._store.save(self._config)
                self._switch_cam_btn.set_visible(len(cams) > 1)
                self._rebuild_pro_panel()
                self._refresh_gallery_thumb()
                self._start_engine_preview()
                return False

            GLib.idle_add(apply)

        threading.Thread(target=worker, daemon=True).start()

    def _configure_engine(self) -> None:
        self._engine.configure(
            device=str(self._config["device"]),
            input_format=str(self._config["input_format"]),
            width=int(self._config["width"]),
            height=int(self._config["height"]),
            fps=int(self._config["fps"]),
            record_audio=bool(self._config.get("record_audio", True)),
            mic_source=str(self._config.get("mic_source", "default")),
            mirror_saved=bool(self._config.get("mirror_saved", False)),
            zoom=self._zoom,
        )

    def _start_engine_preview(self) -> None:
        self._error_card.set_visible(False)
        self._configure_engine()
        threading.Thread(target=self._engine.start_preview, daemon=True).start()

    def _rebuild_pro_panel(self) -> None:
        while True:
            child = self._pro_panel.get_first_child()
            if child is None:
                break
            self._pro_panel.remove(child)

        header = Gtk.Label(label="PRO MODE", xalign=0)
        header.add_css_class("pro-title")
        self._pro_panel.append(header)

        # Digital zoom slider (always available)
        zoom_lbl = Gtk.Label(label="Zoom số (1.0× – 3.0×)", xalign=0)
        zoom_lbl.add_css_class("pro-label")
        self._pro_panel.append(zoom_lbl)
        zoom_scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 1.0, 3.0, 0.1)
        zoom_scale.add_css_class("pro-scale")
        zoom_scale.set_draw_value(True)
        zoom_scale.set_value(self._zoom)
        zoom_scale.connect("value-changed", self._on_zoom_changed)
        self._pro_panel.append(zoom_scale)

        dev = str(self._config["device"])
        slider_defs = [
            ("brightness", "Độ sáng"),
            ("contrast", "Độ tương phản"),
            ("saturation", "Độ bão hoà"),
            ("sharpness", "Độ nét"),
        ]
        for key, label in slider_defs:
            ctrl = self._controls.get(key)
            if ctrl is None:
                continue
            lbl = Gtk.Label(label=label, xalign=0)
            lbl.add_css_class("pro-label")
            self._pro_panel.append(lbl)
            scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, ctrl.min_val, ctrl.max_val, ctrl.step)
            scale.add_css_class("pro-scale")
            scale.set_draw_value(True)
            scale.set_digits(0)
            scale.set_value(ctrl.value)
            scale.connect("value-changed", lambda s, k=key: set_control(dev, k, int(round(s.get_value()))))
            self._pro_panel.append(scale)

        # Auto Exposure toggle + manual exposure slider
        ae_ctrl = self._controls.get("auto_exposure")
        exp_ctrl = self._controls.get("exposure_time_absolute")
        if exp_ctrl is not None:
            exp_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
            exp_lbl = Gtk.Label(label="Phơi sáng tự động", xalign=0, hexpand=True)
            exp_lbl.add_css_class("pro-label")
            exp_row.append(exp_lbl)
            exp_scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, exp_ctrl.min_val, exp_ctrl.max_val, exp_ctrl.step)
            exp_scale.add_css_class("pro-scale")
            exp_scale.set_draw_value(True)
            exp_scale.set_digits(0)
            exp_scale.set_value(exp_ctrl.value)
            if ae_ctrl is not None:
                is_auto = ae_ctrl.value != 1
                exp_scale.set_sensitive(not is_auto)
                sw = Gtk.Switch(active=is_auto)

                def _toggle_ae(switch: Gtk.Switch, _pspec, sc=exp_scale):
                    auto_on = switch.get_active()
                    set_control(dev, "auto_exposure", 3 if auto_on else 1)
                    sc.set_sensitive(not auto_on)

                sw.connect("notify::active", _toggle_ae)
                exp_row.append(sw)
            exp_scale.connect("value-changed", lambda s: set_control(dev, "exposure_time_absolute", int(round(s.get_value()))))
            self._pro_panel.append(exp_row)
            self._pro_panel.append(exp_scale)

        # White balance auto toggle + temperature slider
        wba_ctrl = self._controls.get("white_balance_automatic")
        wbt_ctrl = self._controls.get("white_balance_temperature")
        if wbt_ctrl is not None:
            wb_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
            wb_lbl = Gtk.Label(label="Cân bằng trắng tự động", xalign=0, hexpand=True)
            wb_lbl.add_css_class("pro-label")
            wb_row.append(wb_lbl)
            wb_scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, wbt_ctrl.min_val, wbt_ctrl.max_val, max(10, wbt_ctrl.step))
            wb_scale.add_css_class("pro-scale")
            wb_scale.set_draw_value(True)
            wb_scale.set_digits(0)
            wb_scale.set_value(wbt_ctrl.value)
            if wba_ctrl is not None:
                is_auto = wba_ctrl.value == 1
                wb_scale.set_sensitive(not is_auto)
                sw = Gtk.Switch(active=is_auto)

                def _toggle_wb(switch: Gtk.Switch, _pspec, sc=wb_scale):
                    auto_on = switch.get_active()
                    set_control(dev, "white_balance_automatic", 1 if auto_on else 0)
                    sc.set_sensitive(not auto_on)

                sw.connect("notify::active", _toggle_wb)
                wb_row.append(sw)
            wb_scale.connect("value-changed", lambda s: set_control(dev, "white_balance_temperature", int(round(s.get_value()))))
            self._pro_panel.append(wb_row)
            self._pro_panel.append(wb_scale)

        reset_btn = Gtk.Button(label="Đặt lại mặc định")
        reset_btn.connect("clicked", self._on_reset_pro)
        self._pro_panel.append(reset_btn)

    def _on_zoom_changed(self, scale: Gtk.Scale) -> None:
        self._zoom = round(scale.get_value(), 1)
        self._engine.set_zoom(self._zoom)

    def _on_reset_pro(self, *_) -> None:
        self._zoom = 1.0
        self._engine.set_zoom(1.0)
        dev = str(self._config["device"])

        def worker() -> None:
            reset_controls_to_default(dev)
            ctrls = list_controls(dev)

            def apply() -> bool:
                self._controls = ctrls
                self._rebuild_pro_panel()
                self._toast("Đã đặt lại thông số camera mặc định.")
                return False

            GLib.idle_add(apply)

        threading.Thread(target=worker, daemon=True).start()

    def _sync_topbar_labels(self) -> None:
        t = int(self._config.get("timer_seconds", 0))
        self._timer_btn.set_label("Tắt" if t == 0 else f"{t}s")
        if t > 0:
            self._timer_btn.add_css_class("active")
        else:
            self._timer_btn.remove_css_class("active")

        g = str(self._config.get("grid_mode", "off"))
        self._grid_btn.set_label(_GRID_LABELS.get(g, "Lưới: Tắt"))
        if g != "off":
            self._grid_btn.add_css_class("active")
        else:
            self._grid_btn.remove_css_class("active")

    def _sync_mode_ui(self) -> None:
        mode = str(self._config.get("mode", "photo"))
        recording = self._engine.state in ("recording", "paused")
        for m_id, btn in self._mode_buttons.items():
            if m_id == mode:
                btn.add_css_class("active")
            else:
                btn.remove_css_class("active")
            btn.set_sensitive(not recording)

        for cls in ("mode-video", "mode-document", "recording"):
            self._shutter_inner.remove_css_class(cls)
        if mode == "video":
            self._shutter_inner.add_css_class("mode-video")
            if recording:
                self._shutter_inner.add_css_class("recording")
            self._shutter_btn.set_tooltip_text("Dừng quay video" if recording else "Bắt đầu quay video")
        elif mode == "document":
            self._shutter_inner.add_css_class("mode-document")
            self._shutter_btn.set_tooltip_text("Chụp tài liệu (tự động OCR)")
        else:
            self._shutter_btn.set_tooltip_text("Chụp ảnh")

        self._rec_aux_box.set_visible(recording)
        self._rec_pill.set_visible(recording)
        if recording:
            is_paused = self._engine.state == "paused"
            self._pause_btn.set_icon_name(
                "media-playback-start-symbolic" if is_paused else "media-playback-pause-symbolic"
            )
            self._rec_state_lbl.set_text("TẠM DỪNG" if is_paused else "")
            if is_paused:
                self._rec_dot.add_css_class("paused")
            else:
                self._rec_dot.remove_css_class("paused")
            mic_on = bool(self._config.get("record_audio", True))
            self._mic_icon.set_from_icon_name(
                "audio-input-microphone-symbolic" if mic_on else "microphone-disabled-symbolic"
            )
            self._start_rec_timer()
        else:
            self._stop_rec_timer()

    def _start_rec_timer(self) -> None:
        if self._timer_source_id is not None:
            return

        def tick() -> bool:
            if self._engine.state not in ("recording", "paused"):
                self._timer_source_id = None
                return False
            self._rec_time_lbl.set_text(format_duration(self._engine.get_elapsed_seconds()))
            if self._engine.state == "recording":
                self._dot_phase = not self._dot_phase
                self._rec_dot.set_opacity(1.0 if self._dot_phase else 0.35)
            else:
                self._rec_dot.set_opacity(1.0)
            return True

        self._timer_source_id = GLib.timeout_add(500, tick)

    def _stop_rec_timer(self) -> None:
        if self._timer_source_id is not None:
            GLib.source_remove(self._timer_source_id)
            self._timer_source_id = None

    def _set_mode(self, mode: str) -> None:
        if self._engine.state in ("recording", "paused"):
            return
        self._cancel_countdown()
        self._config["mode"] = mode
        self._store.save(self._config)
        self._sync_mode_ui()

    def set_mode_external(self, mode: str) -> None:
        self._set_mode(mode)

    def stop_recording_external(self) -> None:
        if self._engine.state in ("recording", "paused"):
            self._stop_recording_async(restart_preview=not self._closing)

    def _on_switch_camera(self, *_) -> None:
        if len(self._cameras) < 2 or self._engine.state in ("recording", "paused"):
            return
        cur = self._config["device"]
        idx = next((i for i, c in enumerate(self._cameras) if c.path == cur), 0)
        nxt = self._cameras[(idx + 1) % len(self._cameras)]
        self._config["device"] = nxt.path
        if nxt.modes:
            m = nxt.modes[0]
            self._config["input_format"] = m.input_format
            self._config["width"] = m.width
            self._config["height"] = m.height
            self._config["fps"] = m.fps
        self._store.save(self._config)
        self._cam_subtitle.set_text(nxt.name)
        self._controls = list_controls(nxt.path)
        self._rebuild_pro_panel()
        self._start_engine_preview()

    def _on_cycle_timer(self, *_) -> None:
        cur = int(self._config.get("timer_seconds", 0))
        idx = _TIMER_CYCLE.index(cur) if cur in _TIMER_CYCLE else 0
        self._config["timer_seconds"] = _TIMER_CYCLE[(idx + 1) % len(_TIMER_CYCLE)]
        self._store.save(self._config)
        self._sync_topbar_labels()

    def _on_cycle_grid(self, *_) -> None:
        cur = str(self._config.get("grid_mode", "off"))
        idx = _GRID_CYCLE.index(cur) if cur in _GRID_CYCLE else 0
        self._config["grid_mode"] = _GRID_CYCLE[(idx + 1) % len(_GRID_CYCLE)]
        self._store.save(self._config)
        self._sync_topbar_labels()
        self._canvas_overlay.queue_draw()

    def _on_mirror_toggled(self, btn: Gtk.ToggleButton) -> None:
        self._config["mirror_preview"] = btn.get_active()
        self._store.save(self._config)

    def _on_pro_toggled(self, btn: Gtk.ToggleButton) -> None:
        self._pro_panel.set_visible(btn.get_active())

    def _on_open_settings(self, *_) -> None:
        dlg = CameraSettingsDialog(
            self._config,
            self._cameras,
            self._audio_sources,
            on_change=self._on_settings_changed,
        )
        dlg.present(self)

    def _on_settings_changed(self, new_cfg: Dict[str, Any], restart_stream: bool) -> None:
        self._config = self._store.save(new_cfg)
        self._engine.set_mirror_saved(bool(self._config.get("mirror_saved", False)))
        if restart_stream and self._engine.state not in ("recording", "paused"):
            self._controls = list_controls(str(self._config["device"]))
            self._rebuild_pro_panel()
            self._start_engine_preview()

    def _on_open_gallery(self, *_) -> None:
        dlg = GalleryDialog(
            self._store.resolve_dir("photo_dir", self._config),
            self._store.resolve_dir("video_dir", self._config),
            on_changed=self._refresh_gallery_thumb,
        )
        dlg.present(self)

    def _on_shutter_clicked(self, *_) -> None:
        if self._countdown_source_id is not None:
            self._cancel_countdown()
            return

        mode = str(self._config.get("mode", "photo"))
        if mode == "video":
            if self._engine.state in ("recording", "paused"):
                self._stop_recording_async(restart_preview=True)
            else:
                timer = int(self._config.get("timer_seconds", 0))
                if timer > 0:
                    self._start_countdown(timer, self._start_recording_async)
                else:
                    self._start_recording_async()
        else:
            doc = mode == "document"
            timer = int(self._config.get("timer_seconds", 0))
            if timer > 0:
                self._start_countdown(timer, lambda: self._capture_photo_async(document_mode=doc))
            else:
                self._capture_photo_async(document_mode=doc)

    def _start_countdown(self, seconds: int, callback) -> None:
        self._countdown_remaining = seconds
        self._canvas_overlay.queue_draw()

        def tick() -> bool:
            self._countdown_remaining -= 1
            if self._countdown_remaining <= 0:
                self._countdown_source_id = None
                self._countdown_remaining = 0
                self._canvas_overlay.queue_draw()
                callback()
                return False
            self._canvas_overlay.queue_draw()
            return True

        self._countdown_source_id = GLib.timeout_add_seconds(1, tick)

    def _cancel_countdown(self) -> None:
        if self._countdown_source_id is not None:
            GLib.source_remove(self._countdown_source_id)
            self._countdown_source_id = None
        self._countdown_remaining = 0
        self._canvas_overlay.queue_draw()

    def _trigger_flash(self) -> None:
        self._flash_alpha = 0.85
        self._canvas_overlay.queue_draw()
        if self._flash_source_id is not None:
            GLib.source_remove(self._flash_source_id)

        def fade() -> bool:
            self._flash_alpha -= 0.17
            if self._flash_alpha <= 0.0:
                self._flash_alpha = 0.0
                self._flash_source_id = None
                self._canvas_overlay.queue_draw()
                return False
            self._canvas_overlay.queue_draw()
            return True

        self._flash_source_id = GLib.timeout_add(25, fade)

    def _capture_photo_async(self, *, document_mode: bool = False) -> None:
        play_shutter_sound(bool(self._config.get("shutter_sound", True)))
        self._trigger_flash()
        photo_dir = self._store.resolve_dir("photo_dir", self._config)
        fmt = str(self._config.get("photo_format", "jpg"))
        quality = int(self._config.get("photo_quality", 92))
        mirror = bool(self._config.get("mirror_saved", False))
        do_ocr = document_mode and bool(self._config.get("document_ocr", True))
        zoom = self._zoom

        def worker() -> None:
            saved = self._engine.capture_photo(
                photo_dir,
                fmt=fmt,
                quality=quality,
                mirror=mirror,
                zoom=zoom,
                document_mode=document_mode,
            )
            if saved is None:
                GLib.idle_add(self._toast, "Chưa có khung hình từ camera để chụp.")
                return
            ocr_len = 0
            if do_ocr:
                txt = run_document_ocr(saved)
                ocr_len = len(txt)

            def done() -> bool:
                if do_ocr and ocr_len > 0:
                    self._toast(f"Đã lưu {saved.name} & copy {ocr_len} ký tự OCR vào clipboard.")
                elif do_ocr:
                    self._toast(f"Đã lưu tài liệu {saved.name} (không phát hiện chữ).")
                else:
                    self._toast(f"Đã lưu ảnh {saved.name}")
                self._refresh_gallery_thumb()
                return False

            GLib.idle_add(done)

        threading.Thread(target=worker, daemon=True).start()

    def _start_recording_async(self) -> None:
        self._configure_engine()
        video_dir = self._store.resolve_dir("video_dir", self._config)
        play_shutter_sound(bool(self._config.get("shutter_sound", True)))

        def worker() -> None:
            ok = self._engine.start_recording(video_dir)
            if ok:
                GLib.idle_add(self._toast, "Đang quay video...")

        threading.Thread(target=worker, daemon=True).start()

    def _stop_recording_async(self, *, restart_preview: bool) -> None:
        play_shutter_sound(bool(self._config.get("shutter_sound", True)))

        def worker() -> None:
            saved = self._engine.stop_recording(restart_preview=restart_preview)

            def done() -> bool:
                if saved is not None:
                    self._toast(f"Đã lưu video {saved.name}")
                else:
                    self._toast("Đã dừng quay video.")
                self._refresh_gallery_thumb()
                return False

            GLib.idle_add(done)

        threading.Thread(target=worker, daemon=True).start()

    def _on_pause_resume_clicked(self, *_) -> None:
        def worker() -> None:
            if self._engine.state == "recording":
                self._engine.pause_recording()
                GLib.idle_add(self._toast, "Đã tạm dừng quay.")
            elif self._engine.state == "paused":
                self._engine.resume_recording()
                GLib.idle_add(self._toast, "Tiếp tục quay...")

        threading.Thread(target=worker, daemon=True).start()

    def _on_snap_while_recording(self, *_) -> None:
        self._capture_photo_async(document_mode=False)

    def _refresh_gallery_thumb(self) -> None:
        photo_dir = self._store.resolve_dir("photo_dir", self._config)
        video_dir = self._store.resolve_dir("video_dir", self._config)

        def worker() -> None:
            items = scan_media(photo_dir, video_dir, limit=1)
            if not items:
                GLib.idle_add(
                    self._gallery_btn.set_child,
                    Gtk.Image.new_from_icon_name("image-x-generic-symbolic"),
                )
                return
            thumb = get_thumbnail_path(items[0], self._cache_dir, size=96)
            if thumb is None:
                return
            try:
                tex = Gdk.Texture.new_from_filename(str(thumb))
            except Exception:
                return

            def apply() -> bool:
                self._gallery_pic.set_paintable(tex)
                self._gallery_btn.set_child(self._gallery_pic)
                return False

            GLib.idle_add(apply)

        threading.Thread(target=worker, daemon=True).start()

    def _on_engine_frame(self, width: int, height: int, raw: bytes) -> None:
        with self._frame_lock:
            self._pending_frame = (width, height, raw)
            if self._frame_scheduled:
                return
            self._frame_scheduled = True
        GLib.idle_add(self._render_latest_frame)

    def _render_latest_frame(self) -> bool:
        with self._frame_lock:
            item = self._pending_frame
            self._pending_frame = None
            self._frame_scheduled = False
        if item is None or self._closing:
            return False

        w, h, raw = item
        mirror = bool(self._config.get("mirror_preview", True))
        if mirror or self._zoom > 1.01:
            raw = process_rgb_frame(raw, w, h, mirror=mirror, zoom=self._zoom)
        gbytes = GLib.Bytes.new(raw)
        tex = Gdk.MemoryTexture.new(w, h, Gdk.MemoryFormat.R8G8B8, gbytes, w * 3)
        self._picture.set_paintable(tex)
        return False

    def _on_engine_error(self, message: str) -> None:
        def show() -> bool:
            self._error_msg.set_text(message)
            self._error_card.set_visible(True)
            return False

        GLib.idle_add(show)

    def _on_engine_state_change(self, _new_state: str) -> None:
        GLib.idle_add(self._sync_mode_ui)

    def _draw_overlay(self, _area: Gtk.DrawingArea, cr, width: int, height: int) -> None:
        grid = str(self._config.get("grid_mode", "off"))
        if grid == "thirds":
            cr.set_source_rgba(1.0, 1.0, 1.0, 0.36)
            cr.set_line_width(1.0)
            for i in (1, 2):
                x = width * i / 3.0
                y = height * i / 3.0
                cr.move_to(x, 0)
                cr.line_to(x, height)
                cr.move_to(0, y)
                cr.line_to(width, y)
            cr.stroke()
        elif grid == "crosshair":
            cx, cy = width / 2.0, height / 2.0
            cr.set_source_rgba(1.0, 1.0, 1.0, 0.45)
            cr.set_line_width(1.2)
            cr.move_to(cx - 28, cy)
            cr.line_to(cx + 28, cy)
            cr.move_to(cx, cy - 28)
            cr.line_to(cx, cy + 28)
            cr.stroke()
        elif grid == "square":
            side = min(width, height) * 0.88
            sx = (width - side) / 2.0
            sy = (height - side) / 2.0
            cr.set_source_rgba(0.0, 0.0, 0.0, 0.38)
            cr.rectangle(0, 0, sx, height)
            cr.rectangle(sx + side, 0, width - (sx + side), height)
            cr.fill()
            cr.set_source_rgba(1.0, 1.0, 1.0, 0.55)
            cr.set_line_width(1.4)
            cr.rectangle(sx, sy, side, side)
            cr.stroke()

        if self._countdown_remaining > 0:
            txt = str(self._countdown_remaining)
            cr.select_font_face("Sans", 0, 1)  # NORMAL, BOLD
            cr.set_font_size(min(width, height) * 0.24)
            ext = cr.text_extents(txt)
            tx = (width - ext.width) / 2.0 - ext.x_bearing
            ty = (height - ext.height) / 2.0 - ext.y_bearing
            cr.set_source_rgba(0.0, 0.0, 0.0, 0.45)
            cr.move_to(tx + 3, ty + 3)
            cr.show_text(txt)
            cr.set_source_rgba(1.0, 1.0, 1.0, 0.92)
            cr.move_to(tx, ty)
            cr.show_text(txt)

        if self._flash_alpha > 0.0:
            cr.set_source_rgba(1.0, 1.0, 1.0, self._flash_alpha)
            cr.rectangle(0, 0, width, height)
            cr.fill()

    def _on_key_pressed(self, _ctrl, keyval: int, _keycode: int, _state) -> bool:
        if keyval == Gdk.KEY_space:
            self._on_shutter_clicked()
            return True
        if keyval == Gdk.KEY_Escape and self._countdown_source_id is not None:
            self._cancel_countdown()
            return True
        return False

    def _toast(self, message: str) -> None:
        self._toast_overlay.add_toast(Adw.Toast.new(message))

    def _on_close_request(self, *_) -> bool:
        self._closing = True
        self._cancel_countdown()
        self._stop_rec_timer()
        self._engine.stop_all()
        return False
