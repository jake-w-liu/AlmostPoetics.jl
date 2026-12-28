"""Run with python3 -B data/german/test_build.py. No network access."""
import tempfile
import unittest
from pathlib import Path

from build import build, convert


class Conversion(unittest.TestCase):
    def test_segments(self):
        for source, expected in (
            ("naxt", "naxt1 | axt"),
            ("ˈʁeːɡn̩", "ʁeː1 ɡn̩0 | eːɡn̩"),
            ("ˈmɔʁɡŋ̍", "mɔʁ1 ɡŋ̍0 | ɔʁɡŋ̍"),
            ("paˈpiːɐ̯", "pa0 piːɐ̯1 | iːɐ̯"),
            ("ˈblaʊ̯ə", "blaʊ̯1 ə0 | aʊ̯ə"),
            ("faˈmiːli̯ə", "fa0 miː1 li̯ə0 | iːli̯ə"),
            ("t͡suˈʁʏk", "t͡su0 ʁʏk1 | ʏk"),
            ("ˈʊmˌfaːʁən", "ʊm1 faː2 ʁən0 | ʊmfaːʁən"),
            ("ʊmˈfaːʁən", "ʊm0 faː1 ʁən0 | aːʁən"),
        ):
            with self.subTest(source=source):
                self.assertEqual(convert(source), expected)

    def test_unresolved(self):
        for invalid in ("", "r", "əa", "ˌa", "ˈˈe", "ˈaˈo", "aˈ", "a#", "a̩", "ˈm̯a", "pˈa"):
            with self.subTest(source=invalid):
                self.assertIsNone(convert(invalid))

    def test_checksum_before_write(self):
        with tempfile.TemporaryDirectory() as d:
            target = Path(d, "out.tsv")
            target.write_bytes(b"previous")
            with self.assertRaisesRegex(ValueError, "SHA-256"):
                build(b"untrusted", target)
            self.assertEqual(target.read_bytes(), b"previous")


if __name__ == "__main__":
    unittest.main()
