# Panustamine

Aitäh, et soovid projekti panustada! Projekt arhiveerib Eesti veebiväljaandeid
ja avaliku sektori kontaktlehti Internet Archive'i Wayback Machine'i ning
jookseb täisautomaatselt GitHub Actions'is. Panustada saab kahel viisil:
lihtsalt veebivormi kaudu või Git'i ja pull request'iga.

## 1. Lihtne viis (ilma Gitita)

Kui soovid lihtsalt uut lehte soovitada, ei ole Gitit ega tehnilisi oskusi vaja:

👉 **[Lisa uus veebileht](https://github.com/accessone67/eesti-veebiarhiveerija/issues/new?template=lisa-url.yml)**

Täida vorm (veebiaadress, asutuse või väljaande nimi, valdkond ja lühike
põhjendus). Vorm loob GitHubi teate (`issue`), mille ülevaataja vaatab üle ja
lisab sobiva lehe arhiivi. Lähemad valikukriteeriumid on kirjas käsiraamatu
lehel [Kogukonna panus](wiki/Kogukonna-panus.md).

## 2. Arendajatele (Pull Request)

Tehnilise panuse tegemiseks tee repositooriumist **fork**, muuda soovitud faile
ja esita **pull request** (PR). Sagedasim panus on uute linkide lisamine faili
**`community.txt`** – iga link omaette reale:

```txt
https://naide.ee/mingi-leht
```

### Valikuline inimloetav nimetus

Soovi korral lisa URL-i järele tühik, siis `#` ja asutuse nimi – seda kuvatakse
arhiivi aruandes ja Exceli tabelis:

```txt
https://www.riigikohus.ee/et/kontaktid # Riigikohus
```

`#` algusega read on kommentaarid ja neid ignoreeritakse.

## Reeglid nimekirjadele

- Kasuta täisaadressi koos `https://` eesliitega (URL-i osa ei tohi sisaldada
  tühikuid).
- `#` algusega read ja tühjad read jäetakse vahele.
- `master.txt` struktuur on kolmetasandiline: põhikategooriad
  (`# ===== Pealkiri =====`), koondgrupid (`# === Pealkiri ===`) ja nende sees
  alarühmapealkirjad (`# Alarühm`); `STATUS.md` kuvab lingid koondgruppide ja
  alarühmade kaupa samas järjekorras nagu failis.
- Duplikaadid eemaldatakse automaatselt – `master.txt` on `community.txt`
  suhtes prioriteetne (esimene kirje jääb alles).
- `community.txt` võib sisaldada kuni **500** aktiivset URL-i.
- Katkised lingid ei eemalda keegi käsitsi: need kommenteeritakse automaatselt
  välja pärast **6** kordset ebaõnnestumist (ligikaudu 6 päeva) ja neid
  proovitakse hiljem automaatselt uuesti.

## Õiguslik raamistik uute linkide lisamisel

Arhiivi sobivad üksnes **avalikult, ilma sisselogimiseta kättesaadavad** lehed,
millel on selge avalik huvi (avaliku sektori kontakt-/infolehed, meedia,
avalikud registrid). See tagab, et projekti tegevus jääb Avaliku teabe seaduse
(AvTS) piiresse. Täpsemalt:

- projekti tegevuse õiguslik alus: [`OIGUSLIK-ANALUUS.md`](OIGUSLIK-ANALUUS.md);
- valikukriteeriumid: käsiraamatu leht [Kogukonna panus](wiki/Kogukonna-panus.md).

## Kuidas muudatust kontrollida

Enne PR-i esitamist kontrolli oma muudatus lokaalselt:

```bash
# 1. Duplikaatide kontroll (ei muuda faile; väljub koodiga 1, kui leidub duplikaate)
bash dedupe.sh --check

# 2. Lint (käivitab ka CI-s – .github/workflows/lint.yml)
bash -n archive.sh dedupe.sh mirror_archive_today.sh verify_autorsus.sh
shellcheck --severity=warning archive.sh dedupe.sh mirror_archive_today.sh verify_autorsus.sh
ruff check --select E4,E7,E9,F detect_isikkooseis.py roster_extract.py coverage_report.py
mypy --ignore-missing-imports --follow-imports=skip detect_isikkooseis.py roster_extract.py coverage_report.py

# 3. Ühiktestid (archive.sh, detect_isikkooseis, roster_extract, coverage_report, site JS, dedupe)
python3 -m unittest discover -s tests

# 4. Katvus (valikuline)
python3 -m coverage run --source=detect_isikkooseis,roster_extract,coverage_report -m unittest discover -s tests
python3 -m coverage report -m
```

CI töövoog [`lint.yml`](.github/workflows/lint.yml) kontrollib iga PR-i korral:

- Bashi süntaksit (`bash -n`) ja ShellChecki (`--severity=warning`) kõigi
  nelja skripti kohta (`archive.sh`, `dedupe.sh`, `mirror_archive_today.sh`,
  `verify_autorsus.sh`),
- Pythoni süntaksit (`python3 -m py_compile`) kolme skripti kohta
  (`detect_isikkooseis.py`, `roster_extract.py`, `coverage_report.py`),
- Pythoni linterit **`ruff`** (reeglid E4/E7/E9 + F) ja tüübikontrolli **`mypy`**,
- ajakava ühtsust: `archive-snapshot.yml` cron peab kattuma `archive.sh`
  väärtustega `SCHEDULE_MINUTE_UTC` / `SCHEDULE_HOURS_UTC` (ja minut ei tohi olla
  `0`, sest siis jätab GitHub ajastatud jooksud kõrge koormuse tõttu vahele),
  ning järelevalvetöövoo `schedule-watchdog.yml` olemasolu,
- kõigi `.github/**/*.yml` failide YAML-i kehtivust,
- nimekirjade (`master.txt`, `community.txt`) vormingut: CRLF-i puudumine,
  `https://` eesliide, ohtlike märkide puudumine ja `community.txt` 500 reegel,
- kohustuslike `wiki/*.md` lehtede olemasolu ja Wiki-lingireegleid,
- duplikaate (`bash dedupe.sh --check`),
- suitsutesti (`archive.sh` kuivkäivitus + ekspordifailide kontroll).

CI töövoog [`test.yml`](.github/workflows/test.yml) jooksutab 164 ühiktesti ning
mõõdab seejärel katvust (`coverage.py`).

## Käsiraamatu (Wiki) muutmine

Käsiraamat asub kaustas **`wiki/`** ja sünkroonitakse automaatselt
GitHub Wiki-sse (töövoog `wiki-sync.yml`). Wiki-lehtede muutmisel:

- siselingid Wiki lehtedele kirjuta **ilma `.md` laiendita** (nt
  `[Avaleht](Home)`),
- ära kasuta suhtelisi `../` linke põhirepositooriumi failidele – kasuta
  täis-URL-e (`https://github.com/.../blob/main/...`).

## Aruandlus

Iga jooksu järel uuenevad **`STATUS.md`**, **`ISIKKOOSEIS-MUUDATUSED.md`** ning
`state/` ja `exports/` kataloogid. Need on automaatselt genereeritud failid –
ära muuda neid käsitsi, sest järgmine arhiveerimisjooks kirjutab need üle.
