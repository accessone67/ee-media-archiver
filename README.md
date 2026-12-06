# Eesti meedia arhiveerija

[![Wayback arhiveerimine](https://github.com/accessone67/ee-media-archiver/actions/workflows/archive-snapshot.yml/badge.svg)](https://github.com/accessone67/ee-media-archiver/actions/workflows/archive-snapshot.yml)

Automaatne lahendus Eesti veebiväljaannete ja avaliku sektori kontaktlehtede
arhiveerimiseks [Internet Archive'i Wayback Machine'i](https://web.archive.org/).
Projekt jookseb täielikult **GitHub Actions'is** – eraldi serverit, kohalikku
seadistust ega käsitsi haldamist pole vaja.

## Kuidas see töötab

Töövoog käivitub automaatselt **iga 12 tunni tagant** (00:00 ja 12:00 UTC) ja
arhiveerib kõik nimekirjades loetletud URL-id **juhuslikus järjekorras** – nii
ei satu ühegi domeeni snapshotid alati samadele kellaaegadele.

- Täisautomaatne ajastatud käivitus
- Juhuslik töötlemisjärjekord igal jooksul
- Dublikaatide automaatne tuvastamine ja väljakommenteerimine
- Automaatsed korduskatsed ajutiste tõrgete korral
- Snapshoti valmimise kinnitus enne õnnestunuks märkimist
- Katkiste linkide automaatne väljakommenteerimine pärast kolme päeva pidevat ebaõnnestumist
- Iga jooksu järel genereeritakse `STATUS.md` aruanne
- Töövoog commitib ja pushib oma muudatused ise

## Nimekirjad

| Fail | Kirjeldus |
|------|-----------|
| `master.txt` | Peamine nimekiri – meediaväljaanded ja avaliku sektori asutused. |
| `community.txt` | Kogukonna nimekiri – siia saab igaüks lisada oma URL-e. |

## URL-ide lisamine

Uued lingid lisatakse nimekirja – iga veebileht omaette reale:

```txt
https://www.err.ee/
https://www.postimees.ee/
```

- `#` algusega read on kommentaarid ja neid ignoreeritakse.
- Kasuta täisaadressi koos `https://` eesliitega.
- **Kogukonna lingid lisa faili `community.txt`** – pull requestid on teretulnud
  ja merge'itakse hea meelega.

## Automaatne haldus

Projekt haldab end ise ega vaja käsitsi sekkumist:

- **`dedupe.sh`** – kontrollib igal jooksul dublikaate üle kõigi nimekirjade.
  Korduvad URL-id kommenteeritakse automaatselt välja (alles jääb esimene kirje,
  `master.txt` on `community.txt` suhtes prioriteetne).
- **`STATUS.md`** – iga jooksu järel uuenev aruanne, kus on näha iga URL-i olek
  ja otselink loodud snapshotile.
- **`archive-state.tsv`** – järjestikuste ebaõnnestumiste loendur iga URL-i kohta.
- Kui link ebaõnnestub **6 korda järjest** (≈ kolm päeva 12 h intervalliga),
  kommenteeritakse see nimekirjas automaatselt välja.

## Märkused

- Mõned veebilehed suunavad ümber teisele aadressile – sel juhul salvestab
  Wayback Machine lõpliku (ümbersuunatud) URL-i.
