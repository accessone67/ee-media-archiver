# -*- coding: utf-8 -*-
"""detect_isikkooseis.py ühiktestid (käivitamine: python3 -m unittest discover -s tests)."""
import gzip
import json
import os
import ssl
import sys
import tempfile
import unittest
import zlib
from datetime import datetime, timedelta, timezone
from unittest import mock

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)

import detect_isikkooseis as detect


# ---------------------------------------------------------------------------
# Ajatemplid ja kuupäevad
# ---------------------------------------------------------------------------
class TimeTest(unittest.TestCase):
    def test_parse_utc_z(self):
        self.assertEqual(
            detect.parse_utc("2026-01-01T12:00:00Z"),
            datetime(2026, 1, 1, 12, 0, 0, tzinfo=timezone.utc))

    def test_parse_utc_offset(self):
        self.assertEqual(
            detect.parse_utc("2026-01-01T12:00:00+00:00"),
            datetime(2026, 1, 1, 12, 0, 0, tzinfo=timezone.utc))

    def test_safe_parse_utc_valid(self):
        self.assertEqual(
            detect.safe_parse_utc("2026-01-01T12:00:00Z"),
            datetime(2026, 1, 1, 12, 0, 0, tzinfo=timezone.utc))

    def test_safe_parse_utc_invalid_falls_back(self):
        # Ei tohi kunagi visata – tagastab mõne datetime'i.
        self.assertIsInstance(detect.safe_parse_utc("pole-kuupäev"), datetime)

    def test_ts_to_iso(self):
        self.assertEqual(detect.ts_to_iso("20260101120000"), "2026-01-01T12:00:00Z")

    def test_ts_to_iso_short(self):
        self.assertEqual(detect.ts_to_iso("20260101"), "")

    def test_rfc822(self):
        # 02.01.2026 on reede.
        self.assertEqual(
            detect.rfc822(datetime(2026, 1, 2, 3, 4, 5)),
            "Fri, 02 Jan 2026 03:04:05 GMT")

    def test_estonian_time(self):
        utc = datetime(2026, 1, 1, 12, 0, 0, tzinfo=timezone.utc)
        et = detect.estonian_time(utc)
        if detect.TALLINN_TZ is not None:
            self.assertEqual(et, utc.astimezone(detect.TALLINN_TZ))
        else:
            self.assertEqual(et, utc + timedelta(hours=2))

    def test_eet_date_empty(self):
        self.assertEqual(detect._eet_date(""), "")

    def test_eet_date_known(self):
        # Keskpäeval UTC jääb ka EET/EEST samale kuupäevale.
        self.assertEqual(detect._eet_date("2026-01-01T12:00:00Z"), "01.01.2026")


# ---------------------------------------------------------------------------
# Normaliseerimine
# ---------------------------------------------------------------------------
class NormTest(unittest.TestCase):
    def test_norm_strips_accents(self):
        self.assertEqual(detect.norm("Jüri Õunapuu"), "juri ounapuu")

    def test_norm_lower_whitespace(self):
        self.assertEqual(detect.norm("  MARI-LIIS  Kask "), "mari liis kask")


# ---------------------------------------------------------------------------
# Waybacki URL-id
# ---------------------------------------------------------------------------
class WaybackUrlTest(unittest.TestCase):
    def test_wayback_ts_from_url(self):
        self.assertEqual(
            detect.wayback_ts_from_url(
                "https://web.archive.org/web/20260101120000/https://naide.ee"),
            "20260101120000")

    def test_wayback_ts_from_non_wayback(self):
        self.assertEqual(detect.wayback_ts_from_url("https://naide.ee"), "")

    def test_strip_fragment(self):
        self.assertEqual(
            detect.strip_fragment("https://naide.ee#pealkiri"), "https://naide.ee")

    def test_raw_wayback_url(self):
        self.assertEqual(
            detect.raw_wayback_url(
                "https://web.archive.org/web/20260101120000/https://naide.ee"),
            "https://web.archive.org/web/20260101120000id_/https://naide.ee")

    def test_raw_wayback_url_non_wayback(self):
        self.assertEqual(
            detect.raw_wayback_url("https://naide.ee#x"), "https://naide.ee")

    def test_wayback_snapshot_url(self):
        self.assertEqual(
            detect.wayback_snapshot_url("20260101120000", "https://naide.ee"),
            "https://web.archive.org/web/20260101120000/https://naide.ee")


# ---------------------------------------------------------------------------
# Domeenide ignoreerimine
# ---------------------------------------------------------------------------
class IgnoredDomainTest(unittest.TestCase):
    def test_exact(self):
        self.assertTrue(detect.is_ignored_domain("https://eesti.ee/"))

    def test_subdomain(self):
        self.assertTrue(detect.is_ignored_domain("https://www.eesti.ee/"))

    def test_not_ignored(self):
        self.assertFalse(detect.is_ignored_domain("https://naide.ee/"))

    def test_similar_but_not_suffix(self):
        self.assertFalse(detect.is_ignored_domain("https://eesti-ee.naide.ee/"))


# ---------------------------------------------------------------------------
# Sisu dekodeerimine
# ---------------------------------------------------------------------------
class DecodeTest(unittest.TestCase):
    def test_plain(self):
        self.assertEqual(detect._decode_content(b"abc"), b"abc")

    def test_empty(self):
        self.assertEqual(detect._decode_content(b""), b"")

    def test_gzip(self):
        self.assertEqual(detect._decode_content(gzip.compress(b"abc")), b"abc")

    def test_zlib(self):
        self.assertEqual(detect._decode_content(zlib.compress(b"abc")), b"abc")

    def test_bad_gzip_returns_original(self):
        # Gzipi võlumaagia, aga vigane sisu – ei tohi visata.
        self.assertEqual(detect._decode_content(b"\x1f\x8b" + b"junk"), b"\x1f\x8bjunk")


# ---------------------------------------------------------------------------
# Sõrmejälg
# ---------------------------------------------------------------------------
class FingerprintTest(unittest.TestCase):
    def test_struct(self):
        raw = ('<div data-employee-name="Jüri Tamm" data-position-name="Spetsialist"></div>'
               '<div data-employee-name="Mari Kask" data-position-name="Analüütik"></div>').encode()
        fp = detect.fingerprint(raw, "f.html", "")
        self.assertEqual(fp["meetod"], "struktuur")
        self.assertEqual(fp["isikute_arv"], 2)
        self.assertTrue(fp["koosseisu_sha"])
        self.assertTrue(fp["ametite_sha"])
        self.assertIn("jüri tamm", fp["names"])

    def test_empty(self):
        fp = detect.fingerprint(b"<html><body>Tere</body></html>", "f.html", "")
        self.assertEqual(fp["isikute_arv"], 0)
        self.assertEqual(fp["koosseisu_sha"], "")


# ---------------------------------------------------------------------------
# Muutuste klassifitseerimine
# ---------------------------------------------------------------------------
class DiffTest(unittest.TestCase):
    def test_diff_counts(self):
        prev = {"names": {"a", "b"}, "pairs": {"a": "x", "b": "y"}}
        cur = {"names": {"b", "c"}, "pairs": {"b": "y", "c": "z"}}
        self.assertEqual(detect.diff_counts(prev, cur), (1, 1, 0))

    def test_diff_counts_ametikohad(self):
        prev = {"names": {"a"}, "pairs": {"a": "x"}}
        cur = {"names": {"a"}, "pairs": {"a": "y"}}
        self.assertEqual(detect.diff_counts(prev, cur), (0, 0, 1))

    def test_diff_counts_missing_names(self):
        self.assertEqual(detect.diff_counts({}, {}), (None, None, None))


class ClassifyTest(unittest.TestCase):
    def _prev(self, arv, ksha="a", asha="x"):
        return {"isikute_arv": arv, "koosseisu_sha": ksha, "ametite_sha": asha}

    def test_puudub(self):
        self.assertIsNone(detect.classify({}, {"meetod": "puudub", "isikute_arv": 0}))

    def test_liiga_vaike(self):
        cur = {"meetod": "struktuur", "isikute_arv": 2}
        self.assertIsNone(detect.classify(self._prev(2), cur))

    def test_vanast_tuhjast(self):
        cur = {"meetod": "struktuur", "isikute_arv": 5}
        self.assertEqual(detect.classify({"isikute_arv": 0}, cur), "KAHTLANE")

    def test_suur_hype(self):
        cur = {"meetod": "struktuur", "isikute_arv": 20, "koosseisu_sha": "b", "ametite_sha": "x"}
        self.assertEqual(detect.classify(self._prev(10), cur), "KAHTLANE")

    def test_koosseis(self):
        cur = {"meetod": "struktuur", "isikute_arv": 11, "koosseisu_sha": "b", "ametite_sha": "x"}
        self.assertEqual(detect.classify(self._prev(10), cur), "koosseis")

    def test_ametikohad(self):
        cur = {"meetod": "struktuur", "isikute_arv": 10, "koosseisu_sha": "a", "ametite_sha": "y"}
        self.assertEqual(detect.classify(self._prev(10), cur), "ametikohad")

    def test_muutust_pole(self):
        cur = {"meetod": "struktuur", "isikute_arv": 10, "koosseisu_sha": "a", "ametite_sha": "x"}
        self.assertIsNone(detect.classify(self._prev(10), cur))


# ---------------------------------------------------------------------------
# Baseline ja ajalugu (faili I/O)
# ---------------------------------------------------------------------------
class PersistenceTest(unittest.TestCase):
    def test_baseline_roundtrip(self):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "baseline.tsv")
            data = {
                "https://naide.ee/kontakt": detect.baseline_row(
                    "https://naide.ee/kontakt", "20260101120000",
                    {"koosseisu_sha": "k", "ametite_sha": "a", "isikute_arv": 7, "meetod": "struktuur"}),
            }
            detect.save_baseline(p, data)
            loaded = detect.load_baseline(p)
            self.assertIn("https://naide.ee/kontakt", loaded)
            self.assertEqual(loaded["https://naide.ee/kontakt"]["koosseisu_sha"], "k")
            self.assertEqual(loaded["https://naide.ee/kontakt"]["isikute_arv"], 7)

    def test_baseline_missing_file(self):
        self.assertEqual(detect.load_baseline("/puudub/baseline.tsv"), {})

    def test_cdx_cache_roundtrip(self):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "cdx.tsv")
            detect.save_cdx_cache(p, {"https://naide.ee": ("20260101120000", "https://naide.ee/")})
            loaded = detect.load_cdx_cache(p)
            self.assertEqual(loaded["https://naide.ee"], ("20260101120000", "https://naide.ee/"))

    def test_history_roundtrip(self):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "history.json")
            history = {"items": [{"id": "x"}], "hoiatused": {}}
            detect.save_history(p, history)
            loaded = detect.load_history(p)
            self.assertEqual(loaded["items"], [{"id": "x"}])

    def test_history_corrupt(self):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "history.json")
            with open(p, "w", encoding="utf-8") as fh:
                fh.write("{ see pole json")
            loaded = detect.load_history(p)
            self.assertEqual(loaded["items"], [])
            # Rikutud fail teisaldati varukoopiaks.
            self.assertTrue(os.path.exists(p + ".corrupt"))

    def test_change_id_deterministic(self):
        a = detect.change_id("https://naide.ee", "20260101120000", "koosseis")
        b = detect.change_id("https://naide.ee", "20260101120000", "koosseis")
        self.assertEqual(a, b)
        self.assertEqual(len(a), 16)


# ---------------------------------------------------------------------------
# CSV sisendi lugemine
# ---------------------------------------------------------------------------
class CsvReadTest(unittest.TestCase):
    CSV = (
        "nimekiri,kategooria,nimetus,url,final_url,ava_koopia_url,olek,ajatempel_eesti,"
        "vordle_muudatusi_url,ajalugu_url,onnestumine\n"
        "master.txt,Eesti avalik veeb,Asutus A,https://a.ee/kontakt,https://a.ee/kontakt,"
        "https://web.archive.org/web/20260101120000/https://a.ee/kontakt,"
        "Värskelt salvestatud,01.01.2026 14:00 EET,"
        "https://web.archive.org/web/changes/https://a.ee/kontakt,"
        "https://web.archive.org/web/*/https://a.ee/kontakt,100\n"
        "master.txt,Muu kategooria,Asutus B,https://b.ee,https://b.ee,"
        "https://web.archive.org/web/20260101120000/https://b.ee,"
        "Värskelt salvestatud,01.01.2026 14:00 EET,,,100\n"
        "master.txt,Eesti avalik veeb,Eesti.ee,https://eesti.ee,https://eesti.ee,"
        "https://web.archive.org/web/20260101120000/https://eesti.ee,"
        "Värskelt salvestatud,01.01.2026 14:00 EET,,,100\n"
    )

    def _write_csv(self, d, content):
        p = os.path.join(d, "snapshots.csv")
        with open(p, "w", encoding="utf-8") as fh:
            fh.write(content)
        return p

    def test_read_snapshot_entries(self):
        with tempfile.TemporaryDirectory() as d:
            p = self._write_csv(d, self.CSV)
            entries = detect.read_snapshot_entries(p, "Eesti avalik veeb")
            # Asutus A kaasatakse, eesti.ee ignoreeritakse, "Muu kategooria" jäetakse välja.
            self.assertEqual([e["final_url"] for e in entries], ["https://a.ee/kontakt"])
            self.assertEqual(entries[0]["wayback_ts"], "20260101120000")

    def test_is_media_group(self):
        self.assertTrue(detect.is_media_group("Riik - Meedia - Üleriigilised uudisteportaalid"))
        self.assertTrue(detect.is_media_group("Maakonnad - Harjumaa - Meedia"))
        self.assertFalse(detect.is_media_group("Riik - Ministeeriumid"))
        self.assertFalse(detect.is_media_group(""))

    def test_read_snapshot_entries_skips_media(self):
        csv = (
            "nimekiri,kategooria,alarühm,nimetus,url,final_url,ava_koopia_url,olek,ajatempel_eesti,vordle_muudatusi_url,ajalugu_url,onnestumine\n"
            "master.txt,Eesti avalik veeb,Asutus,Asutus A,https://a.ee,https://a.ee,https://web.archive.org/web/20260101120000/https://a.ee,Värskelt salvestatud,01.01.2026 14:00 EET,,,100\n"
            "master.txt,Eesti avalik veeb,Riik - Meedia - Üleriigilised uudisteportaalid,Delfi,https://www.delfi.ee/,https://www.delfi.ee/,https://web.archive.org/web/20260101120000/https://www.delfi.ee/,Värskelt salvestatud,01.01.2026 14:00 EET,,,100\n"
        )
        with tempfile.TemporaryDirectory() as d:
            p = self._write_csv(d, csv)
            entries = detect.read_snapshot_entries(p, "Eesti avalik veeb")
            self.assertEqual([e["final_url"] for e in entries], ["https://a.ee"])

    def test_read_snapshot_entries_include_media_flag(self):
        csv = (
            "nimekiri,kategooria,alarühm,nimetus,url,final_url,ava_koopia_url,olek,ajatempel_eesti,vordle_muudatusi_url,ajalugu_url,onnestumine\n"
            "master.txt,Eesti avalik veeb,Asutus,Asutus A,https://a.ee,https://a.ee,https://web.archive.org/web/20260101120000/https://a.ee,Värskelt salvestatud,01.01.2026 14:00 EET,,,100\n"
            "master.txt,Eesti avalik veeb,Riik - Meedia - Üleriigilised uudisteportaalid,Delfi,https://www.delfi.ee/,https://www.delfi.ee/,https://web.archive.org/web/20260101120000/https://www.delfi.ee/,Värskelt salvestatud,01.01.2026 14:00 EET,,,100\n"
        )
        with tempfile.TemporaryDirectory() as d:
            p = self._write_csv(d, csv)
            entries = detect.read_snapshot_entries(p, "Eesti avalik veeb", skip_media=False)
            self.assertEqual(len(entries), 2)

    def test_read_all_watched_urls(self):
        with tempfile.TemporaryDirectory() as d:
            p = self._write_csv(d, self.CSV)
            urls = detect.read_all_watched_urls(p)
            self.assertIn("https://a.ee/kontakt", urls)
            self.assertIn("https://eesti.ee", urls)
            self.assertEqual(len(urls), 3)

    def test_read_status_lookup(self):
        with tempfile.TemporaryDirectory() as d:
            p = self._write_csv(d, self.CSV)
            lookup = detect.read_status_lookup(p)
            self.assertEqual(lookup["https://a.ee/kontakt"]["olek"], "Värskelt salvestatud")
            self.assertEqual(lookup["https://a.ee/kontakt"]["onnestumine"], "100")


# ---------------------------------------------------------------------------
# 24 h vahelejätmine (üks edukas jooks lehe kohta päevas)
# ---------------------------------------------------------------------------
class SkipCheckedTest(unittest.TestCase):
    TODAY = "2026-01-02"

    def test_no_previous(self):
        self.assertFalse(detect._skip_if_checked_today(None, "20260102120000", self.TODAY))

    def test_same_snapshot_skipped(self):
        prev = {"wayback_ts": "20260102120000", "viimane_kontroll_iso": "2020-01-01T00:00:00Z"}
        self.assertTrue(detect._skip_if_checked_today(prev, "20260102120000", self.TODAY))

    def test_checked_today_skipped(self):
        prev = {"wayback_ts": "20260101120000", "viimane_kontroll_iso": "2026-01-02T06:00:00Z"}
        self.assertTrue(detect._skip_if_checked_today(prev, "20260102120000", self.TODAY))

    def test_checked_yesterday_not_skipped(self):
        # Kalendripäeva ankur: eile (isegi 23:59) tehtud kontroll EI blokeeri
        # tänast jooksu – iga leht saab uue kontrolli uuel UTC päeval.
        prev = {"wayback_ts": "20260101120000", "viimane_kontroll_iso": "2026-01-01T23:59:00Z"}
        self.assertFalse(detect._skip_if_checked_today(prev, "20260102120000", self.TODAY))

    def test_empty_checked_iso_not_skipped(self):
        prev = {"wayback_ts": "20260101120000", "viimane_kontroll_iso": ""}
        self.assertFalse(detect._skip_if_checked_today(prev, "20260102120000", self.TODAY))

    def test_invalid_checked_iso_not_skipped(self):
        prev = {"wayback_ts": "20260101120000", "viimane_kontroll_iso": "pole-kuupäev"}
        self.assertFalse(detect._skip_if_checked_today(prev, "20260102120000", self.TODAY))


# ---------------------------------------------------------------------------
# Eskapeerimine ja abifunktsioonid
# ---------------------------------------------------------------------------
class EscapeTest(unittest.TestCase):
    def test_md_escape(self):
        self.assertEqual(detect.md_escape("a|b\nc"), "a\\|b c")

    def test_xml_escape(self):
        self.assertEqual(detect.xml_escape("a&b<c>"), "a&amp;b&lt;c&gt;")

    def test_direction_detail_koosseis(self):
        it = {"muutus": "koosseis", "lisandus": 2, "lahkus": 1}
        self.assertEqual(detect._direction_detail(it), "lisandus 2, lahkus 1")

    def test_direction_detail_koosseis_puudub(self):
        it = {"muutus": "koosseis", "lisandus": None, "lahkus": None}
        self.assertEqual(detect._direction_detail(it), "")

    def test_direction_detail_ametikohad(self):
        it = {"muutus": "ametikohad", "ametikoht_muutus": 3}
        self.assertEqual(detect._direction_detail(it), "ametikohamuutus 3")

    def test_status_icon(self):
        self.assertEqual(detect._status_icon("Värskelt salvestatud"), "🟢")
        self.assertEqual(detect._status_icon("Ajutine tõrge"), "🟠")
        self.assertEqual(detect._status_icon("Järjekorras"), "⏳")
        self.assertEqual(detect._status_icon(""), "")


# ---------------------------------------------------------------------------
# RateLimiter
# ---------------------------------------------------------------------------
class RateLimiterTest(unittest.TestCase):
    def test_penalize_extends(self):
        rl = detect.RateLimiter(0.1)
        rl.penalize(60)
        self.assertGreater(rl._next, 60)

    def test_acquire_sets_next(self):
        rl = detect.RateLimiter(0.1)
        rl.acquire()
        self.assertGreater(rl._next, 0.0)

    def test_negative_min_interval(self):
        rl = detect.RateLimiter(-5)
        self.assertEqual(rl.min_interval, 0.0)


# ---------------------------------------------------------------------------
# Markdown ja RSS väljund
# ---------------------------------------------------------------------------
def _item(**overrides):
    it = {
        "id": "abc123",
        "staatus": "muutus",
        "muutus": "koosseis",
        "asutus": "Riigikohus",
        "nimetus": "Riigikohus",
        "isikuid_enne": 10,
        "isikuid_parast": 11,
        "lisandus": 1,
        "lahkus": 0,
        "snapshot_enne_url": "https://web.archive.org/web/20260101000000/https://naide.ee",
        "snapshot_parast_url": "https://web.archive.org/web/20260102000000/https://naide.ee",
        "snapshot_enne_iso": "2026-01-01T00:00:00Z",
        "snapshot_parast_iso": "2026-01-02T00:00:00Z",
        "avastatud_utc": "2026-01-02T12:00:00Z",
        "final_url": "https://naide.ee",
    }
    it.update(overrides)
    return it


class RenderTest(unittest.TestCase):
    def test_render_md_contains_items(self):
        history = {"generated_at_utc": "2026-01-02T12:00:00Z", "items": [_item()], "hoiatused": {}}
        md = detect.render_md(history, "https://naide.ee/feed", tracked=1)
        self.assertIn("Riigikohus", md)
        self.assertIn("10 → 11", md)

    def test_render_md_skips_non_muutus(self):
        history = {"items": [{"staatus": "hoiatus"}], "hoiatused": {}}
        md = detect.render_md(history, "https://naide.ee/feed")
        self.assertNotIn("Riigikohus", md)

    def test_render_rss_well_formed(self):
        history = {"items": [_item()], "hoiatused": {}}
        rss = detect.render_rss(history, "https://naide.ee/feed", "https://github.com/x/y")
        self.assertIn("<rss version=\"2.0\"", rss)
        self.assertIn("<channel>", rss)
        self.assertIn("<item>", rss)
        self.assertIn("Riigikohus", rss)

    def test_render_rss_no_items(self):
        rss = detect.render_rss({"items": [], "hoiatused": {}}, "https://naide.ee/feed", "https://github.com/x/y")
        self.assertNotIn("<item>", rss)

    def test_render_md_includes_kahtlased(self):
        hoiatus = {
            "staatus": "kahtlane",
            "muutus": "KAHTLANE",
            "asutus": "Riigikohus",
            "nimetus": "Riigikohus",
            "isikuid_enne": 10,
            "isikuid_parast": 20,
            "snapshot_enne_url": "https://web.archive.org/web/20260101000000/https://naide.ee",
            "snapshot_parast_url": "https://web.archive.org/web/20260102000000/https://naide.ee",
            "snapshot_parast_iso": "2026-01-02T00:00:00Z",
            "avastatud_utc": "2026-01-02T12:00:00Z",
            "final_url": "https://naide.ee",
        }
        history = {"items": [], "hoiatused": {"https://naide.ee": hoiatus}}
        md = detect.render_md(history, "https://naide.ee/feed")
        self.assertIn("Kahtlased tuvastused", md)
        self.assertIn("⚠️ kahtlane", md)


# ---------------------------------------------------------------------------
# Võrguabi (mockitud)
# ---------------------------------------------------------------------------
class NetworkTest(unittest.TestCase):
    def setUp(self):
        # Testide isoleerimiseks: CDX vahemälu ja vealoendurid ei tohi
        # ühest testist teise lekkida.
        detect._CDX_CACHE.clear()
        detect._FAILURE_COUNTS.clear()

    def _ok(self, data: bytes):
        resp = mock.MagicMock()
        resp.__enter__.return_value.read.return_value = data
        return resp

    def _http_err(self, code: int):
        return detect.urllib.error.HTTPError("https://naide.ee", code, "err", {}, None)

    @mock.patch("detect_isikkooseis.urllib.request.urlopen")
    def test_http_get_success(self, urlopen):
        urlopen.return_value = self._ok(b"abc")
        self.assertEqual(detect.http_get("https://naide.ee", timeout=10, retries=1), b"abc")

    @mock.patch("detect_isikkooseis.urllib.request.urlopen")
    def test_http_get_404_none(self, urlopen):
        urlopen.side_effect = self._http_err(404)
        self.assertIsNone(detect.http_get("https://naide.ee", timeout=10, retries=1))

    @mock.patch("detect_isikkooseis.time.sleep")
    @mock.patch("detect_isikkooseis.urllib.request.urlopen")
    def test_http_get_429_retries(self, urlopen, sleep):
        urlopen.side_effect = [self._http_err(429), self._ok(b"abc")]
        self.assertEqual(detect.http_get("https://naide.ee", timeout=10, retries=2, delay=0.01), b"abc")

    @mock.patch.dict(os.environ, {}, clear=True)
    def test_auth_header_empty_without_env(self):
        self.assertEqual(detect._auth_header(), {})

    @mock.patch.dict(os.environ, {"IA_ACCESS_KEY": "ak", "IA_SECRET_KEY": "sk"}, clear=True)
    def test_auth_header_present_with_env(self):
        self.assertEqual(detect._auth_header(), {"Authorization": "LOW ak:sk"})

    @mock.patch("detect_isikkooseis.urllib.request.urlopen")
    @mock.patch.dict(os.environ, {"IA_ACCESS_KEY": "ak", "IA_SECRET_KEY": "sk"}, clear=True)
    def test_http_get_sends_auth_header(self, urlopen):
        urlopen.return_value = self._ok(b"abc")
        self.assertEqual(detect.http_get("https://naide.ee", timeout=10, retries=1), b"abc")
        req = urlopen.call_args[0][0]
        self.assertEqual(req.get_header("Authorization"), "LOW ak:sk")

    @mock.patch("detect_isikkooseis.urllib.request.urlopen")
    @mock.patch.dict(os.environ, {"IA_ACCESS_KEY": "ak", "IA_SECRET_KEY": "sk"}, clear=True)
    def test_http_get_401_falls_back_to_anonymous(self, urlopen):
        urlopen.side_effect = [self._http_err(401), self._ok(b"abc")]
        self.assertEqual(detect.http_get("https://naide.ee", timeout=10, retries=2), b"abc")
        second_req = urlopen.call_args_list[1][0][0]
        self.assertIsNone(second_req.get_header("Authorization"))

    @mock.patch("detect_isikkooseis._curl_get")
    @mock.patch("detect_isikkooseis.urllib.request.urlopen")
    def test_http_get_curl_fallback_on_connection_refused(self, urlopen, curl_get):
        urlopen.side_effect = detect.urllib.error.URLError(ConnectionRefusedError(111, "Connection refused"))
        curl_get.return_value = b"abc"
        self.assertEqual(detect.http_get("https://naide.ee", timeout=10, retries=2), b"abc")
        curl_get.assert_called_once()

    @mock.patch("detect_isikkooseis.time.sleep")
    @mock.patch("detect_isikkooseis._curl_get")
    @mock.patch("detect_isikkooseis.urllib.request.urlopen")
    def test_http_get_fails_fast_when_curl_also_fails(self, urlopen, curl_get, sleep):
        urlopen.side_effect = detect.urllib.error.URLError(ConnectionRefusedError(111, "Connection refused"))
        curl_get.return_value = None
        self.assertIsNone(detect.http_get("https://naide.ee", timeout=10, retries=2, delay=0.01))
        # Connection refused = IP-blokk: ära korda katset samas jooksus.
        self.assertEqual(urlopen.call_count, 1)
        curl_get.assert_called_once()
        sleep.assert_not_called()

    @mock.patch("detect_isikkooseis.time.sleep")
    @mock.patch("detect_isikkooseis.urllib.request.urlopen")
    def test_http_get_403_retries(self, urlopen, sleep):
        urlopen.side_effect = [self._http_err(403), self._ok(b"abc")]
        self.assertEqual(detect.http_get("https://naide.ee", timeout=10, retries=2, delay=0.01), b"abc")

    @mock.patch("detect_isikkooseis.time.sleep")
    @mock.patch("detect_isikkooseis._curl_get")
    @mock.patch("detect_isikkooseis.urllib.request.urlopen")
    def test_http_get_ssl_handshake_fails_fast(self, urlopen, curl_get, sleep):
        urlopen.side_effect = detect.urllib.error.URLError(ssl.SSLError("handshake operation timed out"))
        curl_get.return_value = None
        self.assertIsNone(detect.http_get("https://naide.ee", timeout=10, retries=2, delay=0.01))
        self.assertEqual(urlopen.call_count, 1)
        sleep.assert_not_called()

    def test_failure_kind_connection_refused(self):
        err = detect.urllib.error.URLError(ConnectionRefusedError(111, "Connection refused"))
        self.assertEqual(detect._failure_kind(err), "connection_refused")

    def test_failure_kind_ssl_handshake(self):
        err = detect.urllib.error.URLError(ssl.SSLError("handshake operation timed out"))
        self.assertEqual(detect._failure_kind(err), "ssl_handshake")

    def test_failure_kind_http(self):
        self.assertEqual(detect._failure_kind(self._http_err(404)), "http_404")

    @mock.patch("detect_isikkooseis.http_get")
    def test_download_snapshot_rejects_missing_marker(self, http_get):
        http_get.return_value = b"Wayback Machine has not archived that URL"
        self.assertIsNone(detect.download_snapshot(
            "https://web.archive.org/web/20260101120000/https://naide.ee", timeout=10, delay=0.01))

    @mock.patch("detect_isikkooseis.http_get")
    def test_cdx_previous_latest_before(self, http_get):
        http_get.return_value = json.dumps([
            ["timestamp", "original"],
            ["20260101000000", "https://naide.ee"],
            ["20260102000000", "https://naide.ee"],
        ]).encode()
        self.assertEqual(
            detect.cdx_previous("https://naide.ee", "20260103000000", timeout=10, delay=0.01),
            ("20260102000000", "https://naide.ee"))

    @mock.patch("detect_isikkooseis.http_get")
    def test_cdx_previous_none(self, http_get):
        http_get.return_value = json.dumps([["timestamp", "original"]]).encode()
        self.assertIsNone(detect.cdx_previous("https://naide.ee", "20260103000000", timeout=10, delay=0.01))


# ---------------------------------------------------------------------------
# Kohalik lugemisrežiim
# ---------------------------------------------------------------------------
class LocalEntriesTest(unittest.TestCase):
    def test_build_from_html_folder(self):
        with tempfile.TemporaryDirectory() as d:
            cur = os.path.join(d, "cur")
            os.makedirs(cur)
            with open(os.path.join(cur, "0001_Riigikohus_20260101120000_abc123.html"),
                      "w", encoding="utf-8") as fh:
                fh.write("<html></html>")
            entries, prev = detect.read_local_entries(cur, None, None)
            self.assertEqual(len(entries), 1)
            self.assertEqual(entries[0]["nimetus"], "Riigikohus")
            self.assertEqual(entries[0]["wayback_ts"], "20260101120000")
            self.assertEqual(prev, {})


# ---------------------------------------------------------------------------
# Ühe lehe analüüs (mockitud võrk)
# ---------------------------------------------------------------------------
class AnalyzeEntryTest(unittest.TestCase):
    def _entry(self):
        return {
            "nimetus": "Riigikohus",
            "url": "https://naide.ee/kontakt",
            "final_url": "https://naide.ee/kontakt",
            "ava_url": "https://web.archive.org/web/20260102120000/https://naide.ee/kontakt",
            "wayback_ts": "20260102120000",
        }

    @staticmethod
    def _html(n: int) -> bytes:
        rows = "".join(
            '<div data-employee-name="Isik %d" data-position-name="Spetsialist"></div>' % i
            for i in range(n))
        return rows.encode()

    @mock.patch("detect_isikkooseis.cdx_previous")
    @mock.patch("detect_isikkooseis.download_snapshot")
    def test_first_run_finds_previous_from_cdx(self, download, cdx):
        download.return_value = self._html(5)
        cdx.return_value = ("20260101120000", "https://naide.ee/kontakt")
        args = mock.MagicMock(timeout=10, delay=0.1)
        cur, prev, prev_ts = detect.analyze_entry(self._entry(), {}, {}, args, None)
        self.assertIsNotNone(cur)
        self.assertEqual(cur["isikute_arv"], 5)
        self.assertIsNotNone(prev)
        self.assertEqual(prev_ts, "20260101120000")

    @mock.patch("detect_isikkooseis.download_snapshot")
    def test_uses_baseline_as_previous(self, download):
        download.return_value = self._html(5)
        baseline = {
            "https://naide.ee/kontakt": {
                "wayback_ts": "20260101120000",
                "iso": "2026-01-01T12:00:00Z",
                "koosseisu_sha": "x",
                "ametite_sha": "y",
                "isikute_arv": 4,
                "meetod": "struktuur",
                "viimane_kontroll_iso": "2026-01-01T12:00:00Z",
            }
        }
        args = mock.MagicMock(timeout=10, delay=0.1)
        cur, prev, prev_ts = detect.analyze_entry(self._entry(), baseline, {}, args, None)
        self.assertIsNotNone(cur)
        self.assertIsNotNone(prev)
        self.assertEqual(prev["isikute_arv"], 4)
        self.assertEqual(prev_ts, "20260101120000")

    @mock.patch("detect_isikkooseis.download_snapshot")
    def test_download_failure(self, download):
        download.return_value = None
        args = mock.MagicMock(timeout=10, delay=0.1)
        cur, prev, prev_ts = detect.analyze_entry(self._entry(), {}, {}, args, None)
        self.assertIsNone(cur)


# ---------------------------------------------------------------------------
# Peaprotsess (kohalik režiim, võrguvaba end-to-end)
# ---------------------------------------------------------------------------
class MainLocalTest(unittest.TestCase):
    def _write(self, d, name, people):
        rows = "".join(
            '<div data-employee-name="%s" data-position-name="Spetsialist"></div>' % p
            for p in people)
        path = os.path.join(d, name)
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(rows)
        return path

    @mock.patch("sys.argv", ["detect_isikkooseis.py"])
    def test_main_local_detects_change(self):
        with tempfile.TemporaryDirectory() as d:
            cur = os.path.join(d, "cur")
            prev = os.path.join(d, "prev")
            os.makedirs(cur)
            os.makedirs(prev)
            self._write(cur, "0001_Riigikohus_20260102120000_aaa.html",
                        ["Jüri Tamm", "Mari Kask", "Peeter Pähkel"])
            self._write(prev, "0001_Riigikohus_20260101120000_bbb.html",
                        ["Jüri Tamm", "Mari Kask"])

            baseline = os.path.join(d, "baseline.tsv")
            cdx_cache = os.path.join(d, "cdx-cache.tsv")
            jfile = os.path.join(d, "history.json")
            rss = os.path.join(d, "feed.xml")
            md = os.path.join(d, "CHANGELOG.md")
            argv = [
                "detect_isikkooseis.py",
                "--local-current", cur,
                "--local-previous", prev,
                "--baseline", baseline,
                "--cdx-cache", cdx_cache,
                "--json", jfile,
                "--rss", rss,
                "--changelog", md,
                "--workers", "1",
            ]
            with mock.patch("sys.argv", argv):
                rc = detect.main()
            self.assertEqual(rc, 0)
            self.assertTrue(os.path.exists(jfile))
            with open(jfile, encoding="utf-8") as fh:
                history = json.load(fh)
            # 3 -> 2 muutus on tuvastatud ja emiteeritud.
            self.assertTrue(any(it.get("staatus") == "muutus" for it in history["items"]))


if __name__ == "__main__":
    unittest.main()
