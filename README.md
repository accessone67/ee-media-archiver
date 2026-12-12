# Eesti veebiarhiveerija

[![Wayback arhiveerimine](https://github.com/accessone67/eesti-veebiarhiveerija/actions/workflows/archive-snapshot.yml/badge.svg)](https://github.com/accessone67/eesti-veebiarhiveerija/actions/workflows/archive-snapshot.yml)
[![Ajakava järelevalve](https://github.com/accessone67/eesti-veebiarhiveerija/actions/workflows/schedule-watchdog.yml/badge.svg)](https://github.com/accessone67/eesti-veebiarhiveerija/actions/workflows/schedule-watchdog.yml)
[![Lint ja kontroll](https://github.com/accessone67/eesti-veebiarhiveerija/actions/workflows/lint.yml/badge.svg)](https://github.com/accessone67/eesti-veebiarhiveerija/actions/workflows/lint.yml)
[![Testid](https://github.com/accessone67/eesti-veebiarhiveerija/actions/workflows/test.yml/badge.svg)](https://github.com/accessone67/eesti-veebiarhiveerija/actions/workflows/test.yml)
[![SonarQube kvaliteedivärav](https://sonarcloud.io/api/project_badges/measure?project=accessone67_eesti-veebiarhiveerija&metric=alert_status)](https://sonarcloud.io/summary/new_code?id=accessone67_eesti-veebiarhiveerija)

[![Arhiivi seis](https://img.shields.io/badge/arhiivi_seis-STATUS.md-informational)](STATUS.md)
[![Isikkooseisu muudatused](https://img.shields.io/badge/isikkooseisu_muudatused-ISIKKOOSEIS--MUUDATUSED.md-informational)](ISIKKOOSEIS-MUUDATUSED.md)
[![Ametlikud teavitused](https://img.shields.io/badge/ametlikud_teavitused-TEAVITUSED.md-informational)](TEAVITUSED.md)
[![Autorluse tõend](https://img.shields.io/badge/autorluse_tõend-AUTORLUS.md-informational)](AUTORLUS.md)
[![Veebivaade](https://img.shields.io/badge/veebivaade-GitHub_Pages-blue)](https://accessone67.github.io/eesti-veebiarhiveerija/)

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

**Eesti avaliku veebi automaatne arhiiv.** Projekt salvestab Eesti
meediaväljaannete ning avaliku sektori asutuste avalikult kättesaadavaid
kontakt- ja infolehti [Internet Archive'i Wayback Machine'i](https://web.archive.org/)
ning jätab igast lehest muutumatu, ajatembeldatud koopia. Kogu süsteem jookseb
täielikult **GitHub Actions'is** – eraldi serverit, kohalikku seadistust ega
käsitsi haldamist pole vaja.

> [!IMPORTANT]
> **Ametlikud teavitused asutustele.** Projekti seaduslikkuse läbipaistvuseks on
> projekti autor ametlikult teavitanud **Kaitsepolitseiametit** ja
> **Politsei- ja Piirivalveametit** projekti olemasolust ja toimimisest.
> Täielik ülevaade saadetud teavitustest: [**TEAVITUSED.md**](TEAVITUSED.md) ·
> õiguslik analüüs: [OIGUSLIK-ANALUUS.md](OIGUSLIK-ANALUUS.md).

> 🌐 **Veebivaade:** ava [accessone67.github.io/eesti-veebiarhiveerija](https://accessone67.github.io/eesti-veebiarhiveerija/) —
> otsitav, filtreeritav ja jagatav ülevaade kolmes vahekaardis (**Arhiiv · Muutused ·
> Statistika**): grupeeritud vaade (valdkond → koondgrupp → alagrupp), muutused
> kuupäevade kaupa, jooksude ajalugu, stabiilsus, CSV-eksport ja tume režiim.

## Miks see projekt?

- Veeb on püsimatu: lehti muudetakse, suletakse ja kustutatakse pidevalt
  (*link rot*). Ilma arhiveerimiseta kaoks suur osa avalikust infost jäädavalt.
- Projekt jätab avalikust teabest **sõltumatu, muutumatu ja ajatembeldatud
  jälje**, mida igaüks saab hiljem Wayback Machine'is kontrollida.
- See muudab avaliku sektori tegevuse **ajas jälgitavaks ja kontrollitavaks**
  ning hõlbustab ajakirjanduse, teadustöö ja kodanikukontrolli tööd.

## Kuidas see töötab lühidalt

1. Nimekirjad [`master.txt`](master.txt) ja [`community.txt`](community.txt)
   sisaldavad jälgitavaid URL-e.
2. Kolm korda ööpäevas (01:41, 09:41, 17:41 UTC) käivitab GitHub Actions
   töövoo, mis arhiveerib lehed Wayback Machine'i (kuni 10 lehte korraga lennus).
   Iga leht saab ööpäevas täpselt ühe koopia: jooks jätkab eelmise poolelijäänud
   tööst ("vanim-enne") ja lõpetab kohe, kui kõik lehed on 100% läbi proovitud.
3. Tulemus kirjutatakse avalikku seisulehte [`STATUS.md`](STATUS.md) ja
   masinloetavatesse ekspordifailidesse ([`exports/`](https://github.com/accessone67/eesti-veebiarhiveerija/tree/main/exports)).

> [!IMPORTANT]
> **Vaata tulemust: [`STATUS.md`](STATUS.md)** – see on projekti peamine, iga
> arhiveerimisjooksu järel automaatselt uuenev seisuleht (iga lehe viimane
> koopia, õnnestumise %, muudatused ja hoiatused).
> **Jooksu käivitumist ja seisu näed:** [GitHub Actions → Wayback arhiveerimine](https://github.com/accessone67/eesti-veebiarhiveerija/actions/workflows/archive-snapshot.yml)
> (ajatemplid, kestus, logi).

## Sisukord

- [Kiirligipääs (kogukonnale ja ajakirjanikele)](#kiirligipääs-kogukonnale-ja-ajakirjanikele)
- [Mis on Internet Archive?](#mis-on-internet-archive)
- [Mida see projekt arhiveerib](#mida-see-projekt-arhiveerib)
- [Eesmärk](#eesmärk)
- [Isikkooseisu muudatuste tuvastamine](#isikkooseisu-muudatuste-tuvastamine)
- [URL-ide lisamine](#url-ide-lisamine)
- [Kus näen, millal töövoog käivitub?](#kus-näen-millal-töövoog-käivitub)
- [Kuidas süsteem töötab ja töökindlus](#kuidas-süsteem-töötab-ja-töökindlus)
- [Repositooriumi ülesehitus](#repositooriumi-ülesehitus)
- [Õiguslik alus (Avaliku teabe seadus)](#õiguslik-alus-avaliku-teabe-seadus)
- [Turvalisus](#turvalisus)
- [Autor ja litsents](#autor-ja-litsents)

## Kiirligipääs (kogukonnale ja ajakirjanikele)

| Mida vajad? | Link |
|---|---|
| ⚖️ **Õiguslik alus (Avaliku teabe seadus)** | [**OIGUSLIK-ANALUUS.md**](OIGUSLIK-ANALUUS.md) |
| 📜 **Ametlikud teavitused asutustele** | [**TEAVITUSED.md**](TEAVITUSED.md) |
| 🔏 **Autorluse tõend** | [**AUTORLUS.md**](AUTORLUS.md) |
| 📖 Käsiraamat ajakirjanikele ja kogukonnale | [Ava Wiki](https://github.com/accessone67/eesti-veebiarhiveerija/wiki) |
| 🟢 **Reaalajas arhiivi seis ja muudatused** | 👉 [**Ava STATUS.md →**](STATUS.md) |
| ⏱️ **Kas töövoog jookseb praegu? Millal viimati käivitus?** | [GitHub Actions'i jooksud](https://github.com/accessone67/eesti-veebiarhiveerija/actions/workflows/archive-snapshot.yml) |
| 📊 Exceli-valmis tabel kõigist lehtedest | [snapshots.csv](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/snapshots.csv) |
| 🔔 Muudatuste RSS/Atom voog | [events.xml](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/events.xml) |
| 👥 Isikkooseisu muudatused | [ISIKKOOSEIS-MUUDATUSED.md](ISIKKOOSEIS-MUUDATUSED.md) · [RSS](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/roster-muudatused.xml) |
| ➕ Uue lehe soovitamise veebivorm | [Lisa uus veebileht](https://github.com/accessone67/eesti-veebiarhiveerija/issues/new?template=lisa-url.yml) |
| 🌐 **Otsitav veebivaade** | [Ava veebileht](https://accessone67.github.io/eesti-veebiarhiveerija/) |

> 💡 Veebivaade laeb andmed otse `main` haru ekspordifailidest, mistõttu on see
> alati värske. Esmakordseks kasutamiseks luba repositooriumi seadetes
> **Settings → Pages → Source: GitHub Actions** (töövoog `pages.yml` avaldab
> kausta `site/`).

## Mis on Internet Archive?

[Internet Archive](https://archive.org) on 1996. aastal asutatud mittetulunduslik
digitaalne raamatukogu, mille eesmärk on **"universaalne juurdepääs kogu
teadmisele"**. See säilitab digitaalset ja digiteeritud kultuuripärandit:
raamatuid, heli, videot, tarkvara ja – ehk kõige tuntumalt – veebi.

**Wayback Machine** (web.archive.org) on Internet Archive'i veebiarhiiv, mis teeb
veebilehtedest perioodilisi **snapshote** (hetketõmmiseid). Iga snapshot saab
muutumatu ajatempli ja on hiljem kõigile tasuta kättesaadav. Wayback Machine
säilitab veebi ajalooliseks, teaduslikuks, ajakirjanduslikuks ja õiguslikuks
kasutuseks.

## Mida see projekt arhiveerib

- **Eesti avalik veeb** – põhiseaduslikud institutsioonid (Riigikohus, president,
  Riigikogu, õiguskantsler, riigikontroll), valitsus ja ministeeriumid, ametid ja
  inspektsioonid, politsei ja piirivalve, prokuratuur ja vanglateenistus, kohtud,
  riigi IT-majad, avalik-õiguslikud asutused, riigiosalusega äriühingud ja
  sihtasutused ning maakonnad ja kohalikud omavalitsused (linnad ja vallad).
- **Meedia** – üleriigilised uudisteportaalid, maakonnalehed,
  kultuuri- ja erialaväljaanded, tele- ja raadiokanalid, ajakirjad ning
  vene- ja ingliskeelsed Eesti väljaanded (riigi puu all eraldi alamgrupina).
- **Kogukonna lingid** – URL-id, mida kogukond [`community.txt`](community.txt)
  kaudu lisab.

## Eesmärk

Projekti eesmärk on muuta **avaliku sektori tegevus läbipaistvaks,
kontrollitavaks ja ajas jälgitavaks**. Asutuste veebilehed sisaldavad olulist
avalikku teavet – kontakte, teadaandeid, otsuseid ja dokumente – mida aja
jooksul muudetakse või eemaldatakse. Regulaarne, ajatembeldatud arhiveerimine
loob sellest infost sõltumatu, muutumatu jälje, mida igaüks saab hiljem
Wayback Machine'is kontrollida.

See toetab kodanikukontrolli, ajakirjandust, teadustööd ja ajaloolist täpsust
ning aitab vähendada tulevikus kodanike bürokraatiakoormust – avalikku infot ei
saa enam lihtsalt "kaduma panna" ega korduvalt ümber küsida.

## Isikkooseisu muudatuste tuvastamine

Lisaks lehtede arhiveerimisele tuvastab projekt automaatselt, kui mõne asutuse
**isikkooseis** (kontaktide/personali nimekiri) on muutunud:

- pärast iga arhiveerimisjooksu võrreldakse iga lehe **viimast** Waybacki
  hetktõmmist **eelmise õnnestunud** hetktõmmisega;
- võrdlus toimub **ainult Wayback Machine'i koopiate põhjal** – originaallehti ei
  külastata;
- isikkooseisust arvutatakse sõrmejälg (räsi) ja gitti salvestatakse **ainult
  räsid, arvud ja viited** – nimesid ega ametikohti ei salvestata;
- muutus jääb kirja kumulatiivsesse
  [`ISIKKOOSEIS-MUUDATUSED.md`](ISIKKOOSEIS-MUUDATUSED.md)-sse ja
  [RSS-voo](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/roster-muudatused.xml)
  kaudu saab sellest automaatselt teada;
- tuvastus kasutab Internet Archive'i **API-võtit** (`IA_ACCESS_KEY` /
  `IA_SECRET_KEY`, samad mis arhiveerimisel) ja **rahulikku päringutempot**
  (≈15 päringut/min), et mitte ületada Wayback Machine'i limiiti ega saada
  ajutist blokeeringut ("Connection refused"). Kui urllib siiski saab
  `Connection refused`, proovitakse sama päringut **curl-iga** (nagu
  `archive.sh`) ja ebaõnnestumisel **ei põletata aega kasutute kordustega** –
  leht jäetakse järgmisse jooksu;
- tuvastus **ei hõlma meediaväljaandeid** (uudised, tele/raadio, ajakirjad):
  need jäetakse alarühma `Meedia` järgi vaikimisi välja, sest meedia toimetus
  ei ole asutuse personalinimekiri (tagasilülitamiseks: `--include-media`);
- **iga leht teeb ühe eduka kontrolli ööpäevas** (UTC kalendripäeva ankur,
  sama loogika nagu arhiveerimisel): lehed, mida on juba **täna** edukalt
  kontrollitud, jäetakse vahele ja ei laeta uuesti alla.

Täpsem ülevaade: Wiki leht
[Isikkooseisu muudatuste jälgimine](https://github.com/accessone67/eesti-veebiarhiveerija/wiki/Isikkooseisu-muudatuste-jalgimine).

## URL-ide lisamine

### 1. Lihtne viis (ilma Gitita)

Täida veebivorm – tehnilisi oskusi pole vaja:

👉 **[Lisa uus veebileht](https://github.com/accessone67/eesti-veebiarhiveerija/issues/new?template=lisa-url.yml)**

Vormis küsin veebiaadressi, asutuse või väljaande nime, valdkonna ja lühikese
põhjenduse. Pärast ülevaatust lisatakse leht arhiivi.

### 2. Arendajatele (Pull Request)

Lisa rida faili `community.txt` – iga link omaette reale:

```txt
https://naide.ee/mingi-leht
```

Võid lisada ka valikulise inimloetava nimetuse (URL-i järele tühik, siis `#` ja
nimi) – seda kuvatakse arhiivi aruandes ja Exceli tabelis:

```txt
https://www.riigikohus.ee/et/kontaktid # Riigikohus
```

- `#` algusega read on kommentaarid ja neid ignoreeritakse.
- Kasuta täisaadressi koos `https://` eesliitega.
- Duplikaadid eemaldab skript automaatselt – `master.txt` on `community.txt`
  suhtes prioriteetne (esimene kirje jääb alles).
- Täpsem juhend: [`CONTRIBUTING.md`](CONTRIBUTING.md).

## Kus näen, millal töövoog käivitub?

Arhiveerimine töötab ainult GitHub Actions'is, seega **ei pea jooksu aega kuskilt
eraldi otsima**:

| Mida vaadata? | Kus? |
|---|---|
| Kas jooks töötab praegu? Millal viimati käivitus ja kui kaua kestis? | [**Wayback arhiveerimise jooksud**](https://github.com/accessone67/eesti-veebiarhiveerija/actions/workflows/archive-snapshot.yml) – iga jooksu ajatempel, kestus ja täielik logi |
| Millal on järgmine kontroll? | [`STATUS.md`](STATUS.md) päises märgis **„järgmine kontroll EET/EEST“**; masinloetavalt [`exports/status.json`](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/status.json) väli `next_check_eest` |
| Kõik töövood korraga (arhiveerimine, lint, wiki sünkroonimine, ajakava järelevalve) | [Actions'i avaleht](https://github.com/accessone67/eesti-veebiarhiveerija/actions) |
| Kas andmed on värsked? Kas jooks jäi vahele või ebaõnnestus? | [`STATUS.md`](STATUS.md) hoiatusriba ja Issue silt [`stale-run`](https://github.com/accessone67/eesti-veebiarhiveerija/issues?q=label%3Astale-run) |

Ajastatud jooks algab kolm korda ööpäevas kell **01:41, 09:41 ja 17:41 UTC**
(Eesti aja järgi talvel **03:41, 11:41, 19:41 EET**) ja kestab sõltuvalt
ootel olevate lehtede arvust kuni ~5,5 tundi (paralleelne arhiveerimine; kuni
10 lehte korraga lennus). Seega vahetult pärast ajastatud aega on töövoog
Actions'i lehel enamasti veel olekus *in progress* ning [`STATUS.md`](STATUS.md)
uueneb alles jooksu **lõpus** – kui leht on mõne tunni vanune, ei tähenda see
veel, et jooks ei tööta.

## Kuidas süsteem töötab ja töökindlus

- **Ajastus** – töövoog käivitub **3× ööpäevas** kell **01:41, 09:41 ja
  17:41 UTC** (Eesti aja järgi talvel 03:41, 11:41, 19:41 EET). Minut
  ei ole juhuslik: GitHub dokumenteerib täistunni alguse GitHub Actionsi kõrge
  koormuse ajana, mil `schedule`-jooksud hilinevad või jäävad sootuks vahele.
  Iga jooksu toimumist ja seisu näed
  [Actions'i lehelt](https://github.com/accessone67/eesti-veebiarhiveerija/actions/workflows/archive-snapshot.yml);
  tulemus kirjutatakse alati [`STATUS.md`](STATUS.md)-i.
- **Sharding (suure nimekirja poolitamine)** – kui ühe jooksu 6 h limiit jääb
  väikeseks, saab nimekirja jagada `SHARD_TOTAL` osaks ja käivitada iga osa eraldi
  (`SHARD_INDEX` 0-põhine, töövoos `shard_total` / `shard_index` sisendid).
  Iga jooks töötleb ainult oma osa URL-e (deterministlik SHA-256 mod N jaotus).
- **Ajakava järelevalve (24 h garantii)** – kuna ajastatud jooks võib vahele
  jääda nii, et maha ei jää ühtki ebaõnnestunud jooksu, kontrollib
  `schedule-watchdog.yml` igal tunnil, kas ajastatud jooks on tegelikult
  käivitunud: kui viimase ajastatud aja möödudes (pluss ~2 h varu) ei ole ühtki
  jooksu käivitunud ega käimas, käivitab see arhiveerimise
  `workflow_dispatch`-iga, avab sildiga `stale-run` Issue ning lisab
  `STATUS.md`-i hoiatusriba (sama riba ilmub ka siis, kui viimane jooks
  ebaõnnestus). Tulemus: arhiveerimine toimub kindlalt vähemalt kord 24 tunni
  jooksul – vahelejäänud jooksu järel ei jää süsteem ootama järgmist päeva,
  vaid parandab end ~1–2 tunni jooksul ise. Tõrketsükli vältimiseks ei korrata
  automaatset käivitust, kui viimane jooks ebaõnnestus vähem kui 6 tunni eest.
- **Ööpäevane tsükkel (kalendripäeva ankur)** – iga leht arhiveeritakse päevas
  **täpselt ühe korra**. Tsükkel on ankurdatud UTC kalendripäevale, mitte
  libisevale 24 h aknale: jooks jätkab eelmise poolelijäänud tööst ja lõpetab,
  kui kõik lehed on läbi proovitud, nii et ükski leht ei jää triivi tõttu vahele.
- **Rohelised snapid püsivad 24 h** – `FRESH_WINDOW` (vaikimisi 86 400 s = 24 h)
  määrab, kui kaua loetakse viimast edukat koopiat "värskelt salvestatuks".
  Aruanded ja GitHub Pagesi vaade kuvavad lehe rohelisena kuni 24 h pärast
  viimast õnnestunud koopiat, nii et mitme jooksu vahel jagatud päev ei muuda
  esimese jooksu snapisid teise jooksu järel kohe kollaseks.
- **Töötlemisjärjekord** – URL-id töödeldakse **LRU** põhimõttel (vanim-enne)
  koos **juhusliku nihkega**, nii et ühegi domeeni snapshotid ei satu alati
  samale kellaajale; `Meedia` töödeldakse teadlikult viimastena
  (`PRIORITY_LAST_CATEGORIES`).
- **Paralleelne arhiveerimine** – korraga hoitakse lennus kuni **`PARALLEL`**
  (vaikimisi 10) SPN2 capture-tööd, nii et lehe salvestamise ooteaeg kattub
  teiste lehtedega ja jooks kiireneb umbes 5×.
- **Taastamiskatse** – jooksu lõpus proovitakse ajutiselt ebaõnnestunud lehti
  (taristuviga, rate-limit, pending-timeout) üks kord uuesti; püsivaid linkivigu
  ja tulemüüri/`robots.txt` blokeeringuid uuesti ei proovita.
- **Jooksu tervisekontroll** – jooks läheb punaseks ainult siis, kui **kogu**
  aktiivne nimekiri vajas arhiveerimist ja ükski leht ei õnnestunud ega jäänud
  järjekorda. Kui vaid üksikud eelmiste jooksude jäägid ebaõnnestuvad ajutiselt
  (nt Waybacki rate-limit), jääb jooks roheliseks ja need lehed proovitakse
  järgmises jooksus uuesti.
- **Duplikaadid** – `dedupe.sh` eemaldab korduvad URL-id igal jooksul
  (single-pass, atomaarne; esimene kirje jääb alles).
- **Kategooriad ja nimetused** – nimekirjad toetavad kolme taset
  (`# ===== Põhikategooria =====`, `# === Koondgrupp ===`, `# Alakategooria`)
  ja valikulist `URL # Nimetus` vormingut, nii et aruanded kuvavad inimloetavaid
  nimesid, valdkondi ja pesastatud koondgruppe.
- **Muudatuste jälgimine** – sündmuste logisse salvestatakse
  `REDIRECT_CHANGED` (ümbersuunamine muutus), `COMMENTED_OUT` (link peatati),
  `RECOVERED` (link taastus), `AUTH_EXPIRED` / `AUTH_RECOVERED` ja
  `CIRCUIT_BREAKER` sündmused.
- **Ajaeelarve** – pehme ajapiirang **`MAX_RUNTIME`** (vaikimisi 20 000 s ≈ 5 h 33 min)
  hoiab jooksu GitHub Actions'i eelarves.
- **Kaitselüliti** – liiga palju järjestikuseid taristuvigu peatab jooksu
  puhtalt, et vältida mõttetut API koormust.
- **Adaptiivne viivitus** – viivitus suureneb rate-limit'i (HTTP 429) korral
  automaatselt.
- **HTTP 401 fallback** – Internet Archive'i võtmete aegumisel lülitub skript
  automaatselt anonüümsele režiimile **ega hakka linke massiliselt eemaldama**;
  töövoog avab vajadusel automaatse Issue teavituse.
- **Katkised lingid** – kommenteeritakse välja alles pärast **6 kordset
  püsivat ebaõnnestumist** (≈ 6 päeva); surnud linke proovitakse uuesti pärast
  minimaalselt **7 päeva** juhusliku tõenäosusega (**25%** jooksus).
- **Hooldus** – Dependabot hoiab tegevused ajakohasena ja CI (`lint.yml`)
  kontrollib skripte, YAML-e ja nimekirju iga muudatuse korral.

## Repositooriumi ülesehitus

| Fail / kataloog | Kirjeldus |
|---|---|
| [**`STATUS.md`**](STATUS.md) | **Peamine tulemusleht:** reaalajas arhiivi seis, iga lehe viimane koopia, õnnestumise % ja muudatused – genereeritakse automaatselt iga jooksu järel. |
| [**`ISIKKOOSEIS-MUUDATUSED.md`**](ISIKKOOSEIS-MUUDATUSED.md) | Kumulatiivne isikkooseisu muudatuste logi (ainult viited Waybacki koopiatele ja originaallehtedele). |
| [`master.txt`](master.txt) | Peamine nimekiri – avaliku sektori asutused, Päästeameti struktuur ja meedia (hierarhiline `Riik` / `Maakonnad` puu alammenüüdega). |
| [`community.txt`](community.txt) | Kogukonna nimekiri – siia saab igaüks lisada oma URL-e. |
| [`exports/`](https://github.com/accessone67/eesti-veebiarhiveerija/tree/main/exports) | Ajakirjandusele: `snapshots.csv`, `events.xml` (RSS/Atom), `roster-muudatused.xml` (isikkooseisu RSS), `roster-muudatused.json`, `status.json` (sh `next_check_eest`), `coverage.json` (katvus). |
| [`wiki/`](https://github.com/accessone67/eesti-veebiarhiveerija/wiki) | Käsiraamatu lähtelehed – sünkroonitakse automaatselt GitHub Wiki-sse. |
| [`site/`](site) | GitHub Pages'i veebivaate lähtefail (`index.html`) – avaldatakse töövooga `pages.yml`. |
| [`state/`](https://github.com/accessone67/eesti-veebiarhiveerija/tree/main/state) | Masinloetavad olekufailid (jooksu ajalugu, sündmused, loendurid). |
| [`.github/workflows/`](https://github.com/accessone67/eesti-veebiarhiveerija/tree/main/.github/workflows) | Töövood: [`archive-snapshot.yml`](https://github.com/accessone67/eesti-veebiarhiveerija/actions/workflows/archive-snapshot.yml) (arhiveerimine), [`schedule-watchdog.yml`](https://github.com/accessone67/eesti-veebiarhiveerija/actions/workflows/schedule-watchdog.yml) (ajakava järelevalve), [`dead-links-alert.yml`](https://github.com/accessone67/eesti-veebiarhiveerija/actions/workflows/dead-links-alert.yml) (surnud linkide hoiatus), `lint.yml` (bash/python + ShellCheck + ruff + mypy), `test.yml` (192 testi + katvus), `sonarcloud.yml`, `wiki-sync.yml`, `pages.yml`, `dependabot-auto-merge.yml`. |
| [`.github/ISSUE_TEMPLATE/`](https://github.com/accessone67/eesti-veebiarhiveerija/tree/main/.github/ISSUE_TEMPLATE) | Vormid: uue lehe soovitamine (`lisa-url.yml`) ja eemaldamistaotlus (`eemaldamistaotlus.yml`). |
| [`archive.sh`](archive.sh) | Peamine arhiveerimisskript. |
| [`detect_isikkooseis.py`](detect_isikkooseis.py) | Isikkooseisu muutuste tuvastamine Waybacki hetktõmmistelt (käivitatakse arhiveerimisjooksu järel). |
| [`roster_extract.py`](roster_extract.py) | Isikkooseisu sõrmejälje ekstraktor (`detect_isikkooseis.py` sõltuvus). |
| [`dedupe.sh`](dedupe.sh) | Duplikaatide kontroll ja eemaldamine. |
| [`mirror_archive_today.sh`](mirror_archive_today.sh) | Valikuline best-effort peegeldus archive.today-sse (mitteametlik sisestuspunkt, käsitsi käivitatav). |
| [`coverage_report.py`](coverage_report.py) | Katvuse aruanne: URL-id valdkondade/koondgruppide kaupa (`exports/coverage.json`) – käivitub automaatselt arhiveerimisjooksus. |
| [`tests/`](tests) | Ühiktestid (192 testi: `archive.sh`, `detect_isikkooseis.py`, `roster_extract.py`, `coverage_report.py`, `site/index.html`, `dedupe.sh`) – CI töövoog `test.yml`. |
| [`TEAVITUSED.md`](TEAVITUSED.md) | Vabatahtlike teavituste logi – kellele ja millal on projekti olemasolust teavitatud (ainult originaalrepositooriumi autori tegevuse kohta). |
| [`AUTORLUS.md`](AUTORLUS.md) | Autorluse tõend – GPG-allkirjastatav deklaratsioon autorlusest. |
| [`verify_autorsus.sh`](verify_autorsus.sh) | Autorluse tõendi kontrollskript (GPG-allkiri + commit'ide allkirjad). |
| [`CHANGELOG.md`](CHANGELOG.md) | Versiooniajalugu (Keep a Changelog, SemVer). |
| [`OIGUSLIK-ANALUUS.md`](OIGUSLIK-ANALUUS.md) | Õiguslik vastavushinnang (Avaliku teabe seadus). |
| [`SECURITY.md`](SECURITY.md) | Turvaprobleemidest teavitamine ja turvapõhimõtted. |
| [`CONTRIBUTING.md`](CONTRIBUTING.md) | Panustamise juhend (URL-ide lisamine, PR, lint ja testid). |
| [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md) | Käitumisjuhend kogukonnale. |
| [`LICENSE`](LICENSE) | MIT litsents (eestikeelse tõlkega). |

## Õiguslik alus (Avaliku teabe seadus)

Projekt arhiveerib **üksnes avalikult, ilma sisselogimiseta kättesaadavaid**
lehti ja talletab oma repositooriumis ainult aadresse, asutuste nimesid,
ajatempleid, statistikat ning isikkooseisu **räsisid ja arve** – mitte lehtede
sisu ega inimeste nimesid. Avaliku sektori lehed on **avalik teave** (AvTS § 3),
mille kasutamine on **teabe taaskasutamine** (AvTS § 3¹); isikuandmeid töödeldakse
anonümiseeritult (AvTS § 3¹ lg 7–8).

- 📜 **Täielik juriidiline analüüs:** [`OIGUSLIK-ANALUUS.md`](OIGUSLIK-ANALUUS.md)
- 📖 **Inimkeelne selgitus:** [Wiki: Õiguslik alus (AvTS)](https://github.com/accessone67/eesti-veebiarhiveerija/wiki/Oiguslik-alus-AvTS)
- 🔔 **Teavitused asutustele:** [`TEAVITUSED.md`](TEAVITUSED.md)
- 🗑️ **Eemaldamistaotlus:** [Eemalda leht / andmed](https://github.com/accessone67/eesti-veebiarhiveerija/issues/new?template=eemaldamistaotlus.yml)

## Turvalisus

Turvaprobleemidest teavitamise juhised: [`SECURITY.md`](SECURITY.md).

## Autor ja litsents

Projekti autor ja haldaja: **Tambet Paide** ([@accessone67](https://github.com/accessone67)).

Litsents: [MIT](LICENSE) © 2026 Tambet Paide (accessone67). Failis sisalduv
ingliskeelne originaal on õiguslikult siduv; lisaks on kaasas informatiivne
eestikeelne tõlge.

Autorluse tõend: [**AUTORLUS.md**](AUTORLUS.md) sisaldab GPG-allkirjastatavat
autorlusdeklaratsiooni (commit'id on allkirjastatud) ja skript
[`verify_autorsus.sh`](verify_autorsus.sh) kontrollib selle kehtivust.

<details>
<summary><b>⚙️ Tehniline seadistus ja kohalik käivitamine (arendajatele)</b></summary>

Kohalik kuivkäivitus (ei tee päringuid ega muuda linkide faile, kuid kirjutab
oleku- ja aruandefailid):

```bash
DRY_RUN=1 DRY_RUN_WRITE=1 bash archive.sh
```

Skript vajab `bash`, `curl`, `jq` ja `awk`. Olulisemad
keskkonnamuutujad (kõik valikulised):

| Muutuja | Vaikimisi | Kirjeldus |
|---|---|---|
| `LINKS_FILES` | `master.txt community.txt` | Linkide failid tühikuga eraldatult. |
| `PARALLEL` | `10` | Samaaegsete SPN2 capture-tööde arv (1 = järjestikune). |
| `PRIORITY_LAST_CATEGORIES` | `Meedia` | Kategooriad (tühikuga eraldatult), mida töödeldakse viimastena. |
| `DELAY` | `5` (autenditud) / `30` (anonüümne) | Paus sekundites esituste vahel. |
| `MAX_RUNTIME` | `20000` | Pehme ajapiirang sekundites (≈ 5 h 33 min). |
| `MAX_FAILURES` | `6` | Kordsete ebaõnnestumiste arv enne väljakommenteerimist. |
| `DEAD_RETRY_AFTER` | `604800` | Minimaalne vanus sekundites enne surnud lingi taaskatset (7 p). |
| `DEAD_RETRY_PROB` | `25` | Tõenäosus protsentides, et surnud linki jooksus uuesti proovitakse. |
| `CIRCUIT_BREAKER_LIMIT` | `10` | Järjestikuste taristuvigade arv enne seiskamist. |
| `DRY_RUN` | `0` | `1` = ei tee curl päringuid ega muuda linkide faile. |
| `DRY_RUN_WRITE` | `0` | `1` = kirjuta oleku-/aruandefailid ka DRY_RUN korral. |
| `REPORT_ONLY` | `0` | `1` = taasesita ainult `STATUS.md` olemasolevatest andmetest (arhiveerimata). |
| `RUN_OK_SEED_FILE` | *(tühi)* | `REPORT_ONLY` korral: `URL<TAB>wayback_ts<TAB>final_url` seemnefail „värskendatud" oleku taastamiseks. |

Kogu seadistuste loetelu koos selgitustega on `archive.sh` päises.

**HMAC-räsimine (valikuline):** isikkooseisu räsid arvutatakse võtmega, kui
GitHub Actions'i secret `ROSTER_HMAC_KEY` on seatud (väärtus nt
`openssl rand -hex 32`). Võtmeta jääb käitumine varasemaga samaks.
**NB!** Võtme sisselülitamisel kustuta `state/roster-baseline.tsv`, et basseinid
taastuksid HMAC-räsides (muidu tekib ühekordne „kõik lehed muutusid" signaal).
Loe lähemalt: `OIGUSLIK-ANALUUS.md` p 8.4.

**archive.today peegeldus (valikuline):** skript `mirror_archive_today.sh` saadab
URL-id best-effort viisil archive.today-sse. Tegemist on **mitteametliku**
sisestuspunktiga (puudub ametlik API, esineb CAPTCHA-t ja sageduspiiranguid) –
käivita käsitsi, nt `MIRROR_LIMIT=20 MIRROR_DELAY=30 bash mirror_archive_today.sh`.

</details>
