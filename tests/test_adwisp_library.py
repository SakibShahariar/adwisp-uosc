import pathlib
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "adwisp_features.lua").read_text(encoding="utf-8")


class AdwispLibraryContracts(unittest.TestCase):
    def test_folder_favorite_preserves_the_current_directory(self):
        self.assertIn("local library_browse_path = ''", SOURCE)
        self.assertIn("show_library_menu(library_browse_path)", SOURCE)
        self.assertNotIn("\t\tshow_library_menu(path)\n", SOURCE)

    def test_library_can_add_a_root_without_a_current_media_file(self):
        self.assertIn("value = 'add-root-path'", SOURCE)
        self.assertIn("local function show_add_root_menu()", SOURCE)
        self.assertIn("on_search = 'callback'", SOURCE)
        self.assertIn("on_paste = 'callback'", SOURCE)
        self.assertIn("elseif value == 'add-root-path' then", SOURCE)

    def test_custom_root_paths_are_validated_as_local_directories(self):
        self.assertIn("local function is_remote_path(path)", SOURCE)
        self.assertIn("if is_remote_path(path) then", SOURCE)
        self.assertIn("if entry_kind(path) ~= 'dir' then", SOURCE)
        self.assertIn("mp.command_native({'expand-path', path})", SOURCE)

    def test_unavailable_saved_entries_are_not_opened(self):
        self.assertIn("return 'missing'", SOURCE)
        self.assertIn("hint = kind == 'missing' and 'unavailable' or 'favorite'", SOURCE)
        self.assertIn("hint = available and 'root' or 'unavailable'", SOURCE)
        self.assertIn("selectable = available", SOURCE)

    def test_navigation_stays_inside_the_selected_library_root(self):
        self.assertIn("local library_browse_root = ''", SOURCE)
        self.assertIn("if library_browse_path == '' then library_browse_root = target end", SOURCE)
        self.assertIn("if path ~= library_browse_root then", SOURCE)


if __name__ == "__main__":
    unittest.main()
