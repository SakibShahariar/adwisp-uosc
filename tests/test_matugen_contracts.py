import pathlib
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]
TEMPLATE = (ROOT / "contrib/matugen/adwisp-uosc.conf").read_text(encoding="utf-8")
HELPER = (ROOT / "contrib/matugen/reload-uosc.sh").read_text(encoding="utf-8")


class MatugenIntegrationContracts(unittest.TestCase):
    def test_template_uses_explicit_matugen_scheme_and_format(self):
        for role in (
            "surface.dark.hex_stripped",
            "surface_container_high.dark.hex_stripped",
            "on_surface.dark.hex_stripped",
            "secondary_container.dark.hex_stripped",
            "primary.dark.hex_stripped",
            "on_primary.dark.hex_stripped",
            "error.dark.hex_stripped",
            "on_error.dark.hex_stripped",
            "on_surface_variant.dark.hex_stripped",
            "outline_variant.dark.hex_stripped",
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
