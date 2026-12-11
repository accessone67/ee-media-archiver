#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
roster_extract.py — isikkooseisu ekstraktor Wayback-snapshotide HTML-ist.

Kolm tasandit (kõik korraga, liit = union):
    A  struktuur  — lehe oma masinloetav plokk: data-employee-name (+ data-position-name)
    B  tabel      — <tr> read, kus on nimi + (e-post | telefon | amet)
    C  heuristika — tekstiread ±3 kontekstiga, tükeldatud nimede kokkuliitmine

Moodul on mõeldud peamiselt `detect_isikkooseis.py` kaudu kutsumiseks
(extract_html()), kuid säilitab ka käsurealiidese:

    python3 roster_extract.py --dir snapshots_html --out roster
    python3 roster_extract.py --dir snapshots_html --ainult 0082

NB! extract_html() tagastab ka `isikud` nimekirja (loetavad nimed/ametikohad).
Seda välja EI tohi giti salvestada – giti läheb ainult hash + arv + viide.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import hmac
import json
import os
import re
import unicodedata
from html.parser import HTMLParser

# ------------------------------------------------------------------ abifunktsioonid
BLOCK = {'br', 'p', 'div', 'li', 'tr', 'td', 'th', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6',
         'address', 'dt', 'dd', 'section', 'article', 'table'}
SKIP = {'script', 'style', 'noscript', 'svg', 'template'}


class _Text(HTMLParser):
    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.skip = 0
        self.cur: list[str] = []
        self.lines: list[str] = []

    def handle_starttag(self, tag, attrs):
        if tag in SKIP:
            self.skip += 1
        elif tag in BLOCK:
            self.flush()

    def handle_startendtag(self, tag, attrs):
        if tag in BLOCK:
            self.flush()

    def handle_endtag(self, tag):
        if tag in SKIP:
            self.skip = max(0, self.skip - 1)
        elif tag in BLOCK:
            self.flush()

    def handle_data(self, data):
        if self.skip:
            return
        data = ' '.join(data.split())
        if data:
            self.cur.append(data)

    def flush(self):
        v = ' '.join(self.cur).strip()
        if v:
            self.lines.append(v)
        self.cur = []


def text_lines(raw: str) -> list[str]:
    p = _Text()
    p.feed(raw)
    p.flush()
    return [ln for ln in p.lines if 0 < len(ln) < 300]


# nimi: lubab suurtähte ka nime sees (Mari-Liis, Randver-Sõer)
NAME = re.compile(r"\b[A-ZÕÄÖÜŠŽ][A-Za-zÕÄÖÜŠŽõäöüšž'\-]{1,24}"
                  r"(?:\s+[A-ZÕÄÖÜŠŽ][A-Za-zÕÄÖÜŠŽõäöüšž'\-]{1,24}){1,2}\b")
EMAIL = re.compile(r'[\w.+-]{1,64}@[\w-]{1,63}(?:\.[\w-]{1,63}){1,3}')
PHONE = re.compile(r'(?:\+372|\b)\s?\d{3,4}[\s-]?\d{3,5}\b|\b5\d{2}\s?\d{3}\b')
TITLE_KW = ('juht', 'direktor', 'nõunik', 'spetsialist', 'sekretär', 'referent', 'haldus',
            'raamatupidaja', 'jurist', 'insener', 'analüütik', 'konsultant', 'ülem',
            'koordinaator', 'assistent', 'toimetaja', 'ametnik', 'kantsler', 'osakond',
            'talitus', 'büroo', 'esimees', 'liige', 'volinik', 'arhivaar', 'kuraator',
            'õpetaja', 'teadur', 'professor', 'dotsent', 'dekaan', 'pressiesindaja',
            'kommunikatsioon', 'vanem', 'meister', 'korraldaja', 'kohtunik', 'prokurör',
            'arst', 'õde', 'juhataja', 'rektor', 'kolledž', 'peadirektor', 'asekantsler',
            'nõunik', 'spetsialist', 'referent', 'inspektor', 'kontrolör', 'revisor')
ORG_KW = ('vallavalitsus', 'vallavolikogu', 'volikogu', 'ministeerium', 'amet',
          'inspektsioon', 'keskus', 'instituut', 'muuseum', 'kool', 'ülikool', 'akadeemia',
          'kohus', 'prokuratuur', 'kantselei', 'sihtasutus', 'agentuur', 'teenistus',
          'pank', 'swedbank', 'seb', 'lhv', 'koda', 'liit', 'selts', 'osakond', 'talitus',
          'büroo', 'valitsus', 'riik', 'eesti', 'osavald', 'linn', 'vald', 'fond',
          'kassa', 'haigla', 'kliinikum', 'raamatukogu', 'arhiiv', 'teater', 'ooper')
TITLE_STOP = {'eesti', 'vabariik'}


# --- nimede puhastus (kehtib tasanditele B ja C) -------------------------------
TITLES = {'prof', 'dr', 'rektor', 'prorektor', 'direktor', 'peadirektor', 'asedirektor',
          'juhataja', 'juht', 'vanem', 'kindral', 'kindralmajor', 'kindralleitnant',
          'kolonel', 'kolonelleitnant', 'leitnant', 'kapten', 'major', 'veebel',
          'ulemveebel', 'admiral', 'kommodoor', 'kantsler', 'asekantsler', 'nõunik',
          'spetsialist', 'sekretär', 'referent', 'inspektor', 'kontrolör', 'esimees',
          'aseesimees', 'liige', 'volinik', 'kohtunik', 'prokurör', 'arst', 'õde',
          'jurist', 'juhatus', 'juhatuse', 'järelevalve', 'pearaamatupidaja',
          'peaspetsialist', 'vanemspetsialist', 'insener', 'analüütik', 'konsultant',
          'assistent', 'koordinaator', 'toimetaja', 'kuraator', 'dekaan', 'professor',
          'dotsent', 'teadur', 'arhivaar', 'korraldaja', 'pressiesindaja',
          'personalijuht', 'projektijuht', 'kommunikatsioonijuht', 'osakonna', 'talituse'}
NONNAME = {'abi', 'loe', 'veel', 'eesti', 'valla', 'vald', 'linn', 'kodu', 'kaunis',
           'facebook', 'instagram', 'youtube', 'twitter', 'linkedin', 'jupiter',
           'sõnaveeb', 'kirjutustõlge', 'kaugtõlge', 'english', 'in', 'ja', 'ning', 'või',
           'kontakt', 'avaleht', 'uudised', 'sündmused', 'otsi', 'menüü', 'peamenüü',
           'sulge', 'ava', 'prindi', 'jaga', 'saada', 'nimi', 'epost', 'e-post', 'telefon',
           'aadress', 'amet', 'osakond', 'talitus', 'büroo', 'juhtkond', 'töötajad',
           'tööpakkumised', 'dokumendid', 'teenused', 'projektid', 'eelarve', 'hanked',
           'galerii', 'press', 'meedia', 'blogi', 'andmekaitse', 'juurdepääsetavus',
           'küpsised', 'sisukaart', 'kaart', 'otsing', 'vaata', 'rohkem', 'telli',
           'uudiskiri', 'arhiiv', 'registripidaja', 'raamatupidaja', 'haldus',
           'personalijuht', 'noortekogu', 'volikogu', 'vallavalitsus', 'ametikoht'}
_ONE = re.compile(r"^[A-ZÕÄÖÜŠŽ][A-Za-zÕÄÖÜŠŽõäöüšž'\-]{1,24}$")


_SUFFIX_TITLE = ('juht', 'juhataja', 'spetsialist', 'sekretär', 'referent', 'nõunik',
                 'insener', 'analüütik', 'koordinaator', 'assistent', 'prokurör',
                 'kohtunik', 'rektor', 'dekaan', 'professor', 'dotsent', 'teadur',
                 'raamatupidaja', 'palgaarvestaja', 'arst', 'õde', 'kontrolör',
                 'esimees', 'liige', 'volinik', 'arhivaar', 'kuraator', 'õpetaja')


def _is_title_token(tok: str) -> bool:
    low = tok.lower().strip('.,')
    if low in TITLES or low in NONNAME:
        return True
    return any(low.endswith(sfx) or low.startswith(sfx) for sfx in _SUFFIX_TITLE)


def clean_name(name: str) -> str | None:
    """Eemaldab ette liimunud ametinimetused ja lükkab tagasi mittemined."""
    toks = [t for t in nfc(name).split() if t]
    toks = [t for t in toks if not _is_title_token(t)]
    if not 2 <= len(toks) <= 3:
        return None
    if any(_is_title_token(t) for t in toks):
        return None
    if len({t.lower() for t in toks}) < len(toks):      # "Jupiter Jupiter"
        return None
    if not all(_ONE.match(t) for t in toks):
        return None
    if ''.join(toks).isupper():                          # "TULE KÜLLA", "VÕTA ÜHENDUST"
        return None
    if not any(c.islower() for c in ''.join(toks)):
        return None
    return ' '.join(toks)

HYPHENS = '\u2010\u2011\u2012\u2013\u2014\u2212'


def nfc(s: str) -> str:
    s = unicodedata.normalize('NFC', s)
    for h in HYPHENS:
        s = s.replace(h, '-')
    s = s.replace('\u00a0', ' ').replace('\u200b', '')
    s = re.sub(r'[\u00ad\u200b-\u200f]', '', s)
    return ' '.join(s.split())


def norm_name(s: str) -> str:
    """Võrdlusvõti: ilma kirjavahemärkideta, väiketäht, ühtne tühik."""
    s = nfc(s).lower()
    s = s.replace('-', ' ')
    s = re.sub(r"[.,;:()\"'“”„]", '', s)
    return ' '.join(s.split())


def is_title(s: str) -> bool:
    low = s.lower()
    return 2 < len(s) < 95 and any(k in low for k in TITLE_KW)


def looks_org(name: str) -> bool:
    low = name.lower()
    return any(k in low for k in ORG_KW)


def _roster_hmac_key() -> bytes | None:
    """HMAC-võti keskkonnamuutujast (valikuline; puudumisel tavaline SHA-256).

    Võtme kasutamine on soovituslik tugevdus (vt OIGUSLIK-ANALUUS.md p 8.4):
    see muudab isikkooseisu räsid ilma võtmeta raskemini taas-tuvastatavaks.
    Kui võti puudub, jääb käitumine varasemaga identseks (tagasiühilduv).
    """
    key = os.environ.get('ROSTER_HMAC_KEY', '').strip()
    return key.encode('utf-8') if key else None


def sha(obj) -> str:
    if isinstance(obj, (list, tuple)):
        obj = '\n'.join(sorted(obj))
    data = obj.encode('utf-8')
    key = _roster_hmac_key()
    if key:
        return hmac.new(key, data, hashlib.sha256).hexdigest()
    return hashlib.sha256(data).hexdigest()


# ------------------------------------------------------------------ tasand A: atribuudid
def tier_struct(raw: str) -> list[dict]:
    out, seen = [], set()
    # iga ploki piires otsime nime + ameti
    for blk in re.split(r'(?=<[a-z]+[^>]*\bdata-employee-name=)', raw)[1:]:
        blk = blk[:4000]                       # ploki lõik piisab
        nm = re.search(r'data-employee-name="([^"]{3,80})"', blk)
        if not nm:
            continue
        name = nfc(nm.group(1))
        if len(name) < 4 or name.lower() in {'ametikoht täitmata', 'ametikoht vakantne'}:
            continue
        am = re.search(r'data-position-name="([^"]{3,120})"', blk) or \
             re.search(r'vp-employee__office[^>]*>([^<]{2,120})<', blk) or \
             re.search(r'class="[^"]*position[^"]*"[^>]*>([^<]{2,120})<', blk)
        title = nfc(am.group(1)) if am else ''
        key = norm_name(name)
        if key and key not in seen:
            seen.add(key)
            out.append({'nimi': name, 'amet': title})
    return out


# ------------------------------------------------------------------ tasand A0: JSON
JSON_PAIR = re.compile(r'"name"\s*:\s*"([^"]{3,60})"\s*,\s*"(?:position|title|amet)"\s*:\s*"([^"]{0,120})"')


def tier_json(raw: str) -> list[dict]:
    """Kontaktid, mis on HTML-atribuudis JSON-ina (Vue/React props)."""
    out, seen = [], set()
    for m in JSON_PAIR.finditer(raw):
        name = nfc(m.group(1))
        key = norm_name(name)
        if len(key.split()) < 2 or key in seen:
            continue
        seen.add(key)
        out.append({'nimi': name, 'amet': nfc(m.group(2))})
    return out



# ------------------------------------------------------------------ tasand A2: kontaktiread
DESLUG_TITLES = {'kindralleitnant', 'kindralmajor', 'kindral', 'kolonel', 'kolonelleitnant',
                 'leitnant', 'kapten', 'major', 'veebel', 'ulemveebel', 'admiral',
                 'kommodoor', 'prof', 'dr', 'rektor', 'direktor'}


def _deslug(val: str) -> str:
    """'kindralleitnant-andrus-merilo' -> 'Andrus Merilo'."""
    parts = [p for p in re.split(r'[-_+]', val) if p]
    while parts and parts[0].lower() in DESLUG_TITLES:
        parts.pop(0)
    return ' '.join(p[:1].upper() + p[1:] for p in parts)


ROW_MARK = re.compile(r'data-name="|itemprop="name"|itemtype="[^"]*Person|class="[^"]*contact-name')


def tier_rows(raw: str) -> list[dict]:
    """Kontaktiread: <tr>/<div>, kus on data-name, schema.org Person või contact-name."""
    out, seen = [], set()
    for m in ROW_MARK.finditer(raw):
        lo = raw.rfind('<tr', 0, m.start())
        hi = raw.find('</tr>', m.end())
        if lo < 0 or hi < 0 or hi - lo > 12000:
            div = raw.rfind('<div class="', 0, m.start())
            hi2 = raw.find('</div>', m.end()) if div >= 0 else -1
            if div < 0 or hi2 < 0:
                continue
            blk = raw[div:hi2]
        else:
            blk = raw[lo:hi]
        name = ''
        dn = re.search(r'data-name="([^"]{3,80})"', blk)
        if dn:
            val = dn.group(1)
            name = _deslug(val) if ('-' in val and ' ' not in val) else nfc(val)
        if not name:
            cn = re.search(r'class="[^"]*contact-name[^"]*"[^>]*>\s*(?:<a[^>]*>)?\s*([^<]{3,60})<', blk)
            if cn:
                name = nfc(cn.group(1))
        if not name:
            it = re.search(r'itemprop="name"[^>]*>\s*(?:<[^>]+>\s*)*([^<]{3,60})<', blk)
            if it:
                name = nfc(it.group(1))
        cleaned = clean_name(name) if name else None
        if not cleaned:
            continue
        name = cleaned
        title = ''
        for pat in (r'data-job="([^"]{2,120})"', r'class="[^"]*contact-occup[^"]*"[^>]*>\s*([^<]{2,120})<',
                    r'class="[^"]*position[^"]*"[^>]*>([^<]{2,120})<', r'itemprop="jobTitle"[^>]*>\s*([^<]{2,120})<'):
            t = re.search(pat, blk)
            if t:
                title = nfc(t.group(1))
                break
        key = norm_name(name)
        if key and key not in seen:
            seen.add(key)
            out.append({'nimi': name, 'amet': title})
    return out



# ------------------------------------------------------------------ tasand A3: kontaktikaardid
CARD_MARK = re.compile(r'class="[^"]*(?:contact-card|person-card|employee-card|team-member|staff-card)[^"]*"', re.I)


def tier_cards(raw: str) -> list[dict]:
    """Kaardipõhine kontaktplokk: pealkiri (h2-h4/strong) = nimi, kõrval = amet."""
    out, seen = [], set()
    for m in CARD_MARK.finditer(raw):
        blk = raw[m.start():m.start() + 2500]
        name = ''
        for pat in (r'<h[2-4][^>]*>\s*([^<]{3,60})\s*<',
                    r'<strong[^>]*>\s*([^<]{3,60})\s*<',
                    r'<b[^>]*>\s*([^<]{3,60})\s*<'):
            h = re.search(pat, blk)
            if h:
                c = clean_name(nfc(h.group(1)))
                if c:
                    name = c
                    break
        if not name:
            continue
        title = ''
        t = re.search(r'class="[^"]*(?:text-gray-600|position|amet|occupation)[^"]*"[^>]*>\s*([^<]{2,120})<', blk)
        if t:
            title = nfc(t.group(1))
        key = norm_name(name)
        if key and key not in seen:
            seen.add(key)
            out.append({'nimi': name, 'amet': title})
    return out



# ------------------------------------------------------------------ tasand D: e-posti ankrud
def tier_email_anchor(lines: list[str]) -> list[dict]:
    """Nimi tuletatakse e-posti lähedusest: eesnimi.perekonnanimi@domeen."""
    out, seen = [], set()
    for i, line in enumerate(lines):
        for em in EMAIL.finditer(line):
            loc = re.sub(r'[._+-]', ' ', em.group(0).split('@')[0].lower())
            parts = [x for x in loc.split() if len(x) > 2]
            if len(parts) < 2:
                continue
            window = ' '.join(lines[max(0, i - 2):i + 2])
            for m in NAME.finditer(window):
                c = clean_name(m.group(0))
                if not c:
                    continue
                toks = [t.lower() for t in c.split()]
                if sum(1 for t in toks if t in parts) < 2:
                    continue
                key = norm_name(c)
                if key not in seen:
                    seen.add(key)
                    out.append({'nimi': c, 'amet': ''})
    return out


# ------------------------------------------------------------------ tasand B: tabeliread
def tier_table(raw: str) -> list[dict]:
    """Tabeliread: kõik nimed rea sees (ühes reas võib olla mitu inimest)."""
    out, seen = [], set()
    pos = 0
    while True:
        i = raw.find('<tr', pos)
        if i < 0:
            break
        j = raw.find('</tr>', i)
        if j < 0:
            break
        row = raw[i:j]
        pos = j + 5
        if len(row) > 20000:
            continue
        title = ''
        names: list[str] = []
        emails: list[str] = []
        phones: list[str] = []
        for cell in re.split(r'</t[dh]>', row):
            plain = nfc(re.sub(r'<[^>]+>', ' ', cell))
            if not title and is_title(plain):
                title = plain[:120]
            for m in NAME.finditer(plain):
                if looks_org(m.group(0)):
                    continue
                c = clean_name(m.group(0))
                if c:
                    names.append(c)
            e = EMAIL.search(cell) or EMAIL.search(plain)
            if e:
                emails.append(e.group(0))
            ph = PHONE.search(plain)
            if ph:
                phones.append(ph.group(0))
        for nm in names:
            key = norm_name(nm)
            if key in seen:
                continue
            seen.add(key)
            out.append({'nimi': nm, 'amet': title,
                        'epost': emails[0] if emails else '',
                        'telefon': phones[0] if phones else ''})
    return out


# ------------------------------------------------------------------ tasand C: heuristika
def tier_heuristic(lines: list[str]) -> list[dict]:
    out, seen = [], set()
    n = len(lines)

    def push(name: str, title: str = '') -> None:
        cleaned = clean_name(nfc(name).strip(' -,'))
        if not cleaned or looks_org(cleaned):
            return
        key = norm_name(cleaned)
        if len(key.split()) < 2 or key in seen:
            return
        seen.add(key)
        out.append({'nimi': cleaned, 'amet': nfc(title)})

    flags = [bool(EMAIL.search(ln) or PHONE.search(ln) or is_title(ln)) for ln in lines]

    i = 0
    while i < n:
        # C1: tükeldatud nimi — "Katrin" / "Koronen" / "konsultant"
        if i + 1 < n:
            a, b = lines[i].strip(), lines[i + 1].strip()
            if (re.fullmatch(r"[A-ZÕÄÖÜŠŽ][A-Za-zÕÄÖÜŠŽõäöüšž'\-]{2,20}", a)
                    and re.fullmatch(r"[A-ZÕÄÖÜŠŽ][A-Za-zÕÄÖÜŠŽõäöüšž'\-]{2,25}", b)):
                nxt = lines[i + 2].strip() if i + 2 < n else ''
                if is_title(nxt) or '@' in nxt or PHONE.search(nxt):
                    push(f'{a} {b}', nxt if is_title(nxt) else '')
                    i += 2
                    continue
        # C2: klassikaline rida, kus nimi + amet/kontakt
        line = lines[i]
        if NAME.search(line) and any(flags[max(0, i - 3):i + 4]):
            for m in NAME.finditer(line):
                title = nfc(line) if is_title(line) else ''
                push(m.group(0), title[:120])
        i += 1
    return out


# ------------------------------------------------------------------ lehe töötlus
def slugify(fname: str) -> tuple[str, str, str]:
    m = re.match(r'^(\d+)_(.+?)_(\d{14})_[0-9a-f]+\.html$', fname)
    if not m:
        return re.sub(r'\W+', '_', fname.lower()), fname, ''
    nr, org, ts = m.groups()
    fold = unicodedata.normalize('NFKD', org)
    fold = ''.join(c for c in fold if not unicodedata.combining(c))
    slug = f'{nr}_{re.sub(r"[^a-z0-9]+", "_", fold.lower()).strip("_")}'
    iso = f'{ts[0:4]}-{ts[4:6]}-{ts[6:8]}T{ts[8:10]}:{ts[10:12]}:{ts[12:14]}Z'
    return slug, org.replace('_', ' '), iso


def extract_html(raw: str, fname: str, allikas: str = '') -> dict:
    """Ekstraktib isikkooseisu sõrmejälje toorest HTML-stringist.

    `fname` on vaid nimekujunduse/slug'ide jaoks – sisu loeb, mitte faili nimi.
    NB! Tagastatav `isikud` nimekiri sisaldab loetavaid nimesid ja ametikohti –
    seda EI tohi giti salvestada; giti läheb ainult hash + arv + viide.
    """
    slug, asutus, snapshot = slugify(fname)

    def merge(*lists):
        out, seen = [], set()
        for lst in lists:
            for p in lst:
                k = norm_name(p['nimi'])
                if k and k not in seen:
                    seen.add(k)
                    out.append(p)
        return out

    # kõik tasandid korraga, liit (union) — max recall, sama toru igal päeval
    a = merge(tier_struct(raw), tier_json(raw), tier_rows(raw), tier_cards(raw))
    b = tier_table(raw)
    lines_all = text_lines(raw)
    c = merge(tier_heuristic(lines_all), tier_email_anchor(lines_all))
    persons = merge(a, b, c)
    method = 'struktuur' if a else ('tabel' if b else ('heuristika' if c else 'puudub'))

    names = [p['nimi'] for p in persons]
    return {
        'slug': slug,
        'asutus': asutus,
        'fail': fname,
        'snapshot': snapshot,
        'allikas': allikas,
        'meetod': method,
        'isikute_arv': len(persons),
        'koosseisu_sha': sha([norm_name(x) for x in names]) if names else '',
        'ametite_sha': sha([norm_name(p['nimi']) + '|' + norm_name(p['amet']) for p in persons]) if persons else '',
        'isikud': persons,
    }


def extract(path: str, allikas: str = '') -> dict:
    fname = os.path.basename(path)
    with open(path, encoding='utf-8', errors='ignore') as fh:
        raw = fh.read()
    return extract_html(raw, fname, allikas)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument('--dir', default='snapshots_html')
    ap.add_argument('--out', default='roster')
    ap.add_argument('--ainult', default=None, help='ainult see failinime algus (nt 0082)')
    args = ap.parse_args()

    os.makedirs(args.out, exist_ok=True)
    files = sorted(f for f in os.listdir(args.dir) if f.endswith('.html'))
    if args.ainult:
        files = [f for f in files if f.startswith(args.ainult)]

    rows = []
    with open(os.path.join(args.out, 'roster_all.jsonl'), 'w', encoding='utf-8') as jl:
        for f in files:
            r = extract(os.path.join(args.dir, f), os.path.basename(os.path.normpath(args.dir)))
            rows.append(r)
            with open(os.path.join(args.out, r['slug'] + '.json'), 'w', encoding='utf-8') as fh:
                json.dump(r, fh, ensure_ascii=False, indent=1)
            jl.write(json.dumps({k: v for k, v in r.items() if k != 'isikud'}, ensure_ascii=False) + '\n')

    with open(os.path.join(args.out, 'roster_index.csv'), 'w', newline='', encoding='utf-8') as fh:
        w = csv.writer(fh)
        w.writerow(['slug', 'asutus', 'fail', 'snapshot', 'allikas', 'meetod', 'isikute_arv',
                    'koosseisu_sha', 'ametite_sha'])
        for r in rows:
            w.writerow([r['slug'], r['asutus'], r['fail'], r['snapshot'], r['allikas'], r['meetod'],
                        r['isikute_arv'], r['koosseisu_sha'], r['ametite_sha']])

    by: dict[str, list[int]] = {}
    for r in rows:
        by.setdefault(r['meetod'], []).append(r['isikute_arv'])
    print(f'lehti: {len(rows)}  isikuid kokku: {sum(r["isikute_arv"] for r in rows)}')
    for k in ('struktuur', 'tabel', 'heuristika', 'puudub'):
        v = by.get(k, [])
        print(f'  {k:11s} {len(v):4d} lehte, isikuid {sum(v):6d}')
    noll = [r for r in rows if r['isikute_arv'] == 0]
    print(f'  0 isikut: {len(noll)} lehte')
    for r in noll:
        print('     ', r['fail'][:66])
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
