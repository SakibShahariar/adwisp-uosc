import pathlib
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "main.lua").read_text(encoding="utf-8")


class AdwaitaDarkFallbackContracts(unittest.TestCase):
    def test_core_defaults_use_a_dark_adwaita_baseline(self):
        for color in ("f6f5f4", "242424", "1d1d1d", "57e389", "ff7b63", "78aeed"):
            self.assertIn("serialize_rgba('" + color + "').color", SOURCE)

    def test_semantic_roles_have_coherent_dark_fallbacks(self):
        for color in ("303030", "3584e4", "ffffff", "c01c28", "c0bfbc", "5e5c64"):
            self.assertIn("serialize_rgba('" + color + "').color", SOURCE)
        self.assertIn("config.color.accent_text = config.color.accent_text or", SOURCE)
        self.assertIn("config.color.destructive_text = config.color.destructive_text or", SOURCE)

    def test_user_color_options_are_applied_before_semantic_fallbacks(self):
        self.assertIn("serialize_key_value_list(options.color", SOURCE)
        self.assertIn("config.color = table_assign({}, config_defaults.color", SOURCE)


if __name__ == "__main__":
    unittest.main()
