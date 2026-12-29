from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from validate import CHANGELOG_SEPARATOR, changelog_errors  # noqa: E402

VALID = "\n".join([
    CHANGELOG_SEPARATOR,
    "Version: 1.2.3",
    "Date: 2026-12-29",
    "  Features:",
    "    - A single-line entry.",
    "    - A multiline entry",
    "      that continues here.",
    "  Bugfixes:",
    "    - A single-line entry.",
    "",
    CHANGELOG_SEPARATOR,
    "Version: 1.2.2",
    "  Info:",
    "    - Older entry.",
])


def broken(old, new):
    assert old in VALID
    return changelog_errors(VALID.replace(old, new, 1))


class ChangelogTests(unittest.TestCase):
    def test_repository_changelog_follows_the_format(self):
        self.assertEqual(changelog_errors((ROOT / "changelog.txt").read_text(encoding="utf-8")), [])

    def test_valid_sample_and_crlf_pass(self):
        self.assertEqual(changelog_errors(VALID), [])
        self.assertEqual(changelog_errors(VALID.replace("\n", "\r\n")), [])

    def test_version_line(self):
        self.assertIn("'Version: x.y.z'", broken("Version: 1.2.3", "Version 1.2.3")[0])
        self.assertIn("'Version: x.y.z'", broken("Version: 1.2.3", "")[0])
        self.assertIn("invalid version", broken("Version: 1.2.3", "Version: 0.0.0")[0])
        self.assertIn("invalid version", broken("Version: 1.2.3", "Version: 1.65536.0")[0])
        self.assertIn("appears twice", broken("Version: 1.2.2", "Version: 1.2.3")[0])

    def test_separator_and_date(self):
        self.assertIn("99 dashes", changelog_errors(VALID.replace(CHANGELOG_SEPARATOR, "-" * 98, 1))[0])
        self.assertIn("one Date line", broken("Date: 2026-12-29", "Date: 2026-12-29\nDate: 2026-12-30")[0])

    def test_categories(self):
        self.assertIn("unknown category 'Bugfix'", broken("  Bugfixes:", "  Bugfix:")[0])
        self.assertIn("expected", broken("  Features:", "  Features")[0])
        self.assertIn("expected", broken("  Features:", "   Features:")[0])

    def test_entries_and_continuations(self):
        self.assertIn("expected", broken("    - A multiline entry", "    -A multiline entry")[0])
        self.assertIn("expected", broken("      that continues", "     that continues")[0])
        self.assertIn("go under a category", broken("  Features:\n", "")[0])
        self.assertIn("follows an entry", broken("    - Older entry.", "      Older entry.")[0])
        self.assertIn("duplicate line in Features", broken("    - A multiline entry", "    - A single-line entry.")[0])

    def test_whitespace(self):
        self.assertIn("trailing spaces", broken("    - Older entry.", "    - Older entry. ")[0])
        self.assertIn("tabs", broken("    - Older entry.", "\t- Older entry.")[0])


if __name__ == "__main__":
    unittest.main()
