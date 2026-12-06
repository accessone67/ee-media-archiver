# Eesti meedia arhiveerija

[![Wayback arhiveerimine](https://github.com/accessone67/eesti-veebiarhiveerija/actions/workflows/archive-snapshot.yml/badge.svg)](https://github.com/accessone67/eesti-veebiarhiveerija/actions/workflows/archive-snapshot.yml)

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
  ja merge'itakse hea meelega. Täpsem juhend: [`CONTRIBUTING.md`](CONTRIBUTING.md).

## Automaatne haldus

Projekt haldab end ise ega vaja käsitsi sekkumist:

- **`dedupe.sh`** – kontrollib igal jooksul dublikaate üle kõigi nimekirjade.
  Korduvad URL-id kommenteeritakse automaatselt välja (alles jääb esimene kirje,
  `master.txt` on `community.txt` suhtes prioriteetne).
- **`STATUS.md`** – iga jooksu järel uuenev aruanne: kokkuvõte (sh õnnestumise
  määr ja kestus), master- ja kogukonna nimekirja snapshotid eraldi, ebaõnnestunud
  lingid koos põhjustega ning süsteemi info.
- **`archive-state.tsv`** – järjestikuste ebaõnnestumiste loendur iga URL-i kohta.
- Kui link ebaõnnestub **6 korda järjest** (≈ kolm päeva 12 h intervalliga),
  kommenteeritakse see nimekirjas automaatselt välja.

## Töökindlus (pikaks autonoomseks tööks)

Skript on ehitatud eeldusega, et see jookseb aastaid ilma käsitsi sekkumiseta:

- **IA võtmete aegumine** – kui autentimine ebaõnnestub (HTTP 401), lülitub
  skript automaatselt anonüümsele režiimile ega hakka linke massiliselt eemaldama.
- **Rate-limit ja ligipääsukeelud** – HTTP 429 / 403 / 000 loetakse taristu
  tõrgeteks, mitte lingi vigadeks; neid korratakse, kuid need ei vii lingi
  väljakommenteerimiseni.
- **Katkised lingid** – eemaldatakse automaatselt alles pärast 6 kordset
  ebaõnnestumist (≈ 3 päeva).
- **Dublikaadid** – `dedupe.sh` eemaldab korduvad URL-id igal jooksul.
- **Juhuslik järjekord** – URL-id segatakse `shuf`-iga, et domeenide snapshotid
  ei tekiks alati samadel kellaaegadel.
- **Iseseisev commitimine** – töövoog kirjutab ja commitib oma muudatused ise,
  hoides repositooriumi ka GitHubi 60-päeva inaktiivsusreegli vastu aktiivsena.

## Märkused

- Mõned veebilehed suunavad ümber teisele aadressile – sel juhul salvestab
  Wayback Machine lõpliku (ümbersuunatud) URL-i.

## Litsents

[MIT](LICENSE) © 2026 accessone67
