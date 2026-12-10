# -*- coding: utf-8 -*-
"""roster_extract.py ühiktestid (käivitamine: python3 -m unittest discover -s tests)."""
import hashlib
import os
import sys
import unittest
from unittest import mock

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)

import roster_extract


class NormTest(unittest.TestCase):
    def test_nfc_nbsp(self):
        self.assertEqual(roster_extract.nfc("Jüri\u00a0Tamm"), "Jüri Tamm")

    def test_norm_name_lower_and_hyphen(self):
        self.assertEqual(roster_extract.norm_name("  Mari-Liis  Kask "), "mari liis kask")

    def test_norm_name_punktuatsioon(self):
        self.assertEqual(roster_extract.norm_name("Jüri, Tamm"), "jüri tamm")


class CleanNameTest(unittest.TestCase):
    def test_valid(self):
        self.assertEqual(roster_extract.clean_name("Jüri Tamm"), "Jüri Tamm")

    def test_single_token_rejected(self):
        self.assertIsNone(roster_extract.clean_name("Jüri"))

    def test_upper_rejected(self):
        self.assertIsNone(roster_extract.clean_name("TULE KÜLLA"))

    def test_nonname_rejected(self):
        self.assertIsNone(roster_extract.clean_name("Kontakt"))


class ShaTest(unittest.TestCase):
    def test_order_independent(self):
        self.assertEqual(roster_extract.sha(["b", "a"]), roster_extract.sha(["a", "b"]))

    def test_plain_sha256(self):
        with mock.patch.object(roster_extract, "_roster_hmac_key", return_value=None):
            self.assertEqual(roster_extract.sha("x"), hashlib.sha256(b"x").hexdigest())

    def test_hmac_differs_and_stable(self):
        with mock.patch.object(roster_extract, "_roster_hmac_key", return_value=b"salavoti"):
            h1 = roster_extract.sha("x")
            h2 = roster_extract.sha("x")
            self.assertEqual(h1, h2)
            self.assertNotEqual(h1, hashlib.sha256(b"x").hexdigest())


class SlugifyTest(unittest.TestCase):
    def test_slugify(self):
        slug, org, iso = roster_extract.slugify("0001_Riigikohus_20260101120000_abc123.html")
        self.assertEqual(slug, "0001_riigikohus")
        self.assertEqual(org, "Riigikohus")
        self.assertEqual(iso, "2026-01-01T12:00:00Z")


class ExtractTest(unittest.TestCase):
    def test_struct_tier(self):
        raw = ('<div data-employee-name="Jüri Tamm" data-position-name="Spetsialist"></div>'
               '<div data-employee-name="Mari Kask" data-position-name="Analüütik"></div>')
        r = roster_extract.extract_html(raw, "f.html")
        self.assertEqual(r["isikute_arv"], 2)
        self.assertEqual(r["meetod"], "struktuur")
        self.assertTrue(r["koosseisu_sha"])

    def test_table_tier(self):
        raw = ('<table><tr><td>Jüri Tamm</td><td>jüri.tamm@naide.ee</td></tr>'
               '<tr><td>Mari Kask</td><td>+372 5555 5555</td></tr></table>')
        r = roster_extract.extract_html(raw, "f.html")
        self.assertEqual(r["isikute_arv"], 2)
        self.assertEqual(r["meetod"], "tabel")

    def test_empty(self):
        r = roster_extract.extract_html(
            "<html><body><p>Tere tulemast</p></body></html>", "f.html")
        self.assertEqual(r["isikute_arv"], 0)
        self.assertEqual(r["koosseisu_sha"], "")


if __name__ == "__main__":
    unittest.main()
