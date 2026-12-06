# Wayback arhiveerija (tasuta, automaatne)

[![Wayback arhiveerimine](https://github.com/accessone67/ee-media-archiver/actions/workflows/archive-snapshot.yml/badge.svg)](https://github.com/accessone67/ee-media-archiver/actions/workflows/archive-snapshot.yml)

GitHub Actions'il põhinev projekt, mis arhiveerib `links.txt` failis loetletud
veebilehed **Internet Archive'i Wayback Machine'i** (Save Page Now / SPN2 API)
iga 6 tunni tagant – **täiesti tasuta**.

## Kuidas see töötab?

1. GitHub Actions käivitab töövoo `archive-snapshot.yml` iga 6 tunni tagant
   (00:00, 06:00, 12:00, 18:00 UTC; ajastus on seadistatav failis).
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

## Töökindlus- ja turvaseaded

Skript on optimeeritud tulemuse, mitte kiiruse jaoks:

- **Rahulik tempo** – iga eduka päringu vahel ootab `DELAY` sekundit
  (vaikimisi 30 s), et vältida rate-limit'i.
- **Automaatsed korduskatsed** – ajutiste tõrgete korral (HTTP 429, 5xx
  sh 520, ühenduse viga 000) proovitakse uuesti kuni `MAX_RETRIES` korda
  (vaikimisi 5) **eksponentsiaalse taganemise + jitter'iga**.
- **Snapshoti kinnitus** – pärast esitamist kontrollib skript status-API
  (`/save/status/<job_id>`) kaudu, et snapshot on päriselt valmis, mitte
  lihtsalt järjekorda võetud.
- **Ohutusfilter** – ainult `http(s)://` URL-id arhiveeritakse; vigased read
  jäetakse vahele.
- **Ajalimiit** – iga päring katkestatakse `CURL_TIMEOUT` (120 s) pärast.
- **Kattuvate jooksude kaitse** – töövoos on `concurrency` seade, nii et
  ajastatud ja käsitsi jooks ei käi kunagi korraga.
- **Töövoo ajalimiit** – `timeout-minutes: 180` hoiab ära lõputult rippuva jooksu.

Kõiki väärtusi saab muuta keskkonnamuutujatega:

| Muutuja | Vaikimisi | Kirjeldus |
|---------|-----------|-----------|
| `LINKS_FILE` | `links.txt` | Linkide fail. |
| `DELAY` | `30` | Paus (s) edukate päringute vahel. |
| `MAX_RETRIES` | `5` | Korduskatsete arv ühe lingi kohta. |
| `BACKOFF_BASE` | `30` | Korduskatse taganemise algus (s). |
| `CURL_TIMEOUT` | `120` | Ühe päringu ajalimiit (s). |
| `STATUS_POLL_INTERVAL` | `15` | Status-kontrolli intervall (s). |
| `STATUS_MAX_WAIT` | `600` | Maks. ooteaeg, kuni snapshot valmib (s). |

Näide töövoos või käsurealt:

```bash
DELAY=60 MAX_RETRIES=7 bash archive.sh
```

## Märkused

- Anonüümsed päringud võivad saada HTTP 429/520; autenditud päringud
  (IA võtmetega) on stabiilsemad ja kõrgema rate-limit'iga.
- Kui mõni URL ebaõnnestub, lõpeb töövoog veaga (nähtav GitHubi logis ja
  teavitustes). Soovi korral saab `archive.sh` lõpust ebaõnnestumise
  `exit 1` eemaldada.
