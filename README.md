# Eesti meedia arhiveerija

[![Wayback arhiveerimine](https://github.com/accessone67/ee-media-archiver/actions/workflows/archive-snapshot.yml/badge.svg)](https://github.com/accessone67/ee-media-archiver/actions/workflows/archive-snapshot.yml)

Automaatne lahendus Eesti veebiväljaannete ja avaliku sektori kontaktlehtede
arhiveerimiseks [Internet Archive'i Wayback Machine'i](https://web.archive.org/).
Projekt jookseb täielikult **GitHub Actions'is** – eraldi serverit, kohalikku
seadistust ega käsitsi haldamist pole vaja.

## Kuidas see töötab

Töövoog käivitub automaatselt **iga 12 tunni tagant** (00:00 ja 12:00 UTC) ja
arhiveerib kõik nimekirjades loetletud URL-id.

- Täisautomaatne ajastatud käivitus
- Automaatsed korduskatsed ajutiste tõrgete korral
- Snapshoti valmimise kinnitus enne õnnestunuks märkimist
- Katkiste linkide automaatne väljakommenteerimine pärast kolme päeva pidevat ebaõnnestumist
- Iga jooksu järel genereeritakse `STATUS.md` aruanne
- Töövoog commitib ja pushib oma muudatused ise

## Nimekirjad

| Fail | Kirjeldus |
|------|-----------|
| `links.txt` | Arhiveeritavad meediaväljaanded – iga rida üks URL. |
| `avalikud_asutused.txt` | Arhiveeritavad avaliku sektori kontaktlehed – iga rida üks URL. |

## URL-ide lisamine

Uued lingid lisatakse vastavasse nimekirja – iga veebileht omaette reale:

- meediaväljaanded → `links.txt`
- avaliku sektori asutused → `avalikud_asutused.txt`

```txt
# Üleriigilised uudisteportaalid
https://www.err.ee/
https://www.postimees.ee/
```

- `#` algusega read on kommentaarid ja neid ignoreeritakse.
- Kasuta täisaadressi koos `https://` eesliitega.

**Pull requestid uute URL-ide lisamiseks on teretulnud ja merge'itakse hea
meelega.**

## Automaatne haldus

Projekt haldab end ise ega vaja käsitsi sekkumist:

- **`STATUS.md`** – iga jooksu järel uuenev aruanne, kus on näha iga URL-i
  olek ja otselink loodud snapshotile.
- **`archive-state.tsv`** – järjestikuste ebaõnnestumiste loendur iga URL-i
  kohta.
- Kui link ebaõnnestub **6 korda järjest** (≈ kolm päeva 12 h intervalliga),
  kommenteeritakse see nimekirjas automaatselt välja ja aruanne kajastab seda.

## Märkused

- Mõned veebilehed suunavad ümber teisele aadressile – sel juhul salvestab
  Wayback Machine lõpliku (ümbersuunatud) URL-i.
