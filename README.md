# Eesti meedia arhiveerija

[![Wayback arhiveerimine](https://github.com/accessone67/ee-media-archiver/actions/workflows/archive-snapshot.yml/badge.svg)](https://github.com/accessone67/ee-media-archiver/actions/workflows/archive-snapshot.yml)

Automaatne lahendus Eesti veebiväljaannete arhiveerimiseks
[Internet Archive'i Wayback Machine'i](https://web.archive.org/). Projekt on
loodud jooksutamiseks **otse GitHub Actions'is** – eraldi serverit, kohalikku
seadistust ega käsitsi käivitamist pole vaja.

## Kuidas see töötab

Repositooriumis olev töövoog käivitub ajastatult **iga 6 tunni tagant**
(vaikimisi) ja arhiveerib kõik `links.txt`-s loetletud veebilehed Wayback
Machine'i. Kogu protsess toimub GitHubi taristus ja on avaliku repositooriumi
puhul **tasuta**.

- Täisautomaatne ajastatud käivitus
- Automaatsed korduskatsed ajutiste tõrgete korral (rate-limit, serveri vead)
- Snapshoti valmimise kinnitus enne õnnestunuks märkimist
- Kattuvate jooksude vältimine

## Repositooriumi struktuur

| Fail | Kirjeldus |
|------|-----------|
| `links.txt` | Arhiveeritavad meediaväljaanded – iga rida üks URL. |
| `avalikud_asutused.txt` | Arhiveeritavad avaliku sektori kontaktlehed – iga rida üks URL. |
| `archive.sh` | Arhiveerimisskript (loeb mõlemat nimekirja). |
| `.github/workflows/archive-snapshot.yml` | Ajastatud arhiveerimise töövoog. |
| `.github/workflows/keepalive.yml` | Hoiab ajastatud töövoo aktiivsena. |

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
meelega.** Ava lihtsalt PR, kus `links.txt` on täiendatud.

## Märkused

- Ajastatud töövood võivad GitHubis peatuda, kui repositooriumis pole 60 päeva
  jooksul toimunud ühtegi commit'i; `keepalive.yml` hoiab selle automaatselt
  aktiivsena.
- Mõned veebilehed suunavad ümber teisele aadressile – sel juhul salvestab
  Wayback Machine lõpliku (ümbersuunatud) URL-i.
