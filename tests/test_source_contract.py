from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
FEATURES = (ROOT / "adwisp_features.lua").read_text(encoding="utf-8")
PANELS = (ROOT / "adwisp_panels.lua").read_text(encoding="utf-8")
UPDATER = (ROOT / "elements" / "Updater.lua").read_text(encoding="utf-8")
README = (ROOT / "README.md").read_text(encoding="utf-8")
LEGACY_README = (ROOT / "README.adwisp.md").read_text(encoding="utf-8")
MAIN = (ROOT / "main.lua").read_text(encoding="utf-8")
BUTTON = (ROOT / "elements" / "Button.lua").read_text(encoding="utf-8")
MENU = (ROOT / "elements" / "Menu.lua").read_text(encoding="utf-8")
TOP_BAR = (ROOT / "elements" / "TopBar.lua").read_text(encoding="utf-8")
TIMELINE = (ROOT / "elements" / "Timeline.lua").read_text(encoding="utf-8")
VOLUME = (ROOT / "elements" / "Volume.lua").read_text(encoding="utf-8")
ADWISP_VOLUME = (ROOT / "elements" / "AdwispVolume.lua").read_text(encoding="utf-8")
CONTROLS = (ROOT / "elements" / "Controls.lua").read_text(encoding="utf-8")
CURSOR = (ROOT / "lib" / "cursor.lua").read_text(encoding="utf-8")
SPEED = (ROOT / "elements" / "Speed.lua").read_text(encoding="utf-8")
MEDIA_INFO = (ROOT / "elements" / "MediaInfo.lua").read_text(encoding="utf-8")
PAUSE_INDICATOR = (ROOT / "elements" / "PauseIndicator.lua").read_text(encoding="utf-8")
BUFFERING_INDICATOR = (ROOT / "elements" / "BufferingIndicator.lua").read_text(encoding="utf-8")


class AdwispSourceContracts(unittest.TestCase):
    def test_library_lists_directories_and_known_media_types(self):
        self.assertIn("pcall(utils.readdir, path, 'dirs')", FEATURES)
        self.assertIn("pcall(utils.readdir, path, 'files')", FEATURES)
        for extension in ("mp4", "mkv", "webm", "mov", "m4v", "mp3", "flac", "ogg"):
            self.assertRegex(FEATURES, rf"\b{extension}\s*=\s*true")

    def test_library_rejects_special_files_and_pages_cached_directory_entries(self):
        self.assertIn("if info.is_file then return 'file' end", FEATURES)
        self.assertIn("local library_cache = {}", FEATURES)
        self.assertIn("mp.get_time() - cached.time < 5", FEATURES)
        self.assertIn("library_page_size = 60", FEATURES)
        self.assertIn("value = 'library-page:next'", FEATURES)
        self.assertIn("value = 'library-page:prev'", FEATURES)
        self.assertIn("value = 'library-refresh'", FEATURES)
        self.assertIn("search_style = path ~= '' and 'palette' or nil", FEATURES)

    def test_library_pagination_does_not_duplicate_all_entries_in_memory(self):
        self.assertIn("local total_entries = directory_count + media_count", FEATURES)
        self.assertIn("materialize only the visible page", FEATURES)
        self.assertNotIn("local candidates = {}", FEATURES)

    def test_library_cache_is_bounded_and_directory_names_are_sanitized(self):
        self.assertIn("local library_cache_limit = 64", FEATURES)
        self.assertIn("if force_refresh then", FEATURES)
        self.assertIn("library_cache[path] = nil", FEATURES)
        self.assertIn("if count >= library_cache_limit and oldest_path then", FEATURES)
        self.assertIn("not name:find('/', 1, true)", FEATURES)
        self.assertIn("not name:find('\\\\', 1, true)", FEATURES)
        self.assertIn("not name:find('%z')", FEATURES)

    def test_feature_menu_action_rejects_malformed_json(self):
        self.assertIn("pcall(utils.parse_json, json)", FEATURES)
        self.assertIn("ignored malformed feature-menu action", FEATURES)

    def test_library_mutations_are_reachable(self):
        for action in ("add-current-root", "favorite-current", "favorite-toggle:",
                       "remove-root:", "remove-favorite:"):
            self.assertIn(action, FEATURES)
        self.assertIn("value:sub(17)", FEATURES)

    def test_library_mutations_roll_back_when_persistence_fails(self):
        self.assertIn("local function mutate_library_list(key, mutate)", FEATURES)
        self.assertIn("if save_json(config.library_path, library) then return true end", FEATURES)
        self.assertIn("library[key] = backup", FEATURES)
        self.assertIn("could not save favorite", FEATURES)

    def test_adwisp_shortcuts_do_not_conflict(self):
        self.assertIn("mp.add_key_binding('CTRL+ALT+F4', 'adwisp-settings'", PANELS)
        self.assertIn("mp.add_key_binding('CTRL+ALT+F5', 'adwisp-preferences-menu'", FEATURES)

    def test_history_has_periodic_and_shutdown_persistence(self):
        self.assertIn("mp.add_periodic_timer(15", FEATURES)
        self.assertIn("mp.register_event('shutdown'", FEATURES)
        self.assertIn("valid_nonnegative_number", FEATURES)

    def test_history_filters_sensitive_fragment_parameters(self):
        self.assertIn("local fragment = path:match(", FEATURES)
        self.assertIn("has_sensitive_parameter(query) or has_sensitive_parameter(fragment)", FEATURES)
    def test_panel_and_feature_menu_callbacks_follow_uosc_dispatch_contract(self):
        self.assertIn("return {mp.get_script_name(), 'adwisp-panel-action'}", PANELS)
        self.assertNotIn("return {'script-message-to', mp.get_script_name(), 'adwisp-panel-action'}", PANELS)
        self.assertIn("{mp.get_script_name(), 'adwisp-feature-action'}", FEATURES)
        self.assertNotIn("{'script-message-to', mp.get_script_name(), 'adwisp-feature-action'}", FEATURES)
        self.assertIn("mp.register_script_message('adwisp-panel-action'", PANELS)
        self.assertIn("mp.register_script_message('adwisp-feature-action'", FEATURES)

    def test_panel_action_rejects_malformed_json(self):
        self.assertIn("pcall(utils.parse_json, json)", PANELS)
        self.assertIn("ignored malformed panel action", PANELS)

    def test_menu_close_icon_is_centered_and_keeps_contrast_on_hover(self):
        self.assertIn("close_rect.ax + close_hit_size / 2, rect.cy, close_size, 'close'", MENU)
        self.assertIn("color = fg,", MENU)
        self.assertNotIn("color = close_hovered and fgt or bgt", MENU)

    def test_settings_menu_does_not_force_select_preferences_on_open(self):
        self.assertIn("{title = 'Adwisp preferences', icon = 'settings', value = 'preferences'}", PANELS)
        self.assertNotIn("{title = 'Adwisp preferences', icon = 'settings', active = true", PANELS)

    def test_toolbar_navigation_uses_adwisp_menus_without_duplicate_settings_entry(self):
        self.assertIn("script-binding adwisp-main-menu", TOP_BAR)
        self.assertNotIn("script-binding uosc/menu-blurred", TOP_BAR)
        self.assertIn("command:settings:script-binding adwisp-settings", CONTROLS)
        self.assertNotIn("script-binding uosc/menu?", CONTROLS)
        self.assertIn("local function show_settings()", PANELS)
        self.assertIn("mp.register_script_message('adwisp-settings', show_settings)", PANELS)
        self.assertNotIn("{title = 'Tools', icon = 'build', value = 'settings'}", PANELS)
        self.assertNotIn("elseif value == 'settings' then", PANELS)

    def test_redundant_quick_actions_menu_is_removed(self):
        self.assertNotIn("show_quick_menu", PANELS)
        self.assertNotIn("adwisp-quick-menu", PANELS)
        self.assertNotIn("quick-menu", PANELS)
        self.assertNotIn("Right mouse button", README)
        self.assertNotIn("Quick actions", PANELS)

    def test_menu_actions_are_not_left_as_placeholders(self):
        for action in ("open-file", "properties", "show-info",
                       "speed", "ab-loop", "repeat", "hwdec"):
            self.assertIn("value = '" + action + "'", PANELS)
        self.assertIn("value == 'open-file'", PANELS)
        self.assertNotIn("value = 'add-playlist'", PANELS)
        self.assertNotIn("value = 'wallpaper'", PANELS)
        self.assertNotIn("value = 'view-menu'", PANELS)
        self.assertNotIn("value = 'help-menu'", PANELS)

    def test_every_menu_action_has_a_handler_or_is_nonselectable(self):
        handled = {
            "open-file", "recent", "library", "properties", "show-info",
            "pause", "stop", "next", "prev", "seek-fwd", "seek-back",
            "seek-preview", "audio-menu", "audio-device-menu", "mute",
            "subtitle-menu", "video-settings", "settings", "preferences",
            "playback-settings", "speed", "ab-loop", "repeat", "hwdec",
            "deinterlace", "custom-aspect-ratio", "custom-scaler", "file-location", "ignore", "noop",
        }
        for value in re.findall(r"value = '([^']+)'", PANELS):
            if value.startswith(("video:", "video-adjust:")):
                continue
            self.assertIn(value, handled, f"Menu action has no handler: {value}")

    def test_updater_only_targets_adwisp_releases(self):
        self.assertIn("api.github.com/repos/SakibShahariar/adwisp-uosc/releases/latest", UPDATER)
        self.assertIn("adwisp-install-unix.sh", UPDATER)
        self.assertIn("adwisp-install-windows.ps1", UPDATER)
        self.assertNotIn("api.github.com/repos/tomasklaen/uosc/releases/latest", UPDATER)
        self.assertNotIn("raw.githubusercontent.com/tomasklaen/uosc", UPDATER)

    def test_unix_updater_does_not_interpolate_release_url_into_shell_source(self):
        self.assertIn('"$ADWISP_INSTALLER_URL"', UPDATER)
        self.assertIn("'ADWISP_INSTALLER_URL=' .. asset_url", UPDATER)
        self.assertNotIn("string.format('%q', asset_url)", UPDATER)

    def test_updater_parses_untrusted_release_json_without_throwing(self):
        self.assertIn("pcall(utils.parse_json, body)", UPDATER)

    def test_windows_updater_does_not_interpolate_release_url_into_powershell(self):
        self.assertIn("-Uri $env:ADWISP_INSTALLER_URL", UPDATER)
        self.assertNotIn('.. powershell_url ..', UPDATER)


    def test_adwisp_semantic_theme_roles_are_configurable(self):
        for role in ("surface", "surface_variant", "hover", "selected", "accent",
                     "accent_text", "destructive", "destructive_text", "muted", "separator"):
            self.assertIn("config.color." + role, MAIN)
        for role in ("hover", "selected", "active", "separator"):
            self.assertIn(role + " =", MAIN)
        self.assertIn("config.color.surface = config.color.surface or serialize_rgba('242424').color", MAIN)
        self.assertIn("config.color.accent = config.color.accent or serialize_rgba('3584e4').color", MAIN)
        self.assertIn("semantic roles", README)

    def test_primary_transport_button_shares_control_row_center_and_keeps_square_bounds(self):
        self.assertIn("local vertical_offset = (size + height) / 2", CONTROLS)
        self.assertIn("round(self.by - vertical_offset)", CONTROLS)
        self.assertIn("round(self.by + (height - size) / 2)", CONTROLS)

    def test_primary_playback_glyph_is_optically_centered(self):
        self.assertIn("if self.primary then y = y + round(self.font_size * 0.02) end", BUTTON)

    def test_buttons_have_persistent_pressed_feedback_until_release(self):
        self.assertIn("self.pressed = false", BUTTON)
        self.assertIn("cursor:on('primary_up', self._release_pressed)", BUTTON)
        self.assertIn("self.pressed = true", BUTTON)
        self.assertIn("config.opacity.pressed", BUTTON)
        self.assertIn("pressed = 0.30", MAIN)

    def test_accent_text_fallback_pairs_with_accent_fill(self):
        # Adwaita-dark baseline: accent_text falls back to white on the blue
        # accent (not background_text, which would match a light accent).
        self.assertIn("config.color.accent_text = config.color.accent_text or serialize_rgba('ffffff').color", MAIN)
        # The volume knob straddles fill and track, so it needs a border.
        self.assertIn("border_color = bg", ADWISP_VOLUME)

    def test_inline_volume_supports_pointer_drag_until_release(self):
        self.assertIn("cursor:on('move', self._drag_volume)", ADWISP_VOLUME)
        self.assertIn("cursor:on('primary_up', self._stop_dragging)", ADWISP_VOLUME)
        self.assertIn("self.dragging = true", ADWISP_VOLUME)
        self.assertIn("if self.dragging then self:set_volume_from_cursor() end", ADWISP_VOLUME)
        self.assertIn("self:set_volume_from_cursor()", ADWISP_VOLUME)
        self.assertIn("self:register_disposer(self._move_disposer)", ADWISP_VOLUME)

    def test_toolbar_hover_feedback_is_visibly_stronger_than_idle(self):
        self.assertIn("hover = 0.20", MAIN)
        self.assertIn("pressed = 0.30", MAIN)
        self.assertNotIn("hover = 0.08", MAIN)

    def test_all_secondary_buttons_share_circular_interaction_surfaces(self):
        self.assertIn("local button_size = math.min(self.bx - self.ax, self.by - self.ay)", BUTTON)
        self.assertIn("local button_radius = button_size / 2", BUTTON)
        self.assertIn("radius = button_radius", BUTTON)
        self.assertIn("interaction_opacity = interactive_pressed", BUTTON)
        self.assertIn("interactive_hover and config.opacity.hover or 0", BUTTON)
        self.assertIn("self.active and config.color.selected", BUTTON)
        self.assertIn("self.active and config.opacity.active", BUTTON)
        self.assertIn("color = interaction_color", BUTTON)
        self.assertNotIn("if self.active and interactive_hover then", BUTTON)

    def test_inline_volume_has_hover_feedback(self):
        self.assertIn("get_point_to_rectangle_proximity(cursor, icon_rect)", ADWISP_VOLUME)
        self.assertIn("ass:tooltip(icon_rect", ADWISP_VOLUME)
        self.assertIn("config.opacity.hover", ADWISP_VOLUME)

    def test_menu_hover_is_distinct_from_keyboard_selection_and_active_state(self):
        self.assertIn("local is_hovered = is_current and self.mouse_nav", MENU)
        self.assertIn("highlight_color, highlight_opacity = config.color.hover, config.opacity.hover", MENU)
        self.assertIn("highlight_color, highlight_opacity = config.color.selected, config.opacity.selected", MENU)
        self.assertIn("highlight_color, highlight_opacity = config.color.accent, config.opacity.active", MENU)
        self.assertIn("Pointer hover is distinct from keyboard selection", MENU)

    def test_noncurrent_menu_surface_stays_readable(self):
        self.assertIn("submenu = 0.6", MAIN)
        self.assertIn("math.max(menu_opacity, 0.85)", MENU)

    def test_button_registers_pressed_release_after_element_init(self):
        # Element.init initializes _disposers; registering earlier crashes on nil.
        self.assertLess(
            BUTTON.index("Element.init(self, id, props)"),
            BUTTON.index("self:register_disposer(self._release_disposer)"))

    def test_primary_button_icon_border_survives_hover(self):
        self.assertIn("border_color = self.primary and self.background or background", BUTTON)

    def test_primary_button_keeps_accent_and_shows_hover_pressed_feedback(self):
        self.assertIn("color = config.color.accent", BUTTON)
        self.assertIn("local primary_feedback = interactive_pressed and config.opacity.pressed", BUTTON)
        self.assertIn("interactive_hover and config.opacity.hover", BUTTON)
        self.assertIn("color = config.color.accent_text", BUTTON)

    def test_topbar_buttons_share_pressed_feedback_and_release_lifecycle(self):
        self.assertIn("self.pressed_button = nil", TOP_BAR)
        self.assertIn("cursor:on('primary_up', self._release_pressed)", TOP_BAR)
        self.assertIn("self.pressed_button = self.menu_button", TOP_BAR)
        self.assertIn("self.pressed_button = button", TOP_BAR)
        self.assertIn("config.opacity.pressed", TOP_BAR)
        self.assertIn("config.color.pressed or config.color.selected", TOP_BAR)

    def test_adwisp_components_use_shared_interaction_roles(self):
        self.assertIn("config.color.accent", BUTTON)
        self.assertIn("config.opacity.hover", BUTTON)
        self.assertIn("config.color.surface", MENU)
        self.assertIn("config.color.selected", MENU)
        self.assertIn("config.color.muted", MENU)
        self.assertIn("config.color.destructive", TOP_BAR)
        self.assertIn("config.color.surface", TOP_BAR)
        self.assertNotIn("2311e8", TOP_BAR)
        self.assertIn("config.color.accent", TIMELINE)
        self.assertIn("config.color.surface_variant", TIMELINE)
        self.assertIn("config.color.accent", VOLUME)
        self.assertIn("config.color.surface_variant", VOLUME)
        self.assertIn("config.color.accent", ADWISP_VOLUME)
        self.assertIn("config.color.surface_variant", ADWISP_VOLUME)


    def test_secondary_overlays_use_adwisp_semantic_roles(self):
        self.assertIn("config.color.surface", SPEED)
        self.assertIn("config.color.accent", SPEED)
        self.assertIn("config.color.accent", PAUSE_INDICATOR)
        self.assertIn("config.color.accent", BUFFERING_INDICATOR)
        self.assertIn("self.dragging", SPEED)
        self.assertIn("self.fadeout", PAUSE_INDICATOR)

    def test_menu_header_close_action_has_a_hover_surface(self):
        self.assertIn("local close_hovered = get_point_to_rectangle_proximity(cursor, close_rect) == 0", MENU)
        self.assertIn("color = config.color.hover", MENU)
        self.assertIn("opacity = config.opacity.hover * menu_opacity", MENU)
        self.assertIn("color = fg,", MENU)
        self.assertNotIn("color = close_hovered and fgt or bgt", MENU)

    def test_documentation_explains_osd_focus_limitations(self):
        self.assertIn("native GTK focus rings", README)
        self.assertIn("keyboard navigation and selection", README)

    def test_documentation_covers_manual_install_and_checks(self):
        self.assertIn("Installation", README)
        self.assertIn("script-opts/uosc.conf", README)
        self.assertIn("python3 -m unittest discover", README)

    def test_videos_default_to_full_frame_fit_without_cropping(self):
        self.assertIn("video_unscaled = false", MAIN)
        self.assertIn("mp.set_property('keepaspect', 'yes')", MAIN)
        self.assertIn("mp.set_property_number('panscan', 0)", MAIN)
        self.assertIn("mp.set_property('video-unscaled', options.video_unscaled and 'yes' or 'no')", MAIN)
        self.assertIn("setting('Video size', 'video-unscaled'", PANELS)
        self.assertIn("setting('Scaler filter', 'scale'", PANELS)
        self.assertIn("Original size", PANELS)
        self.assertIn("Fit (no crop)", PANELS)
        self.assertIn("Downscale large only", PANELS)
        self.assertIn("local choices = {'no', 'yes', 'downscale-big'}", PANELS)

    def test_playback_layout_uses_compact_dimensions_and_safe_title_truncation(self):
        self.assertIn("timeline_size = 28", MAIN)
        self.assertIn("controls_size = 28", MAIN)
        self.assertIn("controls_margin = 6", MAIN)
        self.assertIn("top_bar_size = 36", MAIN)
        self.assertIn("scale_fullscreen = 1.15", MAIN)
        self.assertIn("text_width(truncated .. '…', opts)", TOP_BAR)
        self.assertIn("local byte = truncated:byte(index)", TOP_BAR)
        self.assertNotIn("max_chars = math.max(6", TOP_BAR)

    def test_autohide_is_blocked_by_real_pointer_press_not_hovered_zones(self):
        self.assertIn("primary_pressed = false", CURSOR)
        self.assertIn("if event == 'primary_down' then", CURSOR)
        self.assertIn("self.primary_pressed = false", CURSOR)
        self.assertIn("and not self.primary_pressed", CURSOR)
        self.assertNotIn("and not self.is_dragging_prevented", CURSOR)

    def test_playback_overlay_auto_hides_during_playback(self):
        self.assertIn("timeline_persistency = 'paused'", MAIN)
        self.assertIn("controls_persistency = 'paused'", MAIN)
        self.assertIn("volume_persistency = 'paused'", MAIN)
        self.assertIn("top_bar_persistency = 'paused'", MAIN)
        self.assertIn("autohide = true", MAIN)
        self.assertIn("cursor-autohide", README)
        self.assertIn("autohide=no", README)

    def test_fullscreen_toggle_is_hidden_while_fullscreen(self):
        self.assertIn("<!fullscreen>fullscreen", MAIN)
        self.assertIn("mp.observe_property('fullscreen'", MAIN)

    def test_primary_transport_is_centered_and_secondary_controls_are_right_aligned(self):
        self.assertIn("volume,gap:0.55,loop-file,loop-playlist,center,prev,play-primary,next,space,gap:0.55", MAIN)
        self.assertIn("gap:0.55,<video>subtitles,<has_many_audio>audio,gap:0.55,playlist", MAIN)
        self.assertIn("playlist,<!fullscreen>fullscreen,settings", MAIN)
        self.assertIn("control.sizing = 'center'", CONTROLS)
        self.assertIn("current_x = round((self.ax + self.bx - center_group_width) / 2)", CONTROLS)
        self.assertIn("(self.bx - right_group_width) - current_x", CONTROLS)
        self.assertIn("local function measure_layout()", CONTROLS)
        self.assertIn("local visible_elements = 0", CONTROLS)
        self.assertIn("Hide secondary actions from the far right inward", CONTROLS)
        self.assertIn("Dynamic controls (currently the volume slider) shrink before being hidden.", CONTROLS)
        self.assertIn("preserve the primary play button", CONTROLS)
        self.assertIn("right group has already yielded its secondary actions", CONTROLS)
        self.assertIn("for i = center_index - 1, 1, -1 do", CONTROLS)

    def test_playback_layout_integrates_title_and_volume(self):
        self.assertIn("top_bar_title = '${media-title}'", MAIN)
        self.assertNotIn("media_info = require('elements/MediaInfo')", MAIN)
        self.assertIn("local AdwispVolume = require('elements/AdwispVolume')", (ROOT / "elements" / "Controls.lua").read_text(encoding="utf-8"))
        self.assertIn("elseif kind == 'volume' then", (ROOT / "elements" / "Controls.lua").read_text(encoding="utf-8"))
        self.assertIn("volume,gap:0.55,loop-file,loop-playlist,center,prev,play-primary,next,space", MAIN)
        self.assertIn("loop-file,loop-playlist", MAIN)
        self.assertIn("playlist,<!fullscreen>fullscreen,settings", MAIN)
        self.assertNotIn("space,prev,play-pause,next,space,volume", MAIN)
        self.assertIn("cursor:zone('wheel_up', rect", ADWISP_VOLUME)

    def test_uosc_can_reload_options_without_restart(self):
        self.assertIn("mp.register_script_message('reload-options'", MAIN)
        self.assertIn("opt.read_options(options, 'uosc', handle_options)", MAIN)

    def test_documentation_uses_directory_install_layout(self):
        # A flat uosc.lua breaks relative requires such as lib/std in mpv.
        self.assertIn('"$MPV_SCRIPTS/uosc/main.lua"', README)
        self.assertIn('"$MPV_SCRIPTS/uosc/"', README)
        self.assertNotIn('"$MPV_SCRIPTS/uosc.lua"', README)
        self.assertNotIn('"uosc.lua")', README)
        self.assertIn("scripts/uosc/main.lua", README)
        self.assertIn("inside that same `uosc/` directory", README)
        self.assertNotIn("installed as `uosc.lua`", README)
        self.assertIn("scripts/uosc/main.lua", LEGACY_README)
        self.assertIn("libadwaita", LEGACY_README)
        self.assertIn("Do not install `main.lua` as a flat `uosc.lua`", LEGACY_README)


    def test_json_persistence_uses_staged_writes_and_backup_recovery(self):
        self.assertIn("local temp_path = path .. '.tmp-'", FEATURES)
        self.assertIn("file:flush()", FEATURES)
        self.assertIn("os.rename(temp_path, path)", FEATURES)
        self.assertIn("path .. '.bak'", FEATURES)
        self.assertIn("recovering ' .. path .. ' from its backup", FEATURES)

    def test_custom_persistence_path_collisions_choose_distinct_fallbacks(self):
        self.assertIn("local function path_key(path)", FEATURES)
        self.assertIn("while conflicts(fallback) do", FEATURES)
        self.assertIn("seen[path_key(config[item.key] .. '.bak')]", FEATURES)
        self.assertIn("package.config:sub(1, 1)", FEATURES)
        self.assertNotIn("state.platform", FEATURES)
        self.assertIn("config[item.key] = fallback", FEATURES)

    def test_history_rejects_credential_bearing_remote_urls(self):
        self.assertIn("contains_sensitive_url_data", FEATURES)
        self.assertIn("or key:match('signature')", FEATURES)
        self.assertIn("or key == 'key'", FEATURES)
        self.assertIn("key:match('session')", FEATURES)
        self.assertIn("authority:find('@', 1, true)", FEATURES)

    def test_history_limit_cycles_from_arbitrary_saved_values(self):
        self.assertIn("if limit > config.history_limit then next_limit = limit break end", FEATURES)

    def test_image_fit_and_zoom_reset_have_distinct_sizing_semantics(self):
        self.assertIn("mp.set_property('video-unscaled', 'no')", FEATURES)
        self.assertIn("local function reset_image_zoom()", FEATURES)
        self.assertIn("elseif value == 'image-reset' then\n\t\treset_image_zoom()", FEATURES)

    def test_media_library_and_playback_position_labels_are_accurate(self):
        self.assertIn("title = path ~= '' and path or 'Media library'", FEATURES)
        self.assertIn("title = 'Media library'", PANELS)
        self.assertIn("title = 'Playback position'", PANELS)
        self.assertNotIn("title = 'Seek preview'", PANELS)

    def test_video_settings_accept_custom_aspect_and_scaler_values(self):
        self.assertIn("Set custom aspect ratio…", PANELS)
        self.assertIn("Set custom scaler…", PANELS)
        self.assertIn("event.menu_id == 'adwisp-custom-aspect'", PANELS)
        self.assertIn("event.menu_id == 'adwisp-custom-scaler'", PANELS)
        self.assertIn("width > 0 and height > 0", PANELS)
        self.assertIn("#query <= 120", PANELS)

    def test_video_adjustments_are_direct_actions_not_nested_submenus(self):
        self.assertIn("title = title .. ' +'", PANELS)
        self.assertIn("title = title .. ' −'", PANELS)
        self.assertIn("title = 'Reset ' .. title:lower()", PANELS)
        self.assertIn("Use + / − for direct adjustments", PANELS)

    def test_deinterlace_has_one_video_settings_owner_and_friendly_state(self):
        self.assertIn("setting('Deinterlace', 'deinterlace'", PANELS)
        self.assertIn("hint = current == true and 'On' or 'Off'", PANELS)
        self.assertNotIn("{title = 'Deinterlace', hint =", PANELS)

    def test_playback_settings_use_friendly_states(self):
        self.assertIn("'A–B loop'", PANELS)
        self.assertIn("'A set · click to set B'", PANELS)
        self.assertIn("'Repeat current file'", PANELS)
        self.assertIn("['auto-copy'] = 'Automatic (copy-back)'", PANELS)

    def test_ab_loop_handles_b_only_and_rejects_invalid_point_order(self):
        self.assertIn("'B set · click to set A'", PANELS)
        self.assertIn("if position <= a then", PANELS)
        self.assertIn("if position >= b then", PANELS)
        self.assertIn("move playback past point A", PANELS)
        self.assertIn("move playback before point B", PANELS)

    def test_custom_speed_above_presets_does_not_wrap_to_minimum(self):
        self.assertIn("next_index = next_index or #presets", PANELS)

    def test_settings_landing_page_keeps_track_selection_media_specific(self):
        self.assertNotIn("{title = 'Audio', icon = 'graphic_eq', value = 'audio-menu'},", PANELS)
        self.assertNotIn("{title = 'Subtitles', icon = 'subtitles', value = 'subtitle-menu'},", PANELS)

    def test_empty_player_explains_how_to_start_and_disables_media_actions(self):
        self.assertIn("No media loaded · Open a file or Media Library to begin", PANELS)
        self.assertIn("selectable = media_selectable", PANELS)

    def test_video_unscaled_preference_survives_file_changes(self):
        self.assertIn("adwisp-video-unscaled-preference", FEATURES)
        self.assertIn("config.video_unscaled", FEATURES)
        self.assertIn("script-message-to', 'adwisp_features', 'adwisp-video-unscaled-preference'", PANELS)

    def test_timeline_drag_cancellation_restores_pause_state(self):
        self.assertIn("function Timeline:cancel_drag(restore_pause)", TIMELINE)
        self.assertIn("if restore_pause ~= false then mp.set_property_native('pause', was_paused) end", TIMELINE)
        self.assertIn("self:cancel_drag()", TIMELINE)

    def test_element_destruction_cancels_owned_async_resources(self):
        self.assertIn("self._flash_out_timer:kill()", (ROOT / "elements" / "Element.lua").read_text(encoding="utf-8"))
        self.assertIn("self:tween_stop()", (ROOT / "elements" / "Element.lua").read_text(encoding="utf-8"))
        self.assertIn("if self.destroyed then return end", (ROOT / "elements" / "Element.lua").read_text(encoding="utf-8"))

    def test_updater_output_is_bounded_for_compact_windows(self):
        self.assertIn("while #lines > 4 do table.remove(lines, 1) end", UPDATER)
        self.assertIn("self.output = table.concat(lines, '\\\\N')", UPDATER)

    def test_updater_uses_semver_and_requires_verified_installer_digest(self):
        self.assertIn("local function is_newer_version", UPDATER)
        self.assertIn("expected_digest", UPDATER)
        self.assertIn("sha256sum -c -", UPDATER)
        self.assertIn("Get-FileHash -Algorithm SHA256", UPDATER)
        self.assertNotIn("curl -fsSL --proto =https --tlsv1.2 ' .. string.format('%q', asset_url) .. ' | /bin/bash", UPDATER)

    def test_accessibility_documentation_does_not_claim_native_widget_support(self):
        self.assertIn("Screen readers", README)
        self.assertIn("native GTK accessibility roles", README)
        self.assertIn("Dedicated touch gestures", README)
        self.assertIn("ASS-rendered overlay", README)

    def test_matugen_waits_for_uosc_reload_handler_completion(self):
        helper = (ROOT / "contrib" / "matugen" / "reload-uosc.sh").read_text(encoding="utf-8")
        self.assertIn("user-data/uosc/reload-generation", MAIN)
        self.assertIn("local reload_generation = mp.get_property_number('user-data/uosc/reload-generation', 0)", MAIN)
        self.assertIn("current > before", helper)
        self.assertIn("did not confirm applying the new options", helper)

    def test_matugen_validates_palette_and_serializes_reload(self):
        helper = (ROOT / "contrib" / "matugen" / "reload-uosc.sh").read_text(encoding="utf-8")
        self.assertIn("flock -x 9", helper)
        self.assertIn("length(pair[2]) != 6", helper)
        self.assertIn("active uosc.conf was not changed", helper)
        self.assertIn('mv "$tmp_file" "$target_file"', helper)


if __name__ == "__main__":
    unittest.main()
)", FEATURES)
        self.assertIn("has_sensitive_parameter(query) or has_sensitive_parameter(fragment)", FEATURES)

    def test_panel_and_feature_menu_callbacks_follow_uosc_dispatch_contract(self):
        self.assertIn("return {mp.get_script_name(), 'adwisp-panel-action'}", PANELS)
        self.assertNotIn("return {'script-message-to', mp.get_script_name(), 'adwisp-panel-action'}", PANELS)
        self.assertIn("{mp.get_script_name(), 'adwisp-feature-action'}", FEATURES)
        self.assertNotIn("{'script-message-to', mp.get_script_name(), 'adwisp-feature-action'}", FEATURES)
        self.assertIn("mp.register_script_message('adwisp-panel-action'", PANELS)
        self.assertIn("mp.register_script_message('adwisp-feature-action'", FEATURES)

    def test_panel_action_rejects_malformed_json(self):
        self.assertIn("pcall(utils.parse_json, json)", PANELS)
        self.assertIn("ignored malformed panel action", PANELS)

    def test_menu_close_icon_is_centered_and_keeps_contrast_on_hover(self):
        self.assertIn("close_rect.ax + close_hit_size / 2, rect.cy, close_size, 'close'", MENU)
        self.assertIn("color = fg,", MENU)
        self.assertNotIn("color = close_hovered and fgt or bgt", MENU)

    def test_settings_menu_does_not_force_select_preferences_on_open(self):
        self.assertIn("{title = 'Adwisp preferences', icon = 'settings', value = 'preferences'}", PANELS)
        self.assertNotIn("{title = 'Adwisp preferences', icon = 'settings', active = true", PANELS)

    def test_toolbar_navigation_uses_adwisp_menus_without_duplicate_settings_entry(self):
        self.assertIn("script-binding adwisp-main-menu", TOP_BAR)
        self.assertNotIn("script-binding uosc/menu-blurred", TOP_BAR)
        self.assertIn("command:settings:script-binding adwisp-settings", CONTROLS)
        self.assertNotIn("script-binding uosc/menu?", CONTROLS)
        self.assertIn("local function show_settings()", PANELS)
        self.assertIn("mp.register_script_message('adwisp-settings', show_settings)", PANELS)
        self.assertNotIn("{title = 'Tools', icon = 'build', value = 'settings'}", PANELS)
        self.assertNotIn("elseif value == 'settings' then", PANELS)

    def test_redundant_quick_actions_menu_is_removed(self):
        self.assertNotIn("show_quick_menu", PANELS)
        self.assertNotIn("adwisp-quick-menu", PANELS)
        self.assertNotIn("quick-menu", PANELS)
        self.assertNotIn("Right mouse button", README)
        self.assertNotIn("Quick actions", PANELS)

    def test_menu_actions_are_not_left_as_placeholders(self):
        for action in ("open-file", "properties", "show-info",
                       "speed", "ab-loop", "repeat", "hwdec"):
            self.assertIn("value = '" + action + "'", PANELS)
        self.assertIn("value == 'open-file'", PANELS)
        self.assertNotIn("value = 'add-playlist'", PANELS)
        self.assertNotIn("value = 'wallpaper'", PANELS)
        self.assertNotIn("value = 'view-menu'", PANELS)
        self.assertNotIn("value = 'help-menu'", PANELS)

    def test_every_menu_action_has_a_handler_or_is_nonselectable(self):
        handled = {
            "open-file", "recent", "library", "properties", "show-info",
            "pause", "stop", "next", "prev", "seek-fwd", "seek-back",
            "seek-preview", "audio-menu", "audio-device-menu", "mute",
            "subtitle-menu", "video-settings", "settings", "preferences",
            "playback-settings", "speed", "ab-loop", "repeat", "hwdec",
            "deinterlace", "custom-aspect-ratio", "custom-scaler", "file-location", "ignore", "noop",
        }
        for value in re.findall(r"value = '([^']+)'", PANELS):
            if value.startswith(("video:", "video-adjust:")):
                continue
            self.assertIn(value, handled, f"Menu action has no handler: {value}")

    def test_updater_only_targets_adwisp_releases(self):
        self.assertIn("api.github.com/repos/SakibShahariar/adwisp-uosc/releases/latest", UPDATER)
        self.assertIn("adwisp-install-unix.sh", UPDATER)
        self.assertIn("adwisp-install-windows.ps1", UPDATER)
        self.assertNotIn("api.github.com/repos/tomasklaen/uosc/releases/latest", UPDATER)
        self.assertNotIn("raw.githubusercontent.com/tomasklaen/uosc", UPDATER)

    def test_unix_updater_does_not_interpolate_release_url_into_shell_source(self):
        self.assertIn('"$ADWISP_INSTALLER_URL"', UPDATER)
        self.assertIn("'ADWISP_INSTALLER_URL=' .. asset_url", UPDATER)
        self.assertNotIn("string.format('%q', asset_url)", UPDATER)

    def test_updater_parses_untrusted_release_json_without_throwing(self):
        self.assertIn("pcall(utils.parse_json, body)", UPDATER)

    def test_windows_updater_does_not_interpolate_release_url_into_powershell(self):
        self.assertIn("-Uri $env:ADWISP_INSTALLER_URL", UPDATER)
        self.assertNotIn('.. powershell_url ..', UPDATER)


    def test_adwisp_semantic_theme_roles_are_configurable(self):
        for role in ("surface", "surface_variant", "hover", "selected", "accent",
                     "accent_text", "destructive", "destructive_text", "muted", "separator"):
            self.assertIn("config.color." + role, MAIN)
        for role in ("hover", "selected", "active", "separator"):
            self.assertIn(role + " =", MAIN)
        self.assertIn("config.color.surface = config.color.surface or serialize_rgba('242424').color", MAIN)
        self.assertIn("config.color.accent = config.color.accent or serialize_rgba('3584e4').color", MAIN)
        self.assertIn("semantic roles", README)

    def test_primary_transport_button_shares_control_row_center_and_keeps_square_bounds(self):
        self.assertIn("local vertical_offset = (size + height) / 2", CONTROLS)
        self.assertIn("round(self.by - vertical_offset)", CONTROLS)
        self.assertIn("round(self.by + (height - size) / 2)", CONTROLS)

    def test_primary_playback_glyph_is_optically_centered(self):
        self.assertIn("if self.primary then y = y + round(self.font_size * 0.02) end", BUTTON)

    def test_buttons_have_persistent_pressed_feedback_until_release(self):
        self.assertIn("self.pressed = false", BUTTON)
        self.assertIn("cursor:on('primary_up', self._release_pressed)", BUTTON)
        self.assertIn("self.pressed = true", BUTTON)
        self.assertIn("config.opacity.pressed", BUTTON)
        self.assertIn("pressed = 0.30", MAIN)

    def test_accent_text_fallback_pairs_with_accent_fill(self):
        # Adwaita-dark baseline: accent_text falls back to white on the blue
        # accent (not background_text, which would match a light accent).
        self.assertIn("config.color.accent_text = config.color.accent_text or serialize_rgba('ffffff').color", MAIN)
        # The volume knob straddles fill and track, so it needs a border.
        self.assertIn("border_color = bg", ADWISP_VOLUME)

    def test_inline_volume_supports_pointer_drag_until_release(self):
        self.assertIn("cursor:on('move', self._drag_volume)", ADWISP_VOLUME)
        self.assertIn("cursor:on('primary_up', self._stop_dragging)", ADWISP_VOLUME)
        self.assertIn("self.dragging = true", ADWISP_VOLUME)
        self.assertIn("if self.dragging then self:set_volume_from_cursor() end", ADWISP_VOLUME)
        self.assertIn("self:set_volume_from_cursor()", ADWISP_VOLUME)
        self.assertIn("self:register_disposer(self._move_disposer)", ADWISP_VOLUME)

    def test_toolbar_hover_feedback_is_visibly_stronger_than_idle(self):
        self.assertIn("hover = 0.20", MAIN)
        self.assertIn("pressed = 0.30", MAIN)
        self.assertNotIn("hover = 0.08", MAIN)

    def test_all_secondary_buttons_share_circular_interaction_surfaces(self):
        self.assertIn("local button_size = math.min(self.bx - self.ax, self.by - self.ay)", BUTTON)
        self.assertIn("local button_radius = button_size / 2", BUTTON)
        self.assertIn("radius = button_radius", BUTTON)
        self.assertIn("interaction_opacity = interactive_pressed", BUTTON)
        self.assertIn("interactive_hover and config.opacity.hover or 0", BUTTON)
        self.assertIn("self.active and config.color.selected", BUTTON)
        self.assertIn("self.active and config.opacity.active", BUTTON)
        self.assertIn("color = interaction_color", BUTTON)
        self.assertNotIn("if self.active and interactive_hover then", BUTTON)

    def test_inline_volume_has_hover_feedback(self):
        self.assertIn("get_point_to_rectangle_proximity(cursor, icon_rect)", ADWISP_VOLUME)
        self.assertIn("ass:tooltip(icon_rect", ADWISP_VOLUME)
        self.assertIn("config.opacity.hover", ADWISP_VOLUME)

    def test_menu_hover_is_distinct_from_keyboard_selection_and_active_state(self):
        self.assertIn("local is_hovered = is_current and self.mouse_nav", MENU)
        self.assertIn("highlight_color, highlight_opacity = config.color.hover, config.opacity.hover", MENU)
        self.assertIn("highlight_color, highlight_opacity = config.color.selected, config.opacity.selected", MENU)
        self.assertIn("highlight_color, highlight_opacity = config.color.accent, config.opacity.active", MENU)
        self.assertIn("Pointer hover is distinct from keyboard selection", MENU)

    def test_noncurrent_menu_surface_stays_readable(self):
        self.assertIn("submenu = 0.6", MAIN)
        self.assertIn("math.max(menu_opacity, 0.85)", MENU)

    def test_button_registers_pressed_release_after_element_init(self):
        # Element.init initializes _disposers; registering earlier crashes on nil.
        self.assertLess(
            BUTTON.index("Element.init(self, id, props)"),
            BUTTON.index("self:register_disposer(self._release_disposer)"))

    def test_primary_button_icon_border_survives_hover(self):
        self.assertIn("border_color = self.primary and self.background or background", BUTTON)

    def test_primary_button_keeps_accent_and_shows_hover_pressed_feedback(self):
        self.assertIn("color = config.color.accent", BUTTON)
        self.assertIn("local primary_feedback = interactive_pressed and config.opacity.pressed", BUTTON)
        self.assertIn("interactive_hover and config.opacity.hover", BUTTON)
        self.assertIn("color = config.color.accent_text", BUTTON)

    def test_topbar_buttons_share_pressed_feedback_and_release_lifecycle(self):
        self.assertIn("self.pressed_button = nil", TOP_BAR)
        self.assertIn("cursor:on('primary_up', self._release_pressed)", TOP_BAR)
        self.assertIn("self.pressed_button = self.menu_button", TOP_BAR)
        self.assertIn("self.pressed_button = button", TOP_BAR)
        self.assertIn("config.opacity.pressed", TOP_BAR)
        self.assertIn("config.color.pressed or config.color.selected", TOP_BAR)

    def test_adwisp_components_use_shared_interaction_roles(self):
        self.assertIn("config.color.accent", BUTTON)
        self.assertIn("config.opacity.hover", BUTTON)
        self.assertIn("config.color.surface", MENU)
        self.assertIn("config.color.selected", MENU)
        self.assertIn("config.color.muted", MENU)
        self.assertIn("config.color.destructive", TOP_BAR)
        self.assertIn("config.color.surface", TOP_BAR)
        self.assertNotIn("2311e8", TOP_BAR)
        self.assertIn("config.color.accent", TIMELINE)
        self.assertIn("config.color.surface_variant", TIMELINE)
        self.assertIn("config.color.accent", VOLUME)
        self.assertIn("config.color.surface_variant", VOLUME)
        self.assertIn("config.color.accent", ADWISP_VOLUME)
        self.assertIn("config.color.surface_variant", ADWISP_VOLUME)


    def test_secondary_overlays_use_adwisp_semantic_roles(self):
        self.assertIn("config.color.surface", SPEED)
        self.assertIn("config.color.accent", SPEED)
        self.assertIn("config.color.accent", PAUSE_INDICATOR)
        self.assertIn("config.color.accent", BUFFERING_INDICATOR)
        self.assertIn("self.dragging", SPEED)
        self.assertIn("self.fadeout", PAUSE_INDICATOR)

    def test_menu_header_close_action_has_a_hover_surface(self):
        self.assertIn("local close_hovered = get_point_to_rectangle_proximity(cursor, close_rect) == 0", MENU)
        self.assertIn("color = config.color.hover", MENU)
        self.assertIn("opacity = config.opacity.hover * menu_opacity", MENU)
        self.assertIn("color = fg,", MENU)
        self.assertNotIn("color = close_hovered and fgt or bgt", MENU)

    def test_documentation_explains_osd_focus_limitations(self):
        self.assertIn("native GTK focus rings", README)
        self.assertIn("keyboard navigation and selection", README)

    def test_documentation_covers_manual_install_and_checks(self):
        self.assertIn("Installation", README)
        self.assertIn("script-opts/uosc.conf", README)
        self.assertIn("python3 -m unittest discover", README)

    def test_videos_default_to_full_frame_fit_without_cropping(self):
        self.assertIn("video_unscaled = false", MAIN)
        self.assertIn("mp.set_property('keepaspect', 'yes')", MAIN)
        self.assertIn("mp.set_property_number('panscan', 0)", MAIN)
        self.assertIn("mp.set_property('video-unscaled', options.video_unscaled and 'yes' or 'no')", MAIN)
        self.assertIn("setting('Video size', 'video-unscaled'", PANELS)
        self.assertIn("setting('Scaler filter', 'scale'", PANELS)
        self.assertIn("Original size", PANELS)
        self.assertIn("Fit (no crop)", PANELS)
        self.assertIn("Downscale large only", PANELS)
        self.assertIn("local choices = {'no', 'yes', 'downscale-big'}", PANELS)

    def test_playback_layout_uses_compact_dimensions_and_safe_title_truncation(self):
        self.assertIn("timeline_size = 28", MAIN)
        self.assertIn("controls_size = 28", MAIN)
        self.assertIn("controls_margin = 6", MAIN)
        self.assertIn("top_bar_size = 36", MAIN)
        self.assertIn("scale_fullscreen = 1.15", MAIN)
        self.assertIn("text_width(truncated .. '…', opts)", TOP_BAR)
        self.assertIn("local byte = truncated:byte(index)", TOP_BAR)
        self.assertNotIn("max_chars = math.max(6", TOP_BAR)

    def test_autohide_is_blocked_by_real_pointer_press_not_hovered_zones(self):
        self.assertIn("primary_pressed = false", CURSOR)
        self.assertIn("if event == 'primary_down' then", CURSOR)
        self.assertIn("self.primary_pressed = false", CURSOR)
        self.assertIn("and not self.primary_pressed", CURSOR)
        self.assertNotIn("and not self.is_dragging_prevented", CURSOR)

    def test_playback_overlay_auto_hides_during_playback(self):
        self.assertIn("timeline_persistency = 'paused'", MAIN)
        self.assertIn("controls_persistency = 'paused'", MAIN)
        self.assertIn("volume_persistency = 'paused'", MAIN)
        self.assertIn("top_bar_persistency = 'paused'", MAIN)
        self.assertIn("autohide = true", MAIN)
        self.assertIn("cursor-autohide", README)
        self.assertIn("autohide=no", README)

    def test_fullscreen_toggle_is_hidden_while_fullscreen(self):
        self.assertIn("<!fullscreen>fullscreen", MAIN)
        self.assertIn("mp.observe_property('fullscreen'", MAIN)

    def test_primary_transport_is_centered_and_secondary_controls_are_right_aligned(self):
        self.assertIn("volume,gap:0.55,loop-file,loop-playlist,center,prev,play-primary,next,space,gap:0.55", MAIN)
        self.assertIn("gap:0.55,<video>subtitles,<has_many_audio>audio,gap:0.55,playlist", MAIN)
        self.assertIn("playlist,<!fullscreen>fullscreen,settings", MAIN)
        self.assertIn("control.sizing = 'center'", CONTROLS)
        self.assertIn("current_x = round((self.ax + self.bx - center_group_width) / 2)", CONTROLS)
        self.assertIn("(self.bx - right_group_width) - current_x", CONTROLS)
        self.assertIn("local function measure_layout()", CONTROLS)
        self.assertIn("local visible_elements = 0", CONTROLS)
        self.assertIn("Hide secondary actions from the far right inward", CONTROLS)
        self.assertIn("Dynamic controls (currently the volume slider) shrink before being hidden.", CONTROLS)
        self.assertIn("preserve the primary play button", CONTROLS)
        self.assertIn("right group has already yielded its secondary actions", CONTROLS)
        self.assertIn("for i = center_index - 1, 1, -1 do", CONTROLS)

    def test_playback_layout_integrates_title_and_volume(self):
        self.assertIn("top_bar_title = '${media-title}'", MAIN)
        self.assertNotIn("media_info = require('elements/MediaInfo')", MAIN)
        self.assertIn("local AdwispVolume = require('elements/AdwispVolume')", (ROOT / "elements" / "Controls.lua").read_text(encoding="utf-8"))
        self.assertIn("elseif kind == 'volume' then", (ROOT / "elements" / "Controls.lua").read_text(encoding="utf-8"))
        self.assertIn("volume,gap:0.55,loop-file,loop-playlist,center,prev,play-primary,next,space", MAIN)
        self.assertIn("loop-file,loop-playlist", MAIN)
        self.assertIn("playlist,<!fullscreen>fullscreen,settings", MAIN)
        self.assertNotIn("space,prev,play-pause,next,space,volume", MAIN)
        self.assertIn("cursor:zone('wheel_up', rect", ADWISP_VOLUME)

    def test_uosc_can_reload_options_without_restart(self):
        self.assertIn("mp.register_script_message('reload-options'", MAIN)
        self.assertIn("opt.read_options(options, 'uosc', handle_options)", MAIN)

    def test_documentation_uses_directory_install_layout(self):
        # A flat uosc.lua breaks relative requires such as lib/std in mpv.
        self.assertIn('"$MPV_SCRIPTS/uosc/main.lua"', README)
        self.assertIn('"$MPV_SCRIPTS/uosc/"', README)
        self.assertNotIn('"$MPV_SCRIPTS/uosc.lua"', README)
        self.assertNotIn('"uosc.lua")', README)
        self.assertIn("scripts/uosc/main.lua", README)
        self.assertIn("inside that same `uosc/` directory", README)
        self.assertNotIn("installed as `uosc.lua`", README)
        self.assertIn("scripts/uosc/main.lua", LEGACY_README)
        self.assertIn("libadwaita", LEGACY_README)
        self.assertIn("Do not install `main.lua` as a flat `uosc.lua`", LEGACY_README)


    def test_json_persistence_uses_staged_writes_and_backup_recovery(self):
        self.assertIn("local temp_path = path .. '.tmp-'", FEATURES)
        self.assertIn("file:flush()", FEATURES)
        self.assertIn("os.rename(temp_path, path)", FEATURES)
        self.assertIn("path .. '.bak'", FEATURES)
        self.assertIn("recovering ' .. path .. ' from its backup", FEATURES)

    def test_custom_persistence_path_collisions_choose_distinct_fallbacks(self):
        self.assertIn("local function path_key(path)", FEATURES)
        self.assertIn("while conflicts(fallback) do", FEATURES)
        self.assertIn("seen[path_key(config[item.key] .. '.bak')]", FEATURES)
        self.assertIn("package.config:sub(1, 1)", FEATURES)
        self.assertNotIn("state.platform", FEATURES)
        self.assertIn("config[item.key] = fallback", FEATURES)

    def test_history_rejects_credential_bearing_remote_urls(self):
        self.assertIn("contains_sensitive_url_data", FEATURES)
        self.assertIn("or key:match('signature')", FEATURES)
        self.assertIn("or key == 'key'", FEATURES)
        self.assertIn("key:match('session')", FEATURES)
        self.assertIn("authority:find('@', 1, true)", FEATURES)

    def test_history_limit_cycles_from_arbitrary_saved_values(self):
        self.assertIn("if limit > config.history_limit then next_limit = limit break end", FEATURES)

    def test_image_fit_and_zoom_reset_have_distinct_sizing_semantics(self):
        self.assertIn("mp.set_property('video-unscaled', 'no')", FEATURES)
        self.assertIn("local function reset_image_zoom()", FEATURES)
        self.assertIn("elseif value == 'image-reset' then\n\t\treset_image_zoom()", FEATURES)

    def test_media_library_and_playback_position_labels_are_accurate(self):
        self.assertIn("title = path ~= '' and path or 'Media library'", FEATURES)
        self.assertIn("title = 'Media library'", PANELS)
        self.assertIn("title = 'Playback position'", PANELS)
        self.assertNotIn("title = 'Seek preview'", PANELS)

    def test_video_settings_accept_custom_aspect_and_scaler_values(self):
        self.assertIn("Set custom aspect ratio…", PANELS)
        self.assertIn("Set custom scaler…", PANELS)
        self.assertIn("event.menu_id == 'adwisp-custom-aspect'", PANELS)
        self.assertIn("event.menu_id == 'adwisp-custom-scaler'", PANELS)
        self.assertIn("width > 0 and height > 0", PANELS)
        self.assertIn("#query <= 120", PANELS)

    def test_video_adjustments_are_direct_actions_not_nested_submenus(self):
        self.assertIn("title = title .. ' +'", PANELS)
        self.assertIn("title = title .. ' −'", PANELS)
        self.assertIn("title = 'Reset ' .. title:lower()", PANELS)
        self.assertIn("Use + / − for direct adjustments", PANELS)

    def test_deinterlace_has_one_video_settings_owner_and_friendly_state(self):
        self.assertIn("setting('Deinterlace', 'deinterlace'", PANELS)
        self.assertIn("hint = current == true and 'On' or 'Off'", PANELS)
        self.assertNotIn("{title = 'Deinterlace', hint =", PANELS)

    def test_playback_settings_use_friendly_states(self):
        self.assertIn("'A–B loop'", PANELS)
        self.assertIn("'A set · click to set B'", PANELS)
        self.assertIn("'Repeat current file'", PANELS)
        self.assertIn("['auto-copy'] = 'Automatic (copy-back)'", PANELS)

    def test_ab_loop_handles_b_only_and_rejects_invalid_point_order(self):
        self.assertIn("'B set · click to set A'", PANELS)
        self.assertIn("if position <= a then", PANELS)
        self.assertIn("if position >= b then", PANELS)
        self.assertIn("move playback past point A", PANELS)
        self.assertIn("move playback before point B", PANELS)

    def test_custom_speed_above_presets_does_not_wrap_to_minimum(self):
        self.assertIn("next_index = next_index or #presets", PANELS)

    def test_settings_landing_page_keeps_track_selection_media_specific(self):
        self.assertNotIn("{title = 'Audio', icon = 'graphic_eq', value = 'audio-menu'},", PANELS)
        self.assertNotIn("{title = 'Subtitles', icon = 'subtitles', value = 'subtitle-menu'},", PANELS)

    def test_empty_player_explains_how_to_start_and_disables_media_actions(self):
        self.assertIn("No media loaded · Open a file or Media Library to begin", PANELS)
        self.assertIn("selectable = media_selectable", PANELS)

    def test_video_unscaled_preference_survives_file_changes(self):
        self.assertIn("adwisp-video-unscaled-preference", FEATURES)
        self.assertIn("config.video_unscaled", FEATURES)
        self.assertIn("script-message-to', 'adwisp_features', 'adwisp-video-unscaled-preference'", PANELS)

    def test_timeline_drag_cancellation_restores_pause_state(self):
        self.assertIn("function Timeline:cancel_drag(restore_pause)", TIMELINE)
        self.assertIn("if restore_pause ~= false then mp.set_property_native('pause', was_paused) end", TIMELINE)
        self.assertIn("self:cancel_drag()", TIMELINE)

    def test_element_destruction_cancels_owned_async_resources(self):
        self.assertIn("self._flash_out_timer:kill()", (ROOT / "elements" / "Element.lua").read_text(encoding="utf-8"))
        self.assertIn("self:tween_stop()", (ROOT / "elements" / "Element.lua").read_text(encoding="utf-8"))
        self.assertIn("if self.destroyed then return end", (ROOT / "elements" / "Element.lua").read_text(encoding="utf-8"))

    def test_updater_output_is_bounded_for_compact_windows(self):
        self.assertIn("while #lines > 4 do table.remove(lines, 1) end", UPDATER)
        self.assertIn("self.output = table.concat(lines, '\\\\N')", UPDATER)

    def test_updater_uses_semver_and_requires_verified_installer_digest(self):
        self.assertIn("local function is_newer_version", UPDATER)
        self.assertIn("expected_digest", UPDATER)
        self.assertIn("sha256sum -c -", UPDATER)
        self.assertIn("Get-FileHash -Algorithm SHA256", UPDATER)
        self.assertNotIn("curl -fsSL --proto =https --tlsv1.2 ' .. string.format('%q', asset_url) .. ' | /bin/bash", UPDATER)

    def test_accessibility_documentation_does_not_claim_native_widget_support(self):
        self.assertIn("Screen readers", README)
        self.assertIn("native GTK accessibility roles", README)
        self.assertIn("Dedicated touch gestures", README)
        self.assertIn("ASS-rendered overlay", README)

    def test_matugen_waits_for_uosc_reload_handler_completion(self):
        helper = (ROOT / "contrib" / "matugen" / "reload-uosc.sh").read_text(encoding="utf-8")
        self.assertIn("user-data/uosc/reload-generation", MAIN)
        self.assertIn("local reload_generation = mp.get_property_number('user-data/uosc/reload-generation', 0)", MAIN)
        self.assertIn("current > before", helper)
        self.assertIn("did not confirm applying the new options", helper)

    def test_matugen_validates_palette_and_serializes_reload(self):
        helper = (ROOT / "contrib" / "matugen" / "reload-uosc.sh").read_text(encoding="utf-8")
        self.assertIn("flock -x 9", helper)
        self.assertIn("length(pair[2]) != 6", helper)
        self.assertIn("active uosc.conf was not changed", helper)
        self.assertIn('mv "$tmp_file" "$target_file"', helper)


if __name__ == "__main__":
    unittest.main()
