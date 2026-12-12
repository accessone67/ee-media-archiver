#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
detect_isikkooseis.py — isikkooseisu (personali) muutuste tuvastamine
Wayback Machine'i hetketõmmistelt, ilma originaallehti külastamata.

Tööpõhimõte
-----------
1. Loeb arhiveerimispipeline'i väljundi `exports/snapshots.csv` (veerg
   `ava_koopia_url` on täpne Wayback Machine'i hetketõmmise URL).
2. Laeb iga lehe kohta toore HTML-i Waybackist (URL-i `id_` kuju), mitte kunagi
   originaalserverist.
3. Arvutab isikkooseisu sõrmejälje (koosseisu_sha + ametite_sha + isikute arv)
   mooduli `roster_extract.py` abil. Nimesid EI salvestata kuhugi giti.
4. Võrdleb sõrmejälge eelmise eduka hetktõmmisega:
   - baseline on failis `state/roster-baseline.tsv` (ainult hashid, arvud, viited);
   - kui baseline puudub, otsitakse eelmine õnnestunud hetktõmmis Waybacki CDX
     API-st ja võrreldakse selle vastu (kõige värskem, mis õnnestus).
5. Muutuse korral:
   - lisab kande kumulatiivsesse `ISIKKOOSEIS-MUUDATUSED.md`-sse (ainult viited),
   - lisab kande `exports/roster-muudatused.json`-i (masinloetav ajalugu),
   - genereerib RSS-voo `exports/roster-muudatused.xml` (feed-lugejatele).

Ohutusreeglid (võrreldes eelmisega):
   - originaal URL-e EI külastata – kogu diff toimub Waybackist;
   - gitti EI salvestata loetavat isikkooseisu (nimesid/ametikohti);
   - `puudub` (0 isikut) ja < 3 isikut lehti ei diffta;
   - > 50% hüpe isikute arvus loetakse KAHTLASEKS (parseri tõrge, mitte
     personalimuutus) ja seda ei avaldata .md/RSS-väljundis.

Kasutus
-------
    python3 detect_isikkooseis.py                         # tootmisrežiim (vaikimisi 1 lõim, 4 s vahe)
    python3 detect_isikkooseis.py --workers 8             # rohkem paralleelsust (NB! uputab Waybacki ja toob soft-bani)
    python3 detect_isikkooseis.py --workers 1             # järjestikune (konservatiivne, soovitatav)
    python3 detect_isikkooseis.py --dry-run               # kuivkäivitus
    python3 detect_isikkooseis.py --limit 5               # ainult 5 lehte (test)
    python3 detect_isikkooseis.py --max-runtime 1500      # graatsiline peatus + osalised tulemused
    python3 detect_isikkooseis.py --timeout 20            # lühem võrguaeg (vaikimisi 20 s)
    python3 detect_isikkooseis.py --include-media         # kaasa ka meediaväljaanded

Meediaväljaanded (alarühmas 'Meedia') jäetakse vaikimisi vahele – nende toimetus
ei ole asutuse personalinimekiri, mida projekt jälgiks.

Timeoutikindlus: skript salvestab tulemusi jooksvalt (--checkpoint-interval,
vaikimisi 25) ning lõpetab SIGTERM/SIGINT või --max-runtime saabudes graatsiliselt,
säilitades senise baasi/ajaloo.

Kohalik testimine kahe päeva kaustadega (võrguvaba):
    python3 detect_isikkooseis.py \
        --local-current  ../tulemus/archivefast \
        --local-previous "../../archive_downloader/snapshots_html (Copy)" \
        --snapshots-csv  exports/snapshots.csv
"""
from __future__ import annotations

import argparse
import csv
import gzip
import hashlib
import html
import json
import os
import random
import re
import shutil
import signal
import ssl
import subprocess
import sys
import threading
import time
import traceback
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
import zlib
from concurrent.futures import FIRST_COMPLETED, ThreadPoolExecutor, wait as futures_wait
from datetime import datetime, timedelta, timezone

try:
    from zoneinfo import ZoneInfo  # Python 3.9+
    TALLINN_TZ: ZoneInfo | None = ZoneInfo("Europe/Tallinn")
except Exception:  # pragma: no cover – fallback, kui tzdata puudub
    TALLINN_TZ = None

import roster_extract

# -----------------------------------------------------------------------------
# Seaded
# -----------------------------------------------------------------------------
USER_AGENT = "eesti-veebiarhiveerija/1.0 (+https://github.com/accessone67/eesti-veebiarhiveerija)"
DEFAULT_CATEGORY = "Eesti avalik veeb"

# Domeenid, mida vaikimisi ignoreeritakse (sama poliitika nagu allalaadimisskriptil).
# Eesti.ee riigiportaal on SPA, mille kontaktandmed laetakse alles brauseris –
# toor-Waybacki HTML on tühi ja sellest pole midagi võrrelda.
IGNORED_DOMAINS = ("eesti.ee",)

# Alarühmade nimetuskomponent, mille korral isikkooseisu EI tuvastata.
# Meediaväljaanded (uudised, tele/raadio, ajakirjad) pole personalinimekirjadega
# asutused – nende "isikkooseis" oleks toimetus, mida me ei jälgi.
MEDIA_GROUP_MARKERS = ("Meedia",)


def is_ignored_domain(url: str) -> bool:
    """Kas URL-i host on (või kuulub) ignoreeritud domeeni alla."""
    host = (urllib.parse.urlsplit(url).hostname or "").lower()
    return any(host == d or host.endswith("." + d) for d in IGNORED_DOMAINS)


def is_media_group(subgroup: str) -> bool:
    """Kas alarühm märgib meediaväljaannet (nt 'Riik - Meedia - ...')."""
    parts = [p.strip() for p in (subgroup or "").split("-")]
    return any(p in MEDIA_GROUP_MARKERS for p in parts)


def _skip_if_checked_today(prev_row: dict | None, wayback_ts: str,
                           today_utc: str) -> bool:
    """Kas leht tuleb selles jooksus vahele jätta (juba täna tehtud).

    Sama loogika nagu `archive.sh` ööpäevane tsükkel: ankur on **UTC
    kalendripäeval**, mitte libiseval 24 h aknal (libisev aken triivib).
    Leht on "täna juba tehtud", kui tema viimane edukas kontroll
    (`viimane_kontroll_iso`) jääb tänasesse UTC päeva. Lisaks kehtib
    idempotentsus: sama hetktõmmist ei võrrelda kunagi uuesti.
    """
    if prev_row is None:
        return False
    if (prev_row.get("wayback_ts") or "") == (wayback_ts or ""):
        return True
    checked_iso = (prev_row.get("viimane_kontroll_iso") or "").strip()
    if checked_iso and checked_iso[:10] == today_utc:
        return True
    return False


class RateLimiter:
    """Globaalne, lõimeturvaline päringupiiraja web.archive.org päringutele.

    Garanteerib, et kahe Waybacki päringu alguse vahel jääb vähemalt
    `min_interval` sekundit – see kehtib ka paralleelsete töölõimede korral,
    nii et `--workers` kiirendab, aga serverit ei uputata.

    Lisaks peab arvet järjestikuste tõrgete kohta (connection refused,
    429/5xx, timeout). Kui neid koguneb üle `circuit_break_limit`, tehakse
    pikem paus (cooldown). Wayback Machine paneb liiga kiire kliendi
    tulemüüri taha ja see paistab "Connection refused"-ina (soft-ban), mis
    kestab minuteid – seepärast on cooldown vaikimisi 300 s, mitte sekundid.
    """

    def __init__(self, min_interval: float,
                 circuit_break_limit: int = 8, circuit_cooldown: float = 300.0) -> None:
        self.min_interval = max(0.0, min_interval)
        self.circuit_break_limit = max(1, circuit_break_limit)
        self.circuit_cooldown = max(0.0, circuit_cooldown)
        self._lock = threading.Lock()
        self._next = 0.0
        self._consecutive_failures = 0

    def acquire(self) -> None:
        with self._lock:
            now = time.monotonic()
            wait = self._next - now
            if wait > 0:
                time.sleep(wait)
            self._next = time.monotonic() + self.min_interval

    def penalize(self, wait_seconds: float) -> None:
        """Pärast 429/5xx lükka järgmine lubatud päring kaugemale."""
        with self._lock:
            target = time.monotonic() + max(wait_seconds, self.min_interval)
            if target > self._next:
                self._next = target

    def register_success(self) -> None:
        """Õnnestunud päring lähtestab tõrgete loenduri."""
        with self._lock:
            self._consecutive_failures = 0

    def register_failure(self) -> None:
        with self._lock:
            self._consecutive_failures += 1

    def maybe_circuit_break(self) -> bool:
        """Kui tõrkeid on liiga palju järjest, lükka järgmine päring kaugemale.

        Tagastab True, kui kaitselüliti rakendus (ja loendur lähtestati).
        """
        with self._lock:
            if self._consecutive_failures >= self.circuit_break_limit:
                self._consecutive_failures = 0
                target = time.monotonic() + self.circuit_cooldown
                if target > self._next:
                    self._next = target
                return True
            return False

# Wayback Machine'i vealehed, mida ei tohi päris HTML-ina parsida.
WAYBACK_MISSING_MARKERS = (
    b"Wayback Machine has not archived that URL",
    b"This URL has been excluded from the Wayback Machine",
    b"This page is temporarily unavailable",
    b"Wayback Machine is temporarily unavailable",
)

# RFC 822 kuupäev RSS-i pubDate jaoks (UTC).
_WEEKDAYS = ("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
_MONTHS = ("Jan", "Feb", "Mar", "Apr", "May", "Jun",
           "Jul", "Aug", "Sep", "Oct", "Nov", "Dec")


def utc_now() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def parse_utc(iso: str) -> datetime:
    return datetime.strptime(iso.replace("Z", "+00:00"), "%Y-%m-%dT%H:%M:%S%z")


def safe_parse_utc(iso: str) -> datetime:
    """Nagu parse_utc, aga ei viska kunagi – vigase kuupäeva korral 'now'.

    Kaitseb aastatepikkuse töö puhul käsitsi rikutud/pärandandmete eest.
    """
    try:
        return parse_utc(iso)
    except Exception:
        return datetime.now(timezone.utc)


def estonian_time(utc_dt: datetime) -> datetime:
    """UTC -> Eesti kohalik aeg (EET/EEST), fallback +2 h."""
    if TALLINN_TZ is not None:
        return utc_dt.astimezone(TALLINN_TZ)
    return utc_dt + timedelta(hours=2)


def rfc822(utc_dt: datetime) -> str:
    return "%s, %02d %s %04d %02d:%02d:%02d GMT" % (
        _WEEKDAYS[utc_dt.weekday()], utc_dt.day, _MONTHS[utc_dt.month - 1],
        utc_dt.year, utc_dt.hour, utc_dt.minute, utc_dt.second)


def ts_to_iso(ts: str) -> str:
    """Waybacki 14-kohaline ajatempel -> ISO 8601."""
    if len(ts) < 14:
        return ""
    return "%s-%s-%sT%s:%s:%sZ" % (ts[0:4], ts[4:6], ts[6:8], ts[8:10], ts[10:12], ts[12:14])


def norm(s: str) -> str:
    s = unicodedata.normalize("NFKD", s)
    s = "".join(c for c in s if not unicodedata.combining(c))
    return re.sub(r"[^a-z0-9]+", " ", s.lower()).strip()


# -----------------------------------------------------------------------------
# Waybacki URL-id
# -----------------------------------------------------------------------------
WAYBACK_RE = re.compile(r"^(https?://web\.archive\.org/web/(\d+))/")


def wayback_ts_from_url(ava_url: str) -> str:
    m = WAYBACK_RE.match(ava_url)
    return m.group(2) if m else ""


def strip_fragment(url: str) -> str:
    """Eemaldab URL-i fragmendi (`#...`) – Waybacki CDX ja toorlaadimine seda ei vaja."""
    return url.split("#", 1)[0]


def raw_wayback_url(ava_url: str) -> str:
    """`.../web/<ts>/<orig>` -> `.../web/<ts>id_/<orig>` (toororiginaal)."""
    m = WAYBACK_RE.match(ava_url)
    if not m:
        return strip_fragment(ava_url)
    return strip_fragment(ava_url[:m.end(1)] + "id_" + ava_url[m.end(1):])


def wayback_snapshot_url(ts: str, original: str) -> str:
    return "https://web.archive.org/web/%s/%s" % (ts, original)


# -----------------------------------------------------------------------------
# Võrguabi
# -----------------------------------------------------------------------------
def _decode_content(data: bytes) -> bytes:
    """Lahti pakib Waybacki `id_` sisu (gzip/zlib), kui see on pakitud.

    urllib ei dekompresseeri automaatselt. Toetame gzip + zlib/deflate, et skript
    püsiks töös ka siis, kui Internet Archive tulevikus pakkimisviisi muudab.
    """
    if not data:
        return data
    if data[:2] == b"\x1f\x8b":
        try:
            return gzip.decompress(data)
        except Exception:
            return data
    if data[:2] in (b"\x78\x9c", b"\x78\x01", b"\x78\xda"):
        try:
            return zlib.decompress(data)
        except Exception:
            return data
    return data


def _auth_header() -> dict:
    """Internet Archive'i LOW-autentimispäis, kui IA võtmed on keskkonnas.

    Wayback Machine tõstab autenditud päringute limiiti ja ei pane neid nii
    kergesti tulemüüri taha ("Connection refused" soft-ban). Võtmed on samad,
    mida kasutab archive.sh (IA_ACCESS_KEY / IA_SECRET_KEY); puudumisel jääb
    käitumine anonüümseks nagu varem.
    """
    acc = os.environ.get("IA_ACCESS_KEY", "").strip()
    sec = os.environ.get("IA_SECRET_KEY", "").strip()
    if acc and sec:
        return {"Authorization": "LOW %s:%s" % (acc, sec)}
    return {}


def _curl_get(url: str, timeout: int) -> bytes | None:
    """Varuallalaadimine curl-iga (sama transport, mida kasutab archive.sh).

    Kasutatakse siis, kui urllib saab Waybackilt "Connection refused" (soft-ban):
    curl läbiräägib ühenduse teistmoodi ja on GitHub Actions'i runneritel sageli
    usaldusväärsem. Tagastab toored baidid või None (curl puudub / ebaõnnestus).
    """
    if shutil.which("curl") is None:
        return None
    acc = os.environ.get("IA_ACCESS_KEY", "").strip()
    sec = os.environ.get("IA_SECRET_KEY", "").strip()
    cmd = ["curl", "-sS", "-4", "-L", "--fail",
           "--connect-timeout", "15",
           "--max-time", str(timeout),
           "-H", "User-Agent: %s" % USER_AGENT]
    if acc and sec:
        cmd += ["-H", "Authorization: LOW %s:%s" % (acc, sec)]
    cmd += ["--", url]
    try:
        proc = subprocess.run(cmd, capture_output=True, check=False, timeout=timeout + 10)
    except (OSError, subprocess.SubprocessError):
        return None
    if proc.returncode != 0:
        return None
    return proc.stdout


def _is_connection_refused(err: Exception) -> bool:
    """Kas tegu on TCP-taseme "Connection refused" (Errno 111) veaga.

    See on Waybacki soft-ban/IP-bloki sümptom, mitte hetkeline kõikumine:
    sekundite-minutite jooksul uuesti proovimine seda ei lahenda.
    """
    if isinstance(err, urllib.error.URLError):
        reason = err.reason
        if isinstance(reason, ConnectionRefusedError):
            return True
        if isinstance(reason, OSError) and getattr(reason, "errno", None) == 111:
            return True
    return False


def _is_ssl_handshake_error(err: Exception) -> bool:
    """Kas tegu on TLS-kätluse tõrkega (nt 'handshake operation timed out').

    Ka see on ühenduse loomise tõrge, mitte lehe sisu probleem – seda ei tasu
    samas jooksus korduvalt uuesti proovida.
    """
    if isinstance(err, urllib.error.URLError):
        return isinstance(err.reason, ssl.SSLError)
    return isinstance(err, ssl.SSLError)


def _should_fail_fast(err: Exception) -> bool:
    """Ühenduse loomise tõrked → ära põleta eelarvet kasututele kordustele."""
    return _is_connection_refused(err) or _is_ssl_handshake_error(err)


def _failure_kind(err: Exception | None) -> str:
    """Liigitab vea lühikeseks sildiks (ainult diagnostika jaoks)."""
    if err is None:
        return "unknown"
    if isinstance(err, urllib.error.HTTPError):
        return "http_%d" % err.code
    if isinstance(err, urllib.error.URLError):
        reason = err.reason
        if isinstance(reason, ConnectionRefusedError) or (
                isinstance(reason, OSError) and getattr(reason, "errno", None) == 111):
            return "connection_refused"
        if isinstance(reason, ssl.SSLError):
            return "ssl_handshake"
        if isinstance(reason, TimeoutError):
            return "timeout"
        return "url_error"
    if isinstance(err, ssl.SSLError):
        return "ssl_handshake"
    if isinstance(err, TimeoutError):
        return "timeout"
    return "other"


# Veatüüpide loendurid (AINULT arvud, mitte lehe sisu ega isikuandmed).
_FAILURE_COUNTS: dict[str, int] = {}
_FAILURE_LOCK = threading.Lock()


def _count_failure(kind: str) -> None:
    with _FAILURE_LOCK:
        _FAILURE_COUNTS[kind] = _FAILURE_COUNTS.get(kind, 0) + 1


def _failure_summary() -> str:
    with _FAILURE_LOCK:
        if not _FAILURE_COUNTS:
            return "tõrkeid: 0"
        parts = sorted(_FAILURE_COUNTS.items(), key=lambda kv: -kv[1])
        return "tõrkeid: " + ", ".join("%s=%d" % (k, v) for k, v in parts)


def http_get(url: str, timeout: int, retries: int = 4, delay: float = 4.0,
             limiter: "RateLimiter | None" = None, budget: float = 90.0) -> bytes | None:
    """Tagastab sisu baitidena (gzip lahti pakitud) või None (ebaõnnestumine).

    Ajutisi tõrkeid (429/5xx, 403, timeout) korratakse kasvava taganemisega
    (koos jitter'iga). Ühenduse loomise tõrked (connection refused, TLS-kätlus)
    ebaõnnestuvad kiiresti – neid ei korrata samas jooksus. Järjestikused tõrked
    käivitavad kaitselüliti (vt RateLimiter). Kogu katse on piiratud `budget`
    sekundiga, et ükski leht ei sööks ebaproportsionaalselt aega.
    """
    last_err: Exception | None = None
    use_auth = bool(_auth_header())
    started = time.monotonic()
    for attempt in range(retries):
        if limiter is not None:
            limiter.acquire()
        headers = {"User-Agent": USER_AGENT}
        if use_auth:
            headers.update(_auth_header())
        try:
            req = urllib.request.Request(url, headers=headers)
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                data = _decode_content(resp.read())
                if limiter is not None:
                    limiter.register_success()
                return data
        except urllib.error.HTTPError as e:
            last_err = e
            # 401 autenditud päringul = võtmed aegunud/valed: lange anonüümsele
            # režiimile (nagu archive.sh), selle asemel et kõik päringud tappa.
            if e.code == 401 and use_auth:
                use_auth = False
                continue
            # 403/429/5xx on taristu – proovi uuesti; 404/410/451 jätame rahule.
            if e.code not in (403, 429, 500, 502, 503, 504):
                break
            if e.code == 429 and limiter is not None:
                limiter.penalize(delay * (attempt + 1) * 2)
        except Exception as e:  # URLError (sh connection refused), timeout jne
            last_err = e
            # Kui urllib sai ühenduse loomise tõrke (soft-ban/TLS), proovi sama
            # päringut esimesel katsel korra curl-iga – sama transport, mida
            # kasutab archive.sh. Logist on näha, kas curl jõuab läbi.
            if attempt == 0:
                curled = _curl_get(url, timeout)
                if curled is not None:
                    sys.stderr.write("  ↪ urllib ebaõnnestus (%s) – curl fallback õnnestus: %s\n" % (last_err, url))
                    if limiter is not None:
                        limiter.register_success()
                    return _decode_content(curled)
            # Ühenduse loomise tõrge on IP-blokk/TLS-tõrge, mitte hetkeline
            # kõikumine: ära põleta eelarvet kasututele kordustele.
            if _should_fail_fast(e):
                break

        # Ajutine tõrge: loenda järjestikused tõrked ja vajadusel rakenda
        # kaitselüliti (pikk paus), enne järgmist katset.
        if limiter is not None:
            limiter.register_failure()
            limiter.maybe_circuit_break()
        if time.monotonic() - started > budget:
            break
        if attempt < retries - 1:
            # Jitter väldib sünkroonset uuesti-tabamist (thundering herd).
            time.sleep(min(30.0, delay * (2 ** attempt)) * random.uniform(0.7, 1.3))

    _count_failure(_failure_kind(last_err))
    sys.stderr.write("  ! allalaadimine ebaõnnestus: %s (%s)\n" % (url, last_err))
    return None


def download_snapshot(ava_url: str, timeout: int, delay: float,
                      limiter: "RateLimiter | None" = None) -> bytes | None:
    """Laeb toore HTML-i Waybackist; lükkab tagasi Waybacki vealehed."""
    raw_url = raw_wayback_url(ava_url)
    data = http_get(raw_url, timeout, delay=delay, limiter=limiter)
    if data is None:
        return None
    for marker in WAYBACK_MISSING_MARKERS:
        if marker in data:
            return None
    return data


def cdx_previous(final_url: str, current_ts: str, timeout: int,
                 delay: float = 0.5, limiter: "RateLimiter | None" = None) -> tuple[str, str] | None:
    """Leiab CDX API-st kõige värskema õnnestunud hetktõmmise ENNE current_ts.

    Tagastab (wayback_ts, original) või None. Tulemus hoitakse vahemälus
    (AINULT URL + ajatemplid), et esimesel jooksul CDX-päringuid mitte korrata.
    """
    key = strip_fragment(final_url)
    with _CDX_CACHE_LOCK:
        cached = _CDX_CACHE.get(key)
    if cached is not None:
        return cached

    q = urllib.parse.quote(key, safe="")
    url = ("https://web.archive.org/cdx/search/cdx?url=%s&output=json"
           "&fl=timestamp,original&filter=statuscode:200&limit=-5" % q)
    data = http_get(url, timeout, retries=4, delay=delay, limiter=limiter)
    if data is None:
        return None
    try:
        rows = json.loads(data.decode("utf-8", errors="ignore"))
    except Exception:
        return None
    if not isinstance(rows, list) or len(rows) < 2:
        return None
    # Esimene rida on päis ['timestamp','original'], ülejäänud tõusvas järjekorras.
    for row in reversed(rows[1:]):
        if not isinstance(row, list) or len(row) < 2:
            continue
        ts, original = str(row[0]), str(row[1])
        if ts.isdigit() and ts < current_ts and original.startswith("http"):
            with _CDX_CACHE_LOCK:
                _CDX_CACHE[key] = (ts, original)
            return ts, original
    return None


# -----------------------------------------------------------------------------
# Sõrmejälg
# -----------------------------------------------------------------------------
def fingerprint(raw: bytes, fname: str, allikas: str) -> dict:
    """Arvutab isikkooseisu sõrmejälje + mälus hoitavad nime/ameti võtmed.

    NB! `names` ja `pairs` on AINULT mälus suunaarvude (lisandus/lahkus/
    ametikohamuutus) arvutamiseks – neid EI tohi kuhugi giti kirjutada.
    Püsivaks salvestamiseks kasutatakse ainult räsisid ja arve.
    """
    text = raw.decode("utf-8", errors="ignore")
    r = roster_extract.extract_html(text, fname, allikas)
    names: set[str] = set()
    pairs: dict[str, str] = {}
    for p in r.get("isikud", []):
        n = roster_extract.norm_name(p.get("nimi") or "")
        if not n:
            continue
        names.add(n)
        pairs[n] = roster_extract.norm_name(p.get("amet") or "")
    return {
        "meetod": r["meetod"],
        "isikute_arv": r["isikute_arv"],
        "koosseisu_sha": r["koosseisu_sha"],
        "ametite_sha": r["ametite_sha"],
        "names": names,
        "pairs": pairs,
    }


def diff_counts(prev: dict, cur: dict) -> tuple[int | None, int | None, int | None]:
    """Arvutab (lisandus, lahkus, ametikohamuutus) – puhtad arvud, mitte nimed.

    Vajab mõlemal poolel `names` ja `pairs` (mälus). Kui need puuduvad
    (nt baseline'ist loetud eelmine seis), tagastab (None, None, None).
    """
    if "names" not in prev or "names" not in cur:
        return None, None, None
    p_names = prev.get("names") or set()
    c_names = cur.get("names") or set()
    p_pairs = prev.get("pairs") or {}
    c_pairs = cur.get("pairs") or {}
    lisandus = len(c_names - p_names)
    lahkus = len(p_names - c_names)
    common = p_names & c_names
    amk = sum(1 for n in common if p_pairs.get(n) != c_pairs.get(n))
    return lisandus, lahkus, amk


def classify(prev: dict, cur: dict) -> str | None:
    """Tagastab 'koosseis', 'ametikohad', 'KAHTLANE' või None."""
    vana = int(prev.get("isikute_arv") or 0)
    uus = int(cur.get("isikute_arv") or 0)

    # Quality gate: tühi/väga väike leht ei ole võrreldav.
    if cur.get("meetod") == "puudub" or uus < 3:
        return None

    # Eelmine hetktõmmis oli tühi/katkine, praegune on loetav – see on
    # peaaegu alati lehe/parseri paranemine, mitte massiline palkamine.
    if vana == 0 and uus > 0:
        return "KAHTLANE"

    # Sanity: liiga suur hüpe on peaaegu alati parseri/lehe tõrge.
    if vana and (abs(uus - vana) / float(vana)) > 0.5:
        return "KAHTLANE"

    if prev.get("koosseisu_sha") != cur.get("koosseisu_sha"):
        return "koosseis"
    if prev.get("ametite_sha") != cur.get("ametite_sha"):
        return "ametikohad"
    return None


# -----------------------------------------------------------------------------
# Baseline (state/roster-baseline.tsv) – ainult hashid + arvud + viited
# -----------------------------------------------------------------------------
BASELINE_HEADER = (
    "# final_url<TAB>wayback_ts<TAB>iso<TAB>koosseisu_sha<TAB>ametite_sha"
    "<TAB>isikute_arv<TAB>meetod<TAB>viimane_kontroll_iso\n"
    "# Ainult isikkooseisu sõrmejäljed ja viited – nimesid ega ametikohti ei salvestata.\n"
)


def load_baseline(path: str) -> dict[str, dict]:
    out: dict[str, dict] = {}
    if not os.path.exists(path):
        return out
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            if not line.strip() or line.startswith("#"):
                continue
            cols = line.rstrip("\n").split("\t")
            if len(cols) < 7 or not cols[0].startswith("http"):
                continue
            try:
                out[cols[0]] = {
                    "wayback_ts": cols[1],
                    "iso": cols[2],
                    "koosseisu_sha": cols[3],
                    "ametite_sha": cols[4],
                    "isikute_arv": int(cols[5] or 0),
                    "meetod": cols[6],
                    "viimane_kontroll_iso": cols[7] if len(cols) > 7 else "",
                }
            except (ValueError, IndexError):
                continue
    return out


def save_baseline(path: str, data: dict[str, dict]) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(BASELINE_HEADER)
        for url in sorted(data):
            b = data[url]
            fh.write("%s\t%s\t%s\t%s\t%s\t%d\t%s\t%s\n" % (
                url, b["wayback_ts"], b["iso"], b["koosseisu_sha"],
                b["ametite_sha"], int(b["isikute_arv"] or 0), b["meetod"],
                b["viimane_kontroll_iso"]))
    os.replace(tmp, path)


# -----------------------------------------------------------------------------
# CDX vahemälu (AINULT URL-id + ajatemplid – MITTE isikuandmed ega lehe HTML).
# Väldib kallite CDX-päringute kordamist esimesel jooksul (baasi veel pole).
# -----------------------------------------------------------------------------
CDX_CACHE_HEADER = (
    "# final_url<TAB>wayback_ts<TAB>original\n"
    "# AINULT arhiveeritavate lehtede URL-id ja Waybacki ajatemplid – isikuandmeid ei salvestata.\n"
)


def load_cdx_cache(path: str) -> dict[str, tuple[str, str]]:
    out: dict[str, tuple[str, str]] = {}
    if not os.path.exists(path):
        return out
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            if not line.strip() or line.startswith("#"):
                continue
            cols = line.rstrip("\n").split("\t")
            if len(cols) >= 3 and cols[0].startswith("http"):
                out[cols[0]] = (cols[1], cols[2])
    return out


def save_cdx_cache(path: str, data: dict[str, tuple[str, str]]) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(CDX_CACHE_HEADER)
        for url in sorted(data):
            ts, orig = data[url]
            fh.write("%s\t%s\t%s\n" % (url, ts, orig))
    os.replace(tmp, path)


# Käesoleva jooksu vahemälu (laetakse main() alguses, salvestatakse lõpus).
_CDX_CACHE: dict[str, tuple[str, str]] = {}
_CDX_CACHE_LOCK = threading.Lock()


def baseline_row(url: str, wayback_ts: str, fp: dict) -> dict:
    return {
        "wayback_ts": wayback_ts,
        "iso": ts_to_iso(wayback_ts),
        "koosseisu_sha": fp["koosseisu_sha"],
        "ametite_sha": fp["ametite_sha"],
        "isikute_arv": fp["isikute_arv"],
        "meetod": fp["meetod"],
        "viimane_kontroll_iso": utc_now(),
    }


# -----------------------------------------------------------------------------
# Kumulatiivne ajalugu (JSON on .md ja RSS-i allikas)
# -----------------------------------------------------------------------------
def load_history(path: str) -> dict:
    if os.path.exists(path):
        try:
            with open(path, encoding="utf-8") as fh:
                data = json.load(fh)
            if isinstance(data, dict) and isinstance(data.get("items"), list):
                data.setdefault("hoiatused", {})
                return data
        except Exception as e:
            # Ära lase rikutud failil ajalugu vaikselt nullida – tee varukoopia
            # (aastatepikkuse autonoomse töö puhul on ajalugu väärtuslik).
            backup = path + ".corrupt"
            try:
                os.replace(path, backup)
                sys.stderr.write("  ! ajalugu %s oli vigane (%s) – varukoopia: %s\n" % (path, e, backup))
            except Exception:
                sys.stderr.write("  ! ajalugu %s oli vigane (%s) – jätkatakse tühjalt\n" % (path, e))
    return {"items": [], "hoiatused": {}}


def save_history(path: str, history: dict) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        json.dump(history, fh, ensure_ascii=False, indent=2)
        fh.write("\n")
    os.replace(tmp, path)


def change_id(final_url: str, ts: str, muutus: str) -> str:
    return hashlib.sha256(("%s|%s|%s" % (final_url, ts, muutus)).encode("utf-8")).hexdigest()[:16]


def _ensure_parent(path: str) -> None:
    """Loob sihtfaili kataloogi, kui see veel puudub (fresh clone'i kaitse)."""
    d = os.path.dirname(path)
    if d:
        os.makedirs(d, exist_ok=True)


def _atomic_write_text(path: str, text: str) -> None:
    """Kirjutab faili aatomi(järgselt) – kaitseb SIGTERM-i (timeout) eest.

    Kirjutatakse esmalt `path.tmp`-sse ja siis vahetatakse `os.replace`-ga
    sihtfaili kohale, nii et katkestus poole kirjutamise pealt ei jäta maha
    poolikut/rikutud faili (mida commit-etapp muidu pimedalt pushiks).
    """
    _ensure_parent(path)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(text)
    os.replace(tmp, path)


# -----------------------------------------------------------------------------
# Sisendi lugemine
# -----------------------------------------------------------------------------
def read_snapshot_entries(csv_path: str, category: str, skip_ignored: bool = True,
                          skip_media: bool = True) -> list[dict]:
    """Loeb snapshots.csv-st ainult eduka Wayback-URL-iga kategooria lehed.

    `skip_ignored=True` jätab vahele IGNORED_DOMAINS-is olevad domeenid (nt
    eesti.ee riigiportaal, mis on SPA ja toor-HTML-is tühi).
    `skip_media=True` jätab vahele meediaväljaanded (alarühmas 'Meedia') –
    nende toimetust ei jälgita isikkooseisuna.
    """
    entries = []
    with open(csv_path, encoding="utf-8-sig", newline="") as fh:
        for row in csv.DictReader(fh):
            if (row.get("kategooria") or "").strip() != category:
                continue
            ava = (row.get("ava_koopia_url") or "").strip()
            if not ava.startswith("http"):
                continue
            final_url = (row.get("final_url") or row.get("url") or "").strip()
            if not final_url.startswith("http"):
                continue
            if skip_ignored and is_ignored_domain(final_url):
                continue
            if skip_media and is_media_group(row.get("alarühm") or ""):
                continue
            entries.append({
                "nimetus": (row.get("nimetus") or "").strip() or final_url,
                "url": (row.get("url") or final_url).strip(),
                "final_url": final_url,
                "ava_url": ava,
                "wayback_ts": wayback_ts_from_url(ava),
            })
    entries.sort(key=lambda e: e["final_url"])
    return entries


def read_all_watched_urls(csv_path: str) -> set[str]:
    """Tagastab KÕIGI snapshots.csv-s olevate (jälgitavate) lehtede võtmed.

    Kasutatakse baseline'i prügikoristuseks: kui URL on nimekirjadest
    (master.txt/community.txt) eemaldatud, kaob see ka snapshots.csv-st ja me
    saame selle jäänukrea baasist ära koristada.
    """
    keys: set[str] = set()
    if not os.path.exists(csv_path):
        return keys
    with open(csv_path, encoding="utf-8-sig", newline="") as fh:
        for row in csv.DictReader(fh):
            final = (row.get("final_url") or row.get("url") or "").strip()
            if final.startswith("http"):
                keys.add(final)
    return keys


def read_status_lookup(csv_path: str) -> dict[str, dict]:
    """Loeb snapshots.csv-st STATUS.md-ga sama info iga lehe kohta.

    Tagastab `final_url -> {olek, aeg_eesti, onnestumine, ava_url, vordle_url,
    ajalugu_url}` – kasutatakse RSS-i rikastamiseks praeguse arhiiviseisuga.
    """
    out: dict[str, dict] = {}
    if not os.path.exists(csv_path):
        return out
    with open(csv_path, encoding="utf-8-sig", newline="") as fh:
        for row in csv.DictReader(fh):
            final = (row.get("final_url") or row.get("url") or "").strip()
            if not final.startswith("http"):
                continue
            out[final] = {
                "olek": (row.get("olek") or "").strip(),
                "aeg_eesti": (row.get("ajatempel_eesti") or "").strip(),
                "onnestumine": (row.get("onnestumine") or "").strip(),
                "ava_url": (row.get("ava_koopia_url") or "").strip(),
                "vordle_url": (row.get("vordle_muudatusi_url") or "").strip(),
                "ajalugu_url": (row.get("ajalugu_url") or "").strip(),
            }
    return out


def read_local_entries(current_dir: str, previous_dir: str | None, csv_path: str | None) -> tuple[list[dict], dict[str, dict]]:
    """Kohalik testimisrežiim: kahe päeva HTML-kaustad + (valikuline) snapshots.csv.

    Tagastab (current_entries, previous_entries).
    """
    lookup: dict[str, str] = {}   # norm(nimetus) -> final_url
    if csv_path and os.path.exists(csv_path):
        with open(csv_path, encoding="utf-8-sig", newline="") as fh:
            for row in csv.DictReader(fh):
                name = (row.get("nimetus") or "").strip()
                final = (row.get("final_url") or row.get("url") or "").strip()
                if name and final.startswith("http"):
                    lookup[norm(name)] = final

    def build(directory: str | None) -> list[dict]:
        out: list[dict] = []
        if not directory or not os.path.isdir(directory):
            return out
        for fname in sorted(os.listdir(directory)):
            if not fname.endswith(".html"):
                continue
            m = re.match(r"^\d+_(.+?)_(\d{14})_[0-9a-f]+\.html$", fname)
            if not m:
                continue
            org, ts = m.group(1).replace("_", " "), m.group(2)
            final_url = lookup.get(norm(org), "")
            if not final_url:
                # Ilma snapshots.csv-ta kasutame stabiilset näidis-URL-i.
                slug = re.sub(r"[^a-z0-9]+", "-", norm(org)).strip("-")
                final_url = "https://example.invalid/%s" % slug
            out.append({
                "nimetus": org,
                "url": final_url,
                "final_url": final_url,
                "file": os.path.join(directory, fname),
                "wayback_ts": ts,
                "ava_url": wayback_snapshot_url(ts, final_url),
            })
        out.sort(key=lambda e: e["final_url"])
        return out

    current = build(current_dir)
    previous = {e["final_url"]: e for e in build(previous_dir)}
    return current, previous


# -----------------------------------------------------------------------------
# Väljundid
# -----------------------------------------------------------------------------
def _shield(label: str, value: str, color: str) -> str:
    """shields.io märk (badge) – väärtused URL-kodeeritakse."""
    q = urllib.parse.quote
    return "![%s](https://img.shields.io/badge/%s-%s-%s)" % (label, q(label), q(value), color)


def _render_md_table(items: list[dict]) -> list[str]:
    out = [
        "| Kuupäev (Eesti aeg) | Asutus | Muutus | Isikuid (enne → pärast) | Arhiveeritud koopiad (Wayback) | Originaal |",
        "|---|---|---|---|---|---|",
    ]
    for it in items:
        iso = it.get("snapshot_parast_iso") or it.get("avastatud_utc") or utc_now()
        dt = estonian_time(safe_parse_utc(iso))
        if it["muutus"] == "koosseis":
            typ = "👥 koosseis"
        elif it["muutus"] == "KAHTLANE":
            typ = "⚠️ kahtlane"
        else:
            typ = "📋 ametikohad"
        cnt = "%d → %d" % (it["isikuid_enne"], it["isikuid_parast"])
        detail = _direction_detail(it)
        if detail:
            cnt += " (%s)" % detail
        out.append("| %s | **%s** | %s | %s | [enne](%s) → [pärast](%s) | [%s](%s) |" % (
            dt.strftime("%d.%m.%Y %H:%M"),
            md_escape(it["asutus"]),
            typ,
            cnt,
            it["snapshot_enne_url"], it["snapshot_parast_url"],
            md_escape(it["nimetus"]), it["final_url"]))
    return out


def _render_md_recent(it: dict) -> list[str]:
    iso = it.get("snapshot_parast_iso") or it.get("avastatud_utc") or utc_now()
    dt = estonian_time(safe_parse_utc(iso))
    emoji = "👥" if it["muutus"] == "koosseis" else "📋"
    typ = "koosseis muutus" if it["muutus"] == "koosseis" else "ametikohad muutusid"
    detail = _direction_detail(it)
    suffix = ("; %s" % detail) if detail else ""
    return [
        "- **%s** · %s **%s** — %s (%d → %d isikut%s)" % (
            dt.strftime("%d.%m.%Y %H:%M"), emoji, md_escape(it["asutus"]), typ,
            it["isikuid_enne"], it["isikuid_parast"], suffix),
        "  - Arhiiv: [enne](%s) → [pärast](%s) · [Originaal](%s)" % (
            it["snapshot_enne_url"], it["snapshot_parast_url"], it["final_url"]),
    ]


def render_md(history: dict, feed_url: str, tracked: int = 0, repo_url: str = "") -> str:
    """Renderdab professionaalse, kumulatiivse isikkooseisu muudatuste logi."""
    items = [i for i in history.get("items", []) if i.get("staatus") == "muutus"]
    generated_iso = history.get("generated_at_utc") or utc_now()
    gen_local = estonian_time(safe_parse_utc(generated_iso))
    total = len(items)

    raw_base = ""
    if repo_url:
        raw_base = repo_url.replace("github.com", "raw.githubusercontent.com").rstrip("/") + "/main"
    snapshots_url = (raw_base + "/exports/snapshots.csv") if raw_base else "./exports/snapshots.csv"
    # NB! Wiki lehe failinimi on ASCII-kujul ("jalgimine", ilma täpitähtedeta) –
    # sellega peab ka URL täpselt kattuma.
    wiki_url = ("https://github.com/accessone67/eesti-veebiarhiveerija/wiki/"
                "Isikkooseisu-muudatuste-jalgimine")
    wiki_rss_url = wiki_url + "#kuidas-rss-voogu-tellida"

    badges = [
        _shield("uuendatud", gen_local.strftime("%d.%m.%Y"), "blue"),
        _shield("muudatusi kokku", str(total), "brightgreen" if total else "lightgrey"),
    ]
    if tracked > 0:
        badges.append(_shield("jälgitavaid lehti", str(tracked), "lightgrey"))

    lines = [
        "# Isikkooseisu muudatuste logi",
        "",
        " ".join(badges),
        "",
        "> Automaatne, **kumulatiivne** register avaliku sektori asutuste **isikkooseisu**",
        "> (personali) muutustest. Muutus tuvastatakse **Wayback Machine'i** arhiveeritud",
        "> koopiate võrdlemisel – originaallehti ei külastata. Siin on ainult **viited** ja",
        "> **arvud**; nimesid, ametikohti ega kontaktandmeid ei salvestata.",
        "",
        "| | |",
        "|---|---|",
        "| 🕒 **Viimati uuendatud** | %s |" % gen_local.strftime("%d.%m.%Y %H:%M %Z"),
        "| 📊 **Muudatusi kokku** | %d |" % total,
        "| 🔔 **RSS-voog** | [roster-muudatused.xml](%s) · [tellimise juhend](%s) |" % (feed_url, wiki_rss_url),
        "| 📋 **Kõik arhiveeritud lehed** | [snapshots.csv](%s) |" % snapshots_url,
        "| 📖 **Lugemisjuhend** | [Wiki: Isikkooseisu muudatuste jälgimine](%s) |" % wiki_url,
        "",
        "---",
        "",
    ]

    if not items:
        lines += [
            "## 📭 Muudatused",
            "",
            "> Hetkel ei ole ühtegi isikkooseisu muudatust tuvastatud. Esimesed kanded ilmuvad",
            "> siia automaatselt, kui mõne asutuse isikkooseis arhiveeritud koopiate vahel muutub.",
            "",
        ]
    elif len(items) <= 5:
        lines.append("## 📜 Muudatuste ajalugu")
        lines.append("")
        lines += _render_md_table(items)
        lines.append("")
    else:
        lines += [
            "## 📌 Viimased muudatused",
            "",
        ]
        for it in items[:5]:
            lines += _render_md_recent(it)
        lines += [
            "",
            "## 📜 Kogu ajalugu",
            "",
            "<details>",
            "<summary>Näita kõiki %d kirjet</summary>" % total,
            "",
        ]
        lines += _render_md_table(items)
        lines += [
            "",
            "</details>",
            "",
        ]

    hoiatused = [v for v in history.get("hoiatused", {}).values() if v.get("staatus") == "kahtlane"]
    if hoiatused:
        hoiatused.sort(key=lambda x: x.get("avastatud_utc") or "", reverse=True)
        lines += [
            "---",
            "",
            "## ⚠️ Kahtlased tuvastused (käsitsi ülevaatus)",
            "",
            "> Järsud hüpped isikkooseisu arvus (üle 50%) loetakse tõenäoliselt lehe/parseri",
            "> tõrkeks, mitte tegelikuks personalimuutuseks. Need kanded EI lähe põhilogi, kuid on",
            "> siin loetletud, et neid saaks vajadusel käsitsi üle vaadata.",
            "",
        ]
        lines += _render_md_table(hoiatused)
        lines.append("")

    lines += [
        "---",
        "",
        "## 🔍 Kuidas seda logi lugeda",
        "",
        "- **Kuupäev** – hetktõmmise aeg (Eesti aeg), millal muutus arhiveeritud koopias ilmnes.",
        "- **Isikuid (enne → pärast)** – tuvastatud isikkooseisu suurus; arv ei avalda, kes täpselt.",
        "- **Arhiveeritud koopiad (Wayback)** – kaks püsivat linki Internet Archive'i: `enne`",
        "  (eelmine seis) ja `pärast` (uus seis).",
        "- **Originaal** – link asutuse praegusele lehele.",
        "",
        "Muutuse sisu kontrollimiseks ava link **pärast** ja võrdle seda lingiga **enne** –",
        "näed täpselt, mis kahe arhiveeritud koopia vahel muutus.",
        "",
        "## 🛡️ Metoodika ja privaatsus",
        "",
        "- Võrdlus toimub **ainult Wayback Machine'i** koopiate põhjal; originaalservereid ei külastata.",
        "- Isikkooseisust arvutatakse **sõrmejäljed** (räsid) ja võrreldakse; sellesse faili ega",
        "  gitti ei salvestata nimesid, ametikohti ega kontaktandmeid.",
        "- Järsud, üle 50% hüpped ja tühjad lehed loetakse pigem lehe/parseri tõrkeks ning neid",
        "  logisse **ei** kanta.",
        "- Logi on **kumulatiivne**: uued kanded lisatakse ettepoole, vanu ei kustutata.",
        "",
        "---",
        "",
        "_Fail genereeritakse automaatselt arhiveerimisjooksu järel (`detect_isikkooseis.py`). · "
        "RSS: [roster-muudatused.xml](%s) · Alusandmed: [snapshots.csv](%s)_" % (feed_url, snapshots_url),
        "",
    ]
    return "\n".join(lines)


def md_escape(s: str) -> str:
    return s.replace("|", "\\|").replace("\n", " ")


def xml_escape(s: str) -> str:
    return html.escape(s, quote=True)


def _eet_date(iso: str) -> str:
    """ISO (UTC) -> Eesti kohalik kuupäev DD.MM.YYYY (tühi, kui sisend puudub)."""
    if not iso:
        return ""
    return estonian_time(safe_parse_utc(iso)).strftime("%d.%m.%Y")


def _direction_detail(it: dict) -> str:
    """Inimloetav suunakirjeldus (ainult arvud) – tühi, kui andmed puuduvad.

    Õiguslikult ohutu: ei sisalda nimesid ega ametikohti, ainult agregaatarve.
    """
    if it.get("muutus") == "koosseis":
        if it.get("lisandus") is None or it.get("lahkus") is None:
            return ""
        return "lisandus %d, lahkus %d" % (it["lisandus"], it["lahkus"])
    if it.get("ametikoht_muutus") is None:
        return ""
    return "ametikohamuutus %d" % it["ametikoht_muutus"]


def _status_icon(olek: str) -> str:
    """STATUS.md oleku sildile vastav emoji (RSS-i professionaalsemaks)."""
    if olek in ("Värskelt salvestatud", "Eelmine koopia"):
        return "🟢"
    if olek == "Ajutine tõrge":
        return "🟠"
    if olek in ("Järjekorras", "Ootel"):
        return "⏳"
    return ""


def render_rss(history: dict, feed_url: str, repo_url: str,
               status_lookup: dict | None = None) -> str:
    items = [i for i in history.get("items", []) if i.get("staatus") == "muutus"]
    status_lookup = status_lookup or {}
    now = datetime.now(timezone.utc)
    # Kuupäev pealkirja alguses, et hiljem oleks kohe näha, mis kuupäeva seis
    # voog on (Eesti kohalik aeg).
    feed_title = "%s – %s" % (
        estonian_time(now).strftime("%d.%m.%Y"),
        "Eesti avaliku veebi arhiiv – isikkooseisu muudatused")
    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<rss version="2.0" xmlns:atom="http://www.w3.org/2005/Atom" '
        'xmlns:content="http://purl.org/rss/1.0/modules/content/">',
        "  <channel>",
        "    <title>%s</title>" % xml_escape(feed_title),
        "    <link>%s</link>" % xml_escape(repo_url),
        "    <description>%s</description>" % xml_escape(
            "Automaatsed teavitused avaliku sektori asutuste isikkooseisu (personali) muutustest. "
            "Kirje sisaldab linki Wayback Machine'i arhiveeritud koopiale ja originaallehele."),
        "    <language>et</language>",
        "    <lastBuildDate>%s</lastBuildDate>" % rfc822(now),
        "    <atom:link href=\"%s\" rel=\"self\" type=\"application/rss+xml\"/>" % xml_escape(feed_url),
    ]
    for it in items:
        dt = safe_parse_utc(it.get("avastatud_utc") or utc_now())
        title = "%s – %s" % (it["asutus"], "koosseis muutus" if it["muutus"] == "koosseis" else "ametikohad muutusid")
        detail = _direction_detail(it)
        if it["muutus"] == "koosseis":
            lead = "Isikkooseis muutus: <strong>%d → %d</strong> isikut" % (
                it["isikuid_enne"], it["isikuid_parast"])
        else:
            lead = "Ametikohad muutusid (isikuid: <strong>%d</strong>" % it["isikuid_parast"]
        if detail:
            lead += ", %s" % detail
        if it["muutus"] != "koosseis":
            lead += ")"
        lead += "."
        # NB! HTML-sildid jäetakse siin tahtlikult alles (RSS-i description on HTML),
        # aga dünaamilised väärtused (nimed, URL-id) tuleb eraldi eskeipida.
        enne = xml_escape(it.get("snapshot_enne_url") or "")
        parast = xml_escape(it.get("snapshot_parast_url") or "")
        orig = xml_escape(it.get("final_url") or "")
        name = xml_escape(it.get("nimetus") or it.get("asutus") or "")
        # Lingi tekstile lisatakse viidatava hetktõmmise kuupäev (Eesti aeg),
        # et oleks kohe selge, millisele kuupäevale kumbki link viitab.
        enne_iso = it.get("snapshot_enne_iso") or ts_to_iso(it.get("snapshot_enne_ts") or "")
        parast_iso = it.get("snapshot_parast_iso") or ts_to_iso(it.get("snapshot_parast_ts") or "")
        enne_date = _eet_date(enne_iso)
        parast_date = _eet_date(parast_iso)
        enne_label = xml_escape("enne" + (" (%s)" % enne_date if enne_date else ""))
        parast_label = xml_escape("pärast" + (" (%s)" % parast_date if parast_date else ""))
        # Faktide read esitatakse loeteluna – skaneeritavam kui üks pikk lõik.
        rows = [
            "<li><strong>Arhiveeritud (Wayback):</strong> <a href=\"%s\">%s</a> → <a href=\"%s\">%s</a></li>"
            % (enne, enne_label, parast, parast_label),
            "<li><strong>Originaal:</strong> <a href=\"%s\">%s</a></li>" % (orig, name),
        ]

        # Praegune arhiiviseis STATUS.md-st (sama info, mis snapshots.csv-s).
        status = status_lookup.get(it.get("final_url") or "")
        links_row = ""
        if status and (status.get("olek") or status.get("aeg_eesti") or status.get("onnestumine")):
            parts = []
            if status.get("olek"):
                icon = _status_icon(status["olek"])
                parts.append("%s %s" % (icon, xml_escape(status["olek"])) if icon
                             else xml_escape(status["olek"]))
            if status.get("aeg_eesti"):
                parts.append("viimane koopia %s" % xml_escape(status["aeg_eesti"]))
            if status.get("onnestumine"):
                parts.append("õnnestumine %s" % xml_escape(status["onnestumine"]))
            rows.append("<li><strong>Praegune arhiiviseis:</strong> %s</li>" % " · ".join(parts))
            slinks = []
            if status.get("ava_url"):
                slinks.append("<a href=\"%s\">Ava koopia</a>" % xml_escape(status["ava_url"]))
            if status.get("vordle_url"):
                slinks.append("<a href=\"%s\">Võrdle muudatusi</a>" % xml_escape(status["vordle_url"]))
            if status.get("ajalugu_url"):
                slinks.append("<a href=\"%s\">Ajalugu</a>" % xml_escape(status["ajalugu_url"]))
            if slinks:
                links_row = "<p><strong>Lingid:</strong> %s</p>" % " · ".join(slinks)

        body = "<p>%s</p><ul>%s</ul>" % (lead, "".join(rows))
        if links_row:
            body += "<hr>%s" % links_row

        lines += [
            "    <item>",
            "      <title>%s</title>" % xml_escape(title),
            "      <link>%s</link>" % xml_escape(it.get("snapshot_parast_url") or ""),
            "      <guid isPermaLink=\"false\">%s</guid>" % xml_escape(it.get("id") or ""),
            "      <pubDate>%s</pubDate>" % rfc822(dt),
            # NB! HTML tuleb mähkida CDATA-sse: toored <p>/<a>-sildid oleksid
            # XML-i seisukohalt description'i ALAM-elemendid, mille tulemusel
            # liidab RSS-lugeja teksti üheks pidevaks joruks (vt. vigane feed).
            "      <description><![CDATA[%s]]></description>" % body,
            # content:encoded pakub sama täis-HTML-i lugejatele, mis eelistavad
            # seda kirjet description'i asemel (nt Feedly, Inoreader, Reeder).
            "      <content:encoded><![CDATA[%s]]></content:encoded>" % body,
            "    </item>",
        ]
    lines += [
        "  </channel>",
        "</rss>",
        "",
    ]
    return "\n".join(lines)


# -----------------------------------------------------------------------------
# Ühe lehe analüüs (allalaadimine + sõrmejäljestamine)
# -----------------------------------------------------------------------------
def analyze_entry(entry: dict, baseline: dict, previous: dict, args, limiter) -> tuple[dict | None, dict | None, str | None]:
    """Laeb ja sõrmejäljestab ühe lehe praeguse (ja vajadusel eelmise) seisu.

    Tagastab (cur, prev, prev_ts):
      - `cur=None` – praegust ei saanud (allalaadimine/lugemine ebaõnnestus);
      - `prev=None` – võrdlusbaasi pole (uus leht või CDX-st eelmist ei leidnud).

    Pretsedents eelmise seisu valikul on sama mis varasemas järjestikuses
    loogikas: 1) baseline, 2) kohalik eelmise päeva kaust, 3) Waybacki CDX.
    """
    key = entry["final_url"]
    local = bool(entry.get("file"))
    try:
        # Praegune hetktõmmis.
        if local:
            try:
                with open(entry["file"], "rb") as fh:
                    raw = fh.read()
            except Exception as e:
                sys.stderr.write("  ! faili lugemine ebaõnnestus: %s (%s)\n" % (entry["file"], e))
                return None, None, ""
        else:
            data = download_snapshot(entry["ava_url"], args.timeout, args.delay, limiter)
            if data is None:
                return None, None, ""
            raw = data
        cur = fingerprint(raw, entry.get("file") or entry["nimetus"], "local" if local else "wayback")

        # Eelmine hetktõmmis.
        prev = baseline.get(key)
        prev_ts = None
        if prev is not None:
            prev = dict(prev)
            prev_ts = prev.get("wayback_ts") or ""
        elif local and key in previous:
            p = previous[key]
            try:
                with open(p["file"], "rb") as fh:
                    praw = fh.read()
            except Exception:
                praw = None
            if praw is not None:
                prev = {
                    "wayback_ts": p["wayback_ts"],
                    "iso": ts_to_iso(p["wayback_ts"]),
                    **fingerprint(praw, p["file"], "local-previous"),
                }
                prev_ts = p["wayback_ts"]
        elif not local:
            # Esimene jooks: otsi Waybackist kõige värskem varasem õnnestunud hetktõmmis.
            cdx = cdx_previous(key, entry["wayback_ts"], args.timeout, args.delay, limiter)
            if cdx is not None:
                pts, poriginal = cdx
                praw = download_snapshot(wayback_snapshot_url(pts, poriginal), args.timeout, args.delay, limiter)
                if praw is not None:
                    prev = {
                        "wayback_ts": pts,
                        "iso": ts_to_iso(pts),
                        "original": poriginal,
                        **fingerprint(praw, "%s_%s" % (entry["nimetus"], pts), "wayback-prev"),
                    }
                    prev_ts = pts
        return cur, prev, prev_ts
    except Exception as e:  # turvavõrk: üks vigane leht ei tohi jooksu peatada
        sys.stderr.write("  ! viga lehel %s: %s\n" % (key, e))
        return None, None, ""


# -----------------------------------------------------------------------------
# Pealoogika
# -----------------------------------------------------------------------------
def main() -> int:
    ap = argparse.ArgumentParser(description="Tuvasta isikkooseisu muutused Waybacki hetktõmmistelt.")
    ap.add_argument("--snapshots-csv", default="exports/snapshots.csv")
    ap.add_argument("--baseline", default="state/roster-baseline.tsv")
    ap.add_argument("--cdx-cache", default="state/roster-cdx-cache.tsv",
                    help="CDX tulemuste vahemälu (ainult URL-id + ajatemplid)")
    ap.add_argument("--changelog", default="ISIKKOOSEIS-MUUDATUSED.md")
    ap.add_argument("--json", default="exports/roster-muudatused.json")
    ap.add_argument("--rss", default="exports/roster-muudatused.xml")
    ap.add_argument("--category", default=DEFAULT_CATEGORY)
    ap.add_argument("--workers", type=int, default=1,
                    help="paralleelsete allalaadimiste arv (1 = järjestikune; vaikimisi 1). "
                         "NB! paralleelsus on Waybacki soft-bani peamine põhjus.")
    ap.add_argument("--delay", type=float, default=4.0,
                    help="minimaalne paus sekundites kahe Waybacki päringu vahel "
                         "(globaalne piiraja; vaikimisi 4 s ≈ 15 päringut/min)")
    ap.add_argument("--timeout", type=int, default=20,
                    help="ühe võrgupäringu timeout sekundites (vaikimisi 20)")
    ap.add_argument("--max-runtime", type=int, default=1500,
                    help="pehme koguajapiirang sekundites; selle saabudes lõpetab "
                         "skript graatsiliselt ja salvestab osalised tulemused "
                         "(vaikimisi 1500; 0 = piiranguta)")
    ap.add_argument("--checkpoint-interval", type=int, default=25,
                    help="mitme töödeldud lehe järel salvestada baas/ajalugu kettale "
                         "(vaikimisi 25)")
    ap.add_argument("--limit", type=int, default=0, help="max lehtede arv (0 = kõik)")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--no-default-ignore", action="store_true",
                    help="ära ignoreeri vaikimisi domeene (nt eesti.ee)")
    ap.add_argument("--include-media", action="store_true",
                    help="kaasa ka meediaväljaanded (vaikimisi jäetakse need isikkooseisu tuvastusest välja)")
    ap.add_argument("--local-current", default=None, help="kohalik praeguse päeva HTML-kaust (test)")
    ap.add_argument("--local-previous", default=None, help="kohalik eelmise päeva HTML-kaust (test)")
    args = ap.parse_args()

    repo = os.environ.get("GITHUB_REPOSITORY", "accessone67/eesti-veebiarhiveerija")
    ref = os.environ.get("GITHUB_REF_NAME", "main")
    if os.environ.get("GITHUB_REPOSITORY"):
        feed_base = "https://raw.githubusercontent.com/%s/%s" % (repo, ref)
    else:
        feed_base = ""
    feed_url = (feed_base + "/exports/roster-muudatused.xml") if feed_base else args.rss
    repo_url = "https://github.com/%s" % repo

    baseline = load_baseline(args.baseline)
    history = load_history(args.json)
    existing_ids = {it.get("id") for it in history.get("items", []) if it.get("id")}
    new_items: list[dict] = []

    # CDX vahemälu (ainult URL-id + ajatemplid) laetakse jooksu alguses.
    global _CDX_CACHE
    _CDX_CACHE = load_cdx_cache(args.cdx_cache)

    # 1) Sisend: tootmisrežiim (CSV + Wayback) või kohalik testimisrežiim.
    if args.local_current:
        current, previous = read_local_entries(
            args.local_current, args.local_previous, args.snapshots_csv)
    else:
        current = read_snapshot_entries(
            args.snapshots_csv, args.category,
            skip_ignored=not args.no_default_ignore,
            skip_media=not args.include_media)
        previous = {}

    total_watched = len(current)

    if args.limit > 0:
        current = current[:args.limit]
        total_watched = len(current)

    # 1b) Jätkamine eelmisest jooksust (resume): lehed, mille praegune
    #     hetktõmmis (wayback_ts) on juba baasis, on selles ööpäevatsüklis juba
    #     kontrollitud – neid ei laadi uuesti alla. See muudab tuvastuse
    #     idempotentseks ja laseb kolme ööpäevase jooksu peale kogu nimekirja
    #     lõpuni läbi töötada ka siis, kui üks jooks ajapiirangusse jääb.
    #
    #     Lisaks jäetakse vahele lehed, millel on juba TÄNA (UTC kalendripäev)
    #     üks edukas kontroll tehtud (baseline'i `viimane_kontroll_iso`) – sama
    #     kalendripäeva ankur nagu archive.sh arhiveerimistsüklis. Iga leht saab
    #     ööpäevas ühe eduka kontrolli ja juba tehtud lehti uuesti alla ei laeta.
    already_done = 0
    if not args.local_current:
        todo = []
        today_utc = datetime.now(timezone.utc).strftime("%Y-%m-%d")
        for entry in current:
            if _skip_if_checked_today(baseline.get(entry["final_url"]),
                                      entry.get("wayback_ts") or "", today_utc):
                already_done += 1
                continue
            todo.append(entry)
        current = todo

    if not current:
        if already_done:
            print("Kõik lehed on selles tsüklis juba kontrollitud (%d) – uut tööd pole." % already_done)
        else:
            print("Pole ühtegi võrreldavat lehte – lõpetan.")
        return 0

    # 2) Laadi alla ja sõrmejäljesta lehed ning töötle tulemusi INKREMENTAALSELT.
    #    Võrgupäringuid piirab globaalne RateLimiter, nii et --workers kiirendab,
    #    aga Wayback Machine'i ei uputata. Tulemusi salvestatakse kettale jooksvalt
    #    (checkpoint) ning SIGTERM/SIGINT või --max-runtime korral lõpetatakse
    #    graatsiliselt, et senine töö ei läheks timeouti tõttu kaotsi.
    limiter = RateLimiter(args.delay) if not args.local_current else None

    # Ajaeelarve + signaalid: graatsiline seiskamine osaliste tulemuste säilitamisega.
    stop_event = threading.Event()
    deadline = time.monotonic() + args.max_runtime if args.max_runtime > 0 else None

    def should_stop() -> bool:
        return stop_event.is_set() or (deadline is not None and time.monotonic() >= deadline)

    def _signal_handler(signum: int, frame) -> None:
        if not stop_event.is_set():
            sys.stderr.write("  ! Katkestatud signaaliga (%d) – salvestan osalised tulemused.\n" % signum)
        stop_event.set()

    if threading.current_thread() is threading.main_thread():
        for sig in (signal.SIGTERM, signal.SIGINT):
            try:
                signal.signal(sig, _signal_handler)
            except (ValueError, OSError):
                pass

    def checkpoint() -> None:
        """Salvesta senine baas/ajalugu kettale (aatomiliselt)."""
        if args.dry_run:
            return
        try:
            save_baseline(args.baseline, baseline)
        except Exception:
            pass
        try:
            save_history(args.json, history)
        except Exception:
            pass

    def apply_result(entry: dict, cur: dict | None, prev: dict | None, prev_ts: str | None) -> tuple[bool, bool]:
        """Võrdleb ühe lehe tulemust, uuendab baasi/ajalugu. Tagastab (muutus, vahele jäetud)."""
        key = entry["final_url"]
        if cur is None:
            return False, True

        if prev is None:
            # Võrdlusbaasi pole – loo baas, muutust ei emiteeri.
            baseline[key] = baseline_row(key, entry["wayback_ts"], cur)
            return False, False

        prev_ts = prev_ts or prev.get("wayback_ts") or ""
        same = (prev.get("koosseisu_sha") == cur["koosseisu_sha"]
                and prev.get("ametite_sha") == cur["ametite_sha"])

        if same:
            baseline[key] = baseline_row(key, entry["wayback_ts"], cur)
            return False, False

        # Tühi/katkine praegune snapshot: ära kirjuta head baasi üle ega
        # emiteeri „kõik lahkusid" valemuutust. Kui ka eelmine oli tühi,
        # uuendame vaid ajatemplit (et baas ei vananeks asjata).
        if cur["meetod"] == "puudub" or int(cur["isikute_arv"] or 0) == 0:
            if not (int(prev.get("isikute_arv") or 0)):
                baseline[key] = baseline_row(key, entry["wayback_ts"], cur)
            return False, False

        muutus = classify(prev, cur)
        if muutus is None:
            # Nt väike leht, mida ei tohi diffta – uuenda baas, aga ära emiteeri.
            baseline[key] = baseline_row(key, entry["wayback_ts"], cur)
            return False, False

        # Suunaarvud (lisandus/lahkus/ametikohamuutus) – ainult agregaatarvud,
        # mitte nimed ega ametikohad. Arvutatakse mälus kahe nimekirja vahena.
        lisandus = lahkus = amk = None
        if muutus != "KAHTLANE":
            if "names" in prev:
                lisandus, lahkus, amk = diff_counts(prev, cur)
            elif not args.local_current and prev_ts:
                # prev tuli baseline'ist (räsid + ajatempel, nimekirja pole):
                # lae eelmine hetktõmmis uuesti, et suunaarvud arvutada.
                praw = download_snapshot(
                    wayback_snapshot_url(prev_ts, prev.get("original") or key),
                    args.timeout, args.delay, limiter)
                if praw is not None:
                    prev_full = fingerprint(
                        praw, "%s_%s" % (entry["nimetus"], prev_ts), "wayback-prev")
                    lisandus, lahkus, amk = diff_counts(prev_full, cur)

        status = "kahtlane" if muutus == "KAHTLANE" else "muutus"
        record = {
            "id": change_id(key, entry["wayback_ts"], muutus),
            "avastatud_utc": utc_now(),
            "staatus": status,
            "muutus": muutus,
            "asutus": entry["nimetus"],
            "nimetus": entry["nimetus"],
            "url": entry["url"],
            "final_url": key,
            "isikuid_enne": int(prev.get("isikute_arv") or 0),
            "isikuid_parast": int(cur["isikute_arv"] or 0),
            "lisandus": lisandus,
            "lahkus": lahkus,
            "ametikoht_muutus": amk,
            "meetod": cur["meetod"],
            "snapshot_enne_ts": prev_ts,
            "snapshot_enne_iso": ts_to_iso(prev_ts) if prev_ts else "",
            "snapshot_enne_url": wayback_snapshot_url(prev_ts, prev.get("original") or key) if prev_ts else "",
            "snapshot_parast_ts": entry["wayback_ts"],
            "snapshot_parast_iso": ts_to_iso(entry["wayback_ts"]),
            "snapshot_parast_url": wayback_snapshot_url(entry["wayback_ts"], key),
            "koosseisu_sha_enne": prev.get("koosseisu_sha", ""),
            "koosseisu_sha_parast": cur["koosseisu_sha"],
            "ametite_sha_enne": prev.get("ametite_sha", ""),
            "ametite_sha_parast": cur["ametite_sha"],
        }

        if muutus == "KAHTLANE":
            # Parseritõrge kahtlus – baasi EI uuendata, et järgmine jooks võrdleks
            # taas viimase hea seisu vastu. Hoiatus EI lähe kumulatiivsesse ajalukku
            # (see kasvaks igal jooksul lõputult, sest igal jooksul on uus snapshoti
            # ajatempel); alles jääb vaid viimane seis URL-i kohta.
            history.setdefault("hoiatused", {})[key] = record
            return False, True

        # Päris muutus: uuenda baas ja lisa kumulatiivsesse ajalukku.
        baseline[key] = baseline_row(key, entry["wayback_ts"], cur)
        if record["id"] not in existing_ids:
            new_items.append(record)
            existing_ids.add(record["id"])
            return True, False
        return False, False

    processed = 0
    changed = 0
    skipped = 0
    checkpoint_every = max(1, args.checkpoint_interval)
    checkpoint_interval_sec = 300.0  # ka aja järgi: iga 5 min, kui ridu vähe
    last_checkpoint = time.monotonic()

    if args.workers > 1 and not args.local_current:
        # Libiseva aknaga paralleeltöö: korraga lendu <= workers päringut, nii et
        # seiskamissignaal peatab uute tööde esitamise kohe.
        ex = ThreadPoolExecutor(max_workers=args.workers)
        try:
            pending: dict = {}
            idx_iter = iter(range(len(current)))
            for _ in range(min(args.workers, len(current))):
                i = next(idx_iter)
                pending[ex.submit(analyze_entry, current[i], baseline, previous, args, limiter)] = i

            while pending:
                if should_stop():
                    break
                done, _ = futures_wait(pending, timeout=1.0, return_when=FIRST_COMPLETED)
                for fut in done:
                    i = pending.pop(fut)
                    entry = current[i]
                    try:
                        cur, prev, prev_ts = fut.result()
                    except Exception as exc:  # turvavõrk lõime tasemel
                        sys.stderr.write("  ! töö lõpetas erindiga %s: %s\n" % (entry["final_url"], exc))
                        cur, prev, prev_ts = None, None, ""
                    if cur is not None:
                        print("  ✓ %s" % (entry.get("nimetus") or entry["final_url"]))
                    c, s = apply_result(entry, cur, prev, prev_ts)
                    if c:
                        changed += 1
                    if s:
                        skipped += 1
                    processed += 1
                    nxt = next(idx_iter, None)
                    if nxt is not None and not should_stop():
                        pending[ex.submit(analyze_entry, current[nxt], baseline, previous, args, limiter)] = nxt
                if processed and (processed % checkpoint_every == 0
                                  or time.monotonic() - last_checkpoint >= checkpoint_interval_sec):
                    checkpoint()
                    last_checkpoint = time.monotonic()
        finally:
            # Ära jää ootama järelejäänud töid: tühista järjekord. Lendu jäänud
            # lõimud lõpetavad taustal (nad ei puuduta baasi/ajalugu).
            ex.shutdown(wait=False, cancel_futures=True)
    else:
        for entry in current:
            if should_stop():
                break
            cur, prev, prev_ts = analyze_entry(entry, baseline, previous, args, limiter)
            if cur is not None:
                print("  ✓ %s" % (entry.get("nimetus") or entry["final_url"]))
            c, s = apply_result(entry, cur, prev, prev_ts)
            if c:
                changed += 1
            if s:
                skipped += 1
            processed += 1
            if processed % checkpoint_every == 0 or time.monotonic() - last_checkpoint >= checkpoint_interval_sec:
                checkpoint()
                last_checkpoint = time.monotonic()

    if should_stop() and processed < len(current):
        print("Ajapiirang/signaal – lõpetasin graatsiliselt (töödeldud %d/%d)." % (processed, len(current)))

    # 3a) Baseline'i prügikoristus: eemalda read, mille URL-i enam nimekirjades
    #     (master.txt/community.txt) ei ole. Ainult tootmisrežiimis – kohalikus
    #     testimisrežiimis võib baas sisaldada näidis-URL-e (example.invalid).
    if not args.local_current and os.path.exists(args.snapshots_csv):
        watched = read_all_watched_urls(args.snapshots_csv)
        # Kaitse: kui snapshots.csv on tühi/vigane, EI tohi kogu baasi kustutada.
        if watched:
            stale = [u for u in baseline if u not in watched]
            for u in stale:
                del baseline[u]
            if stale:
                print("Baseline'i prügikoristus: eemaldatud %d vananenud rida." % len(stale))
            # Sama koristus ka hoiatuskirjetele, et needki lõputult ei koguneks.
            h_stale = [u for u in history.get("hoiatused", {}) if u not in watched]
            for u in h_stale:
                history["hoiatused"].pop(u, None)
            if h_stale:
                print("Hoiatuskirjete prügikoristus: eemaldatud %d vananenud rida." % len(h_stale))

    # 3b) Kumulatiivne ajalugu: uued (uusimad ees) + vanad alles.
    history["items"] = new_items + history.get("items", [])[:]
    # Eemalda võimalikud täpsed duplikaadid id järgi.
    seen = set()
    deduped = []
    for it in history["items"]:
        if it.get("id") in seen:
            continue
        seen.add(it["id"])
        deduped.append(it)
    history["items"] = deduped
    history["title"] = "Eesti avaliku veebi arhiiv – isikkooseisu muudatused"
    history["description"] = ("Isikkooseisu muutuste logi. Ainult viited Wayback Machine'i "
                              "arhiveeritud koopiatele ja originaallehtedele – nimesid ei salvestata.")
    history["generated_at_utc"] = utc_now()

    # 4) Kirjuta väljundid.
    if args.dry_run:
        print("DRY-RUN: kirjutamine vahele jäetud.")
    else:
        save_baseline(args.baseline, baseline)
        save_history(args.json, history)
        save_cdx_cache(args.cdx_cache, _CDX_CACHE)
        _atomic_write_text(
            args.changelog,
            render_md(history, feed_url, tracked=total_watched, repo_url=repo_url))
        status_lookup = read_status_lookup(args.snapshots_csv)
        _atomic_write_text(
            args.rss,
            render_rss(history, feed_url, repo_url, status_lookup=status_lookup))

    print("Töödeldud lehti: %d | juba kontrollitud: %d | muutusi: %d | kahtlaseid/vahele jäetud: %d" % (
        processed, already_done, changed, skipped))
    print("Veatüübid: %s" % _failure_summary())

    # GitHub Actions'i step-summary nähtavuseks.
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        try:
            with open(summary, "a", encoding="utf-8") as fh:
                fh.write("## Isikkooseisu muutuste tuvastamine\n\n")
                fh.write("- Töödeldud lehti: %d\n" % processed)
                fh.write("- Juba kontrollitud (eelmistest jooksudest): %d\n" % already_done)
                fh.write("- Muutusi: %d\n" % changed)
                fh.write("- Kahtlaseid/vahele jäetud: %d\n" % skipped)
                fh.write("- Veatüübid: %s\n" % _failure_summary())
                muutused = [i for i in new_items if i.get("staatus") == "muutus"]
                if muutused:
                    fh.write("\n### Tuvastatud muutused\n\n")
                    for it in muutused:
                        fh.write("- **%s** – %s (%d → %d isikut) — [Wayback](%s) · [Originaal](%s)\n" % (
                            it["asutus"],
                            "koosseis muutus" if it["muutus"] == "koosseis" else "ametikohad muutusid",
                            it["isikuid_enne"], it["isikuid_parast"],
                            it["snapshot_parast_url"], it["final_url"]))
                fh.write("\n")
        except Exception:
            pass

    return 0


if __name__ == "__main__":
    # Turvavõrk: ootamatu erind ei tohi tervet jooksu vaikselt "roheliseks"
    # jätta. Trüki jälg + GitHub Actionsi annotatsioon, seejärel välju
    # nullist erineva koodiga – töövoos on tuvastusel continue-on-error, nii
    # commititakse juba (aatomiliselt) kirjutatud osalised tulemused ikkagi.
    try:
        raise SystemExit(main())
    except SystemExit:
        raise
    except Exception:
        traceback.print_exc()
        sys.stderr.write(
            "::error::detect_isikkooseis.py kukkus ootamatu veaga kokku – "
            "osalised tulemused commititakse, kui neid juba tekkis.\n")
        raise SystemExit(1)
