"""In-app Gallery dialog for browsing, previewing, copying, and trashing captures."""

from __future__ import annotations

import threading
from datetime import datetime
from pathlib import Path
from typing import Callable, List, Optional

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gdk, GLib, Gtk

from yusei_camera.core.gallery import (
    MediaItem,
    copy_image_to_clipboard,
    format_file_size,
    get_default_cache_dir,
    get_thumbnail_path,
    open_path,
    scan_media,
    trash_media,
)


class GalleryDialog(Adw.Dialog):
    """Modal gallery dialog showing photos and videos from Yusei Camera folders."""

    def __init__(
        self,
        photo_dir: Path,
        video_dir: Path,
        *,
        on_changed: Optional[Callable[[], None]] = None,
    ) -> None:
        super().__init__()
        self.photo_dir = photo_dir
        self.video_dir = video_dir
        self._on_changed = on_changed
        self._items: List[MediaItem] = []
        self._selected: Optional[MediaItem] = None
        self._cache_dir = get_default_cache_dir()

        self.set_title("Thư viện ảnh & video")
        self.set_content_width(920)
        self.set_content_height(600)

        toolbar_view = Adw.ToolbarView()
        header = Adw.HeaderBar()
        refresh_btn = Gtk.Button(icon_name="view-refresh-symbolic", tooltip_text="Làm mới")
        refresh_btn.connect("clicked", lambda *_: self.reload_items())
        header.pack_start(refresh_btn)

        open_photos_btn = Gtk.Button(label="Thư mục ảnh")
        open_photos_btn.connect("clicked", lambda *_: open_path(self.photo_dir))
        open_videos_btn = Gtk.Button(label="Thư mục video")
        open_videos_btn.connect("clicked", lambda *_: open_path(self.video_dir))
        header.pack_end(open_videos_btn)
        header.pack_end(open_photos_btn)
        toolbar_view.add_top_bar(header)

        self._stack = Gtk.Stack()
        self._stack.set_transition_type(Gtk.StackTransitionType.CROSSFADE)

        # Empty state
        empty_page = Adw.StatusPage()
        empty_page.set_icon_name("camera-photo-symbolic")
        empty_page.set_title("Chưa có ảnh hoặc video nào")
        empty_page.set_description("Ảnh lưu tại ~/Pictures/Camera · Video lưu tại ~/Videos/Webcam")
        self._stack.add_named(empty_page, "empty")

        # Main split view
        paned = Gtk.Paned(orientation=Gtk.Orientation.HORIZONTAL)
        paned.set_position(330)
        paned.set_shrink_start_child(False)
        paned.set_shrink_end_child(False)

        left_scroll = Gtk.ScrolledWindow()
        left_scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        self._flow = Gtk.FlowBox()
        self._flow.set_valign(Gtk.Align.START)
        self._flow.set_max_children_per_line(3)
        self._flow.set_min_children_per_line(2)
        self._flow.set_selection_mode(Gtk.SelectionMode.SINGLE)
        self._flow.set_row_spacing(8)
        self._flow.set_column_spacing(8)
        self._flow.set_margin_top(12)
        self._flow.set_margin_bottom(12)
        self._flow.set_margin_start(12)
        self._flow.set_margin_end(12)
        self._flow.connect("selected-children-changed", self._on_selection_changed)
        left_scroll.set_child(self._flow)
        paned.set_start_child(left_scroll)

        # Right preview pane
        right_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        right_box.set_margin_top(14)
        right_box.set_margin_bottom(14)
        right_box.set_margin_start(16)
        right_box.set_margin_end(16)

        preview_frame = Gtk.Frame()
        preview_frame.set_vexpand(True)
        self._preview_overlay = Gtk.Overlay()
        self._preview_pic = Gtk.Picture()
        self._preview_pic.set_content_fit(Gtk.ContentFit.CONTAIN)
        self._preview_pic.set_can_shrink(True)
        self._preview_pic.set_hexpand(True)
        self._preview_pic.set_vexpand(True)
        self._preview_overlay.set_child(self._preview_pic)

        self._play_hint = Gtk.Button(icon_name="media-playback-start-symbolic")
        self._play_hint.add_css_class("osd")
        self._play_hint.add_css_class("circular")
        self._play_hint.set_halign(Gtk.Align.CENTER)
        self._play_hint.set_valign(Gtk.Align.CENTER)
        self._play_hint.set_tooltip_text("Phát video")
        self._play_hint.connect("clicked", self._on_open_clicked)
        self._play_hint.set_visible(False)
        self._preview_overlay.add_overlay(self._play_hint)
        preview_frame.set_child(self._preview_overlay)
        right_box.append(preview_frame)

        self._meta_label = Gtk.Label(xalign=0)
        self._meta_label.add_css_class("caption")
        self._meta_label.add_css_class("dim-label")
        self._meta_label.set_ellipsize(3)  # Pango.EllipsizeMode.END
        right_box.append(self._meta_label)

        actions = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        actions.set_halign(Gtk.Align.END)

        self._open_btn = Gtk.Button(label="Mở")
        self._open_btn.add_css_class("suggested-action")
        self._open_btn.connect("clicked", self._on_open_clicked)
        actions.append(self._open_btn)

        self._folder_btn = Gtk.Button(label="Thư mục")
        self._folder_btn.connect("clicked", self._on_folder_clicked)
        actions.append(self._folder_btn)

        self._copy_btn = Gtk.Button(label="Sao chép ảnh")
        self._copy_btn.connect("clicked", self._on_copy_clicked)
        actions.append(self._copy_btn)

        self._trash_btn = Gtk.Button(label="Xoá")
        self._trash_btn.add_css_class("destructive-action")
        self._trash_btn.connect("clicked", self._on_trash_clicked)
        actions.append(self._trash_btn)

        right_box.append(actions)
        paned.set_end_child(right_box)
        self._stack.add_named(paned, "content")

        self._toast_overlay = Adw.ToastOverlay()
        self._toast_overlay.set_child(self._stack)
        toolbar_view.set_content(self._toast_overlay)
        self.set_child(toolbar_view)

        self.reload_items()

    def reload_items(self) -> None:
        while True:
            child = self._flow.get_first_child()
            if child is None:
                break
            self._flow.remove(child)

        self._items = scan_media(self.photo_dir, self.video_dir, limit=120)
        if not self._items:
            self._selected = None
            self._stack.set_visible_child_name("empty")
            return

        self._stack.set_visible_child_name("content")
        for idx, item in enumerate(self._items):
            overlay = Gtk.Overlay()
            overlay.add_css_class("gallery-tile")
            pic = Gtk.Picture()
            pic.set_size_request(92, 92)
            pic.set_content_fit(Gtk.ContentFit.COVER)
            overlay.set_child(pic)

            if item.media_type == "video":
                badge = Gtk.Label(label="VIDEO")
                badge.add_css_class("gallery-tile-badge")
                badge.set_halign(Gtk.Align.START)
                badge.set_valign(Gtk.Align.END)
                badge.set_margin_start(4)
                badge.set_margin_bottom(4)
                overlay.add_overlay(badge)

            child = Gtk.FlowBoxChild()
            child.set_child(overlay)
            child.item_index = idx  # type: ignore[attr-defined]
            self._flow.append(child)
            self._load_thumb_async(item, pic)

        first = self._flow.get_child_at_index(0)
        if first is not None:
            self._flow.select_child(first)

    def _load_thumb_async(self, item: MediaItem, pic: Gtk.Picture) -> None:
        def worker() -> None:
            thumb = get_thumbnail_path(item, self._cache_dir, size=200)
            if thumb is None:
                return
            try:
                tex = Gdk.Texture.new_from_filename(str(thumb))
            except Exception:
                return
            GLib.idle_add(pic.set_paintable, tex)

        threading.Thread(target=worker, daemon=True).start()

    def _on_selection_changed(self, flow: Gtk.FlowBox) -> None:
        selected = flow.get_selected_children()
        if not selected:
            return
        idx = getattr(selected[0], "item_index", -1)
        if idx < 0 or idx >= len(self._items):
            return
        item = self._items[idx]
        self._selected = item

        dt = datetime.fromtimestamp(item.mtime).strftime("%Y-%m-%d %H:%M:%S")
        kind = "Video" if item.media_type == "video" else "Ảnh"
        self._meta_label.set_text(f"{item.path.name}  •  {kind}  •  {format_file_size(item.size_bytes)}  •  {dt}")
        self._copy_btn.set_visible(item.media_type == "photo")
        self._play_hint.set_visible(item.media_type == "video")
        self._open_btn.set_label("Phát video" if item.media_type == "video" else "Mở ảnh")

        def load_preview() -> None:
            target = item.path if item.media_type == "photo" else get_thumbnail_path(item, self._cache_dir, size=720)
            if target is None or not target.exists():
                return
            try:
                tex = Gdk.Texture.new_from_filename(str(target))
            except Exception:
                return

            def apply() -> bool:
                if self._selected == item:
                    self._preview_pic.set_paintable(tex)
                return False

            GLib.idle_add(apply)

        threading.Thread(target=load_preview, daemon=True).start()

    def _toast(self, message: str) -> None:
        self._toast_overlay.add_toast(Adw.Toast.new(message))

    def _on_open_clicked(self, *_) -> None:
        if self._selected:
            open_path(self._selected.path)

    def _on_folder_clicked(self, *_) -> None:
        if self._selected:
            open_path(self._selected.path.parent)

    def _on_copy_clicked(self, *_) -> None:
        if self._selected and self._selected.media_type == "photo":
            ok = copy_image_to_clipboard(self._selected.path)
            self._toast("Đã sao chép ảnh vào clipboard." if ok else "Không thể sao chép ảnh.")

    def _on_trash_clicked(self, *_) -> None:
        if not self._selected:
            return
        name = self._selected.path.name
        if trash_media(self._selected.path):
            self._toast(f"Đã chuyển '{name}' vào thùng rác.")
            self.reload_items()
            if self._on_changed:
                self._on_changed()
        else:
            self._toast(f"Không thể xoá '{name}'.")
