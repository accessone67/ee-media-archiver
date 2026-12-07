# Turvalisus

See dokument kirjeldab, kuidas selles projektis turvaprobleemidest teavitada
ning millised on projekti turvapõhimõtted.

## Turvaprobleemist teavitamine

Kui leiad turvaprobleemi, palun **ära avalda seda avaliku issue'na**.

Kasuta GitHubi privaatset teavitamist:

**Security → Report a vulnerability → Private vulnerability reporting**

või saada kirjeldus otse repositooriumi omanikule. Teavitus peaks sisaldama:

- probleemi kirjeldus,
- võimalusel reprodutseerimise sammud,
- mõju ulatus.

Vastan nii kiiresti kui võimalik ja kinnitan paranduse enne avalikustamist.

## Mis on turvaprobleemi ulatuses

- Skriptide (`archive.sh`, `dedupe.sh`) vead, mis võimaldavad volitamata
  muudatusi repositooriumis või tundlike andmete leket.
- Saladuste (`IA_ACCESS_KEY`, `IA_SECRET_KEY`) lekkimine repositooriumi kaudu.
- Töövoo seadistuse vead, mis laiendavad õigusi üle vajaliku.

## Mis on väljaspool ulatust

- Internet Archive'i / Wayback Machine'i kättesaadavus või nende teenuste vead.
- Kolmandate osapoolte veebilehtede sisu või käitumine.
- GitHub Actions'i platvormi enda probleemid.
- Aegunud linkide olemasolu nimekirjades (need kommenteeritakse automaatselt
  välja ja neid proovitakse hiljem uuesti).

## Turvapõhimõtted

- **Saladusi ei hoita repositooriumis** – IA võtmed on ainult GitHub Secrets'is
  ja neid ei logita ega kirjutata ühtegi faili.
- **Minimaalsed õigused** – arhiveerimistöövoog kasutab ainult
  `contents: write` (automaatne uuendus: `STATUS.md`, `state/`, `exports/` ja
  nimekirjad) ning `issues: write` (HTTP 401 automaatne teavitus). Teised
  töövood piiravad õigused oma töö minimaalselt vajalikuni.
- **Kogukonna sisend on piiratud** – välised panused lisatakse üksnes
  `community.txt` andmefaili ning pull requestid vaadatakse enne merge'imist üle.
- **Skript ei käivita välist koodi** – see töötleb ainult URL-ide nimekirju ja
  suhtleb üksnes `web.archive.org` API-ga.
