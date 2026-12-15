import pathlib
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]
MAIN = (ROOT / "main.lua").read_text(encoding="utf-8")
CURSOR = (ROOT / "lib/cursor.lua").read_text(encoding="utf-8")
BUTTON = (ROOT / "elements/Button.lua").read_text(encoding="utf-8")
TOP_BAR = (ROOT / "elements/TopBar.lua").read_text(encoding="utf-8")
CONTROLS = (ROOT / "elements/Controls.lua").read_text(encoding="utf-8")
MENU = (ROOT / "elements/Menu.lua").read_text(encoding="utf-8")


class InteractionContracts(unittest.TestCase):
    def test_overlay_autohide_defaults_and_pause_persistence(self):
        self.assertIn("autohide = true", MAIN)
        for option in (
            "timeline_persistency = 'paused'",
            "controls_persistency = 'paused'",
            "volume_persistency = 'paused'",
            "top_bar_persistency = 'paused'",
        ):
            self.assertIn(option, MAIN)

    def test_hover_does_not_block_autohide_but_press_and_menu_do(self):
        start = CURSOR.index("function cursor:is_autohide_allowed()")
        end = CURSOR.index("\nend", start)
        allowed = CURSOR[start:end]
        self.assertIn("and not self.primary_pressed", allowed)
        self.assertIn("and not Menu:is_open()", allowed)
        self.assertNotIn("self.zones", allowed)
        self.assertNotIn("self.last_hover", allowed)

    def test_toolbar_buttons_clear_pressed_state_on_global_release(self):
        self.assertIn("cursor:on('primary_up', self._release_pressed)", BUTTON)
        self.assertIn("self.pressed = false", BUTTON)
        self.assertIn("cursor:on('primary_up', self._release_pressed)", TOP_BAR)

    def test_primary_transport_has_distinct_size_and_accent(self):
        self.assertIn("local primary = item.config == 'play-primary'", CONTROLS)
        self.assertIn("primary = primary", CONTROLS)
        self.assertIn("scale = primary and 1.5 or 1", CONTROLS)
        self.assertIn("if self.primary then", BUTTON)
        self.assertIn("config.color.accent", BUTTON)
        self.assertIn("config.color.accent_text", BUTTON)

    def test_menu_hover_active_and_keyboard_selection_are_not_stacked(self):
        self.assertIn("if is_hovered then", MENU)
        self.assertIn("elseif item.active then", MENU)
        self.assertIn("elseif is_selected then", MENU)


if __name__ == "__main__":
    unittest.main()
