# -*- coding: utf-8 -*-
"""dedupe.sh testid (käivitamine: python3 -m unittest discover -s tests)."""
import os
import subprocess
import sys
import tempfile
import unittest

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEDUPE = os.path.join(REPO, "dedupe.sh")


def run_dedupe(files_dict, check=False):
    """Loob ajutised failid, jookseb dedupe.sh ja tagastab (kood, sisud, stdout, stderr)."""
    with tempfile.TemporaryDirectory() as d:
        paths = {}
        for name, content in files_dict.items():
            p = os.path.join(d, name)
            with open(p, "w", encoding="utf-8") as fh:
                fh.write(content)
            paths[name] = p
        env = dict(os.environ)
        env["LINKS_FILES"] = " ".join(paths[name] for name in files_dict)
        cmd = ["bash", DEDUPE] + (["--check"] if check else [])
        proc = subprocess.run(cmd, env=env, capture_output=True, text=True)
        results = {}
        for name, p in paths.items():
            with open(p, encoding="utf-8") as fh:
                results[name] = fh.read()
        return proc.returncode, results, proc.stdout, proc.stderr


class DedupeTest(unittest.TestCase):
    def test_same_file_duplicate(self):
        code, files, _, _ = run_dedupe({
            "a.txt": "https://naide.ee/kontakt\nhttps://naide.ee/kontakt\n",
        })
        self.assertEqual(code, 0)
        lines = [l for l in files["a.txt"].splitlines() if l.strip()]
        self.assertEqual(lines[0], "https://naide.ee/kontakt")
        self.assertEqual(lines[1], "# https://naide.ee/kontakt")

    def test_cross_file_priority(self):
        code, files, _, _ = run_dedupe({
            "master.txt": "https://naide.ee/kontakt\n",
            "community.txt": "https://naide.ee/kontakt\n",
        })
        self.assertEqual(code, 0)
        self.assertIn("https://naide.ee/kontakt", files["master.txt"])
        self.assertIn("# https://naide.ee/kontakt", files["community.txt"])

    def test_check_no_duplicates(self):
        code, _, _, _ = run_dedupe({
            "a.txt": "https://naide.ee/kontakt\nhttps://naide.ee/teine\n",
        }, check=True)
        self.assertEqual(code, 0)

    def test_check_with_duplicates(self):
        code, _, _, _ = run_dedupe({
            "a.txt": "https://naide.ee/kontakt\nhttps://naide.ee/kontakt\n",
        }, check=True)
        self.assertEqual(code, 1)

    def test_normalization(self):
        code, files, _, _ = run_dedupe({
            "a.txt": "https://naide.ee/kontakt/\nhttps://NAIDE.ee:443/kontakt#fragment\n",
        })
        self.assertEqual(code, 0)
        lines = [l for l in files["a.txt"].splitlines() if l.strip()]
        self.assertEqual(len(lines), 2)
        self.assertTrue(lines[1].startswith("# "))


if __name__ == "__main__":
    unittest.main()
