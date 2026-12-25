import pathlib
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]
MENU = (ROOT / "elements/Menu.lua").read_text(encoding="utf-8")
FEATURES = (ROOT / "adwisp_features.lua").read_text(encoding="utf-8")


class LibraryMenuLayoutContracts(unittest.TestCase):
    def test_menu_width_reserves_the_full_rendered_icon_size(self):
        self.assertIn("local icon_width = item.icon and self.font_size * 1.5 or 0", MENU)
        self.assertIn("local icon_width = icon_size * 1.5", MENU)
        self.assertIn("content_bx = content_bx - icon_width - spacing", MENU)
        self.assertIn("content_bx - (icon_size * 0.75)", MENU)

    def test_library_management_actions_are_grouped_in_a_submenu(self):
        self.assertIn("title = 'Manage library'", FEATURES)
        self.assertIn("items = management_entries", FEATURES)
        self.assertIn("title = 'Add folder by path…'", FEATURES)
        self.assertIn("title = 'Add current folder as library root'", FEATURES)
        self.assertIn("title = 'Add current file to favorites'", FEATURES)

    def test_library_root_and_favorite_navigation_remains_available(self):
        self.assertIn("value = kind == 'dir' and ('browse:' .. favorite)", FEATURES)
        self.assertIn("value = available and ('browse:' .. root) or 'ignore'", FEATURES)
        self.assertIn("value = 'browse:' .. utils.join_path(path, name)", FEATURES)
        self.assertIn("value = 'play:' .. utils.join_path(path, name)", FEATURES)


if __name__ == "__main__":
    unittest.main()
