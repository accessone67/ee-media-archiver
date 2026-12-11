# -*- coding: utf-8 -*-
"""coverage_report.py ühiktestid (käivitamine: python3 -m unittest discover -s tests)."""
import json
import os
import sys
import tempfile
import unittest
from unittest import mock

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)

import coverage_report


def _write(d, name, content):
    p = os.path.join(d, name)
    with open(p, "w", encoding="utf-8") as fh:
        fh.write(content)
    return p


class ParseListsTest(unittest.TestCase):
    def test_master_with_sections(self):
        content = (
            "# ===== Eesti avalik veeb =====\n"
            "\n"
            "# Riik - Ministeeriumid\n"
            "https://www.sm.ee/kontakt # Siseministeerium\n"
            "https://www.fin.ee/kontakt\n"
            "\n"
            "# Riik - Meedia - Üleriigilised uudisteportaalid ja lehed\n"
            "https://www.err.ee/ # ERR\n"
        )
        with tempfile.TemporaryDirectory() as d:
            p = _write(d, "master.txt", content)
            rows = coverage_report.parse_lists([p])

        self.assertEqual(len(rows), 3)
        self.assertEqual(rows[0]["url"], "https://www.sm.ee/kontakt")
        self.assertEqual(rows[0]["top"], "Eesti avalik veeb")
        # Alarühma tee on nüüd osa sub-väärtusest (hierarhiline).
        self.assertEqual(rows[2]["sub"], "Riik - Meedia - Üleriigilised uudisteportaalid ja lehed")

    def test_community_defaults(self):
        content = (
            "# Kogukonna nimekiri\n"
            "https://naide.ee/kontakt # Näidisasutus\n"
        )
        with tempfile.TemporaryDirectory() as d:
            p = _write(d, "community.txt", content)
            rows = coverage_report.parse_lists([p])

        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]["top"], "Kogukonna lingid")

    def test_missing_file_skipped(self):
        self.assertEqual(coverage_report.parse_lists(["/puudub/master.txt"]), [])

    def test_non_url_lines_skipped(self):
        content = (
            "# ===== Eesti avalik veeb =====\n"
            "mingi suvaline rida\n"
            "https://naide.ee/kontakt # Asutus\n"
        )
        with tempfile.TemporaryDirectory() as d:
            p = _write(d, "master.txt", content)
            rows = coverage_report.parse_lists([p])
        self.assertEqual(len(rows), 1)


class AggregateTest(unittest.TestCase):
    def test_counts_and_domains(self):
        rows = [
            {"url": "https://www.naide.ee/a", "top": "A", "cohort": "g1", "sub": ""},
            {"url": "https://www.naide.ee/b", "top": "A", "cohort": "g2", "sub": ""},
            {"url": "https://teine.ee/c", "top": "B", "cohort": "", "sub": ""},
        ]
        by_top, domains = coverage_report.aggregate(rows)
        self.assertEqual(by_top["A"]["urlid"], 2)
        self.assertEqual(by_top["B"]["urlid"], 1)
        self.assertEqual(dict(by_top["A"]["koondgrupid"]), {"g1": 1, "g2": 1})
        # www eesliide eemaldatakse domeeni kokkulugemisel.
        self.assertEqual(domains["naide.ee"], 2)
        self.assertEqual(domains["teine.ee"], 1)

    def test_empty(self):
        by_top, domains = coverage_report.aggregate([])
        self.assertEqual(dict(by_top), {})
        self.assertEqual(list(domains), [])


class MainTest(unittest.TestCase):
    def test_main_writes_report(self):
        with tempfile.TemporaryDirectory() as d:
            master = os.path.join(d, "master.txt")
            with open(master, "w", encoding="utf-8") as fh:
                fh.write(
                    "# ===== Eesti avalik veeb =====\n"
                    "# Riik - Ministeeriumid\n"
                    "https://www.sm.ee/kontakt # Siseministeerium\n"
                    "# Riik - Meedia - Üleriigilised uudisteportaalid ja lehed\n"
                    "https://www.err.ee/ # ERR\n")
            out = os.path.join(d, "coverage.json")
            with mock.patch("sys.argv", ["coverage_report.py", "--files", master, "--out", out]):
                rc = coverage_report.main()
            self.assertEqual(rc, 0)
            self.assertTrue(os.path.exists(out))
            with open(out, encoding="utf-8") as fh:
                payload = json.load(fh)
            self.assertEqual(payload["kokku"], 2)
            self.assertIn("Eesti avalik veeb", payload["pohikategooriad"])


if __name__ == "__main__":
    unittest.main()
