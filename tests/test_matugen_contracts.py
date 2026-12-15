import pathlib
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]
TEMPLATE = (ROOT / "contrib/matugen/adwisp-uosc.conf").read_text(encoding="utf-8")
HELPER = (ROOT / "contrib/matugen/reload-uosc.sh").read_text(encoding="utf-8")


class MatugenIntegrationContracts(unittest.TestCase):
    def test_template_uses_explicit_matugen_scheme_and_format(self):
        for role in (
            "surface.default.hex_stripped",
            "surface_container_high.default.hex_stripped",
            "on_surface.default.hex_stripped",
            "secondary_container.default.hex_stripped",
            "primary.default.hex_stripped",
            "on_primary.default.hex_stripped",
            "error.default.hex_stripped",
            "on_error.default.hex_stripped",
            "on_surface_variant.default.hex_stripped",
            "outline_variant.default.hex_stripped",
        ):
            self.assertIn("{{colors." + role + "}}", TEMPLATE)

    def test_template_exports_adwisp_semantic_options(self):
        self.assertIn("color=surface=", TEMPLATE)
        self.assertIn("accent_text=", TEMPLATE)
        self.assertIn("destructive_text=", TEMPLATE)
        self.assertIn("opacity=hover=", TEMPLATE)

    def test_reload_helper_preserves_unrelated_uosc_options(self):
        self.assertIn("awk '!/^(color|opacity)=/'", HELPER)
        self.assertIn("cat \"$generated_file\" >> \"$tmp_file\"", HELPER)
        self.assertIn("mv \"$tmp_file\" \"$target_file\"", HELPER)

    def test_reload_helper_uses_the_uosc_reload_message(self):
        self.assertIn('"script-message-to","uosc","reload-options"', HELPER)
        self.assertIn('MPV_IPC_SOCKET', HELPER)
        self.assertIn('socat', HELPER)


if __name__ == "__main__":
    unittest.main()
