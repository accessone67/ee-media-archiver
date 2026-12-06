# Wayback arhiveerija (tasuta, automaatne)

[![Wayback arhiveerimine](https://github.com/accessone67/ee-media-archiver/actions/workflows/archive-snapshot.yml/badge.svg)](https://github.com/accessone67/ee-media-archiver/actions/workflows/archive-snapshot.yml)

GitHub Actions'il põhinev projekt, mis arhiveerib `links.txt` failis loetletud
veebilehed **Internet Archive'i Wayback Machine'i** (Save Page Now / SPN2 API)
iga 24 tunni tagant – **täiesti tasuta**.

## Kuidas see töötab?

1. GitHub Actions käivitab töövoo `archive-snapshot.yml` iga päev kell 03:00 UTC
   (ajastus on seadistatav failis).
2. Skript `archive.sh` loeb URL-id failist `links.txt` ja saadab igaühe
   Wayback Machine'i arhiveerimisele.
3. Keepalive töövoog (`keepalive.yml`) teeb kaks korda kuus tühja commit'i,
   et GitHub ei peataks ajastatud töövoogu 60 päeva inaktiivsuse tõttu.

## Failid

| Fail | Kirjeldus |
|------|-----------|
| `links.txt` | Arhiveeritavad veebilehed – iga rida üks URL. |
| `archive.sh` | Arhiveerimisskript. |
| `.github/workflows/archive-snapshot.yml` | Igapäevane arhiveerimise töövoog. |
| `.github/workflows/keepalive.yml` | Hoiab ajastatud töövoo aktiivsena. |

## Paigaldamine

1. Loo GitHubis uus **avalik (public)** repositoorium (avalikul repol on
   GitHub Actions piiramatult tasuta).
2. Laadi selle kausta sisu repositooriumisse üles.
3. (Soovitatav) Lisa autentimisvõtmed, et vältida anonüümsete päringute
   rate-limit'i (HTTP 429):
   - Loo tasuta konto: https://archive.org
   - Genereeri S3 API võtmed: https://archive.org/account/s3.php
   - GitHubis: **Settings → Secrets and variables → Actions → New repository secret**
   - Lisa kaks saladust: `IA_ACCESS_KEY` ja `IA_SECRET_KEY`

## Linkide lisamine

Ava `links.txt` ja lisa iga veebileht uuele reale:

```txt
https://uudised.err.ee
https://postimees.ee
https://näide.ee/mingi-leht
```

- `#` alguses olevad read on kommentaarid.
- Soovitatav on kasutada `https://` eesliidet.

## Käsitsi käivitamine (testimiseks)

GitHubis: **Actions → Wayback arhiveerimine → Run workflow**.

Kohalikus arvutis:

```bash
bash archive.sh
```

## Märkused

- Anonüümsed päringud võivad saada HTTP 429/520; autenditud päringud
  (IA võtmetega) on stabiilsemad ja kõrgema rate-limit'iga.
- Kui mõni URL ebaõnnestub, lõpeb töövoog veaga (nähtav GitHubi logis ja
  teavitustes). Soovi korral saab `archive.sh` lõpust ebaõnnestumise
  `exit 1` eemaldada.
