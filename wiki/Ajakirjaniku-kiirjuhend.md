# Ajakirjaniku kiirjuhend

See juhend on mõeldud toimetustele, uurijatele ja faktikontrollijatele, kes
vajavad kiiret ja usaldusväärset viisi kontrollida, mida mõni avaliku sektori
asutuse või meediaväljaande leht varem näitas. Kõik töövood eeldavad vaid
veebilehitsejat ja tavalist tabelitarkvara (Excel, Google Sheets või
LibreOffice).

> 🌐 **Kiireim viis alustada:** ava veebivaade
> [accessone67.github.io/eesti-veebiarhiveerija](https://accessone67.github.io/eesti-veebiarhiveerija/) –
> kolmes vahekaardis (**Arhiiv · Muutused · Statistika**): otsi ja filtreeri lehti,
> sirvi neid alagruppide kaupa, vaata vahekaardilt **Muutused** viimaseid
> isikkooseisu muutusi ning laadi vaade alla CSV-na (**⬇ CSV**).

## Töövoog 1 — Vaiksete muudatuste ja kustutamiste leidmine 2 minutiga

1. **Ava reaalajas aruanne:** mine aadressile
   [STATUS.md](https://github.com/accessone67/eesti-veebiarhiveerija/blob/main/STATUS.md).
   See on alati ajakohane ülevaade kõigist jälgitavatest lehtedest.
2. **Otsi asutust:** vajuta **Ctrl + F** (Windows) või **Cmd + F** (Mac) ja
   kirjuta asutuse nimi – näiteks *Riigikohus*, *Võru Instituut* või *KEMIT*.
3. **Ava "Võrdle muudatusi":** leitud rea juurest klõpsa lingil **Võrdle
   muudatusi**. See viib sind Wayback Machine'i muudatuste vaatesse aadressil
   `https://web.archive.org/web/changes/...`.
4. **Loe värvikoode:** Wayback Machine näitab, kuidas leht ajas muutus:
   - **Sinine** = lisatud tekst (midagi on lehele juurde tulnud),
   - **Kollane** = kustutatud tekst (midagi on lehelt eemaldatud).

Nii avastad mõne minutiga, kui kontaktide nimekirjast on kadunud ametnik, teatest
on eemaldatud lõik või struktuuri kirjeldust on vaikselt muudetud.

## Töövoog 2 — Töö Excelis ja Google Sheetsis (snapshots.csv)

1. **Laadi alla tabel:** ava
   [snapshots.csv](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/snapshots.csv).
   Fail on **UTF-8 BOM-kodeeringus**, mistõttu avaneb see otse Windowsi Excelis
   ja kõik täpitähed (ä, ö, ü, õ) kuvatakse korrektselt – midagi eraldi seadistada
   pole vaja.
2. **Google Sheetsis:** vali **File → Import → Upload** ja lisa allalaaditud
   fail. Eraldajaks vali **comma** (koma), et veerud läheksid õigetesse
   lahtritesse.
3. **Filtreeri valdkondi:** märgi päiserida ja vali **Data → Create a filter**
   (Google Sheets) või **Data → Filter** (Excel). Veeru `kategooria` järgi saad
   välja filtreerida näiteks kõik vallad, kõik ministeeriumid või ainult
   meedia.
4. **Leia aegunud või tõrkunud lehed:** filtreeri veergu `olek` väärtustega
   *Ajutine tõrge* või *Eelmine koopia*. Need on lehed, mis pole viimasel ajal
   uuendunud või mille värske salvestus ebaõnnestus.
5. **Leia kolinud aadressid:** filtreeri veergu `umbersuunamine` väärtusega
   *jah* – need on lehed, mille algne aadress suunab nüüd mujale. Võrdle veerge
   `url` ja `final_url`, et näha vana ja uut aadressi kõrvuti.

## Töövoog 3 — Toimetuse automaatne vihjevoog (events.xml)

Projekt avaldab muudatustest automaatse voo, mida saab tellida tavalise
uudistelugejaga. Voog teavitab sind ise, kui mõni leht **kaob** (kadunud),
**kolib** (ümber suunatud) või **taastub** (taas tööle hakkab) – pole vaja ise
aruannet pidevalt avada.

Voo aadress:

```
https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/events.xml
```

**Feedly:** klõpsa **+ Add Content** → kleepi ülaltoodud aadress → **Follow**.

**Inoreader:** klõpsa **Subscribe** → kleepi aadress → **Enter** → **Subscribe**.

**Thunderbird:** loo uus **Feed-konto** (Blogs & News Feeds) → kleepi aadress →
salvesta. Voo uudised ilmuvad Thunderbirdi kausta nagu tavalised e-kirjad.

**Slack:** lisa tööruumi mõni RSS-rakendus (nt *RSS* app) ja käivita käsk
`/feed subscribe https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/events.xml`.

Voo teavitustel on kolm peamist tüüpi:

| Teavituse tüüp | Mida see tähendab? |
|---|---|
| `COMMENTED_OUT` – leht kadus | Leht on korduvalt ebaõnnestunud ja süsteem on selle ajutiselt pausile pannud. Varasem koopia on endiselt alles. |
| `REDIRECT_CHANGED` – leht kolis | Lehe aadress hakkas suunama mujale – võib viidata domeenireformile, ümberkorraldusele või lehe sulgemisele. |
| `RECOVERED` – leht taastus | Varem kadunud leht hakkas jälle tööle ja arhiveeriti uuesti. |

## Töövoog 4 — Kuidas tõlgendada STATUS.md märgiseid

Reaalajas aruandes on igal lehel olekut tähistav ikoon:

| Ikoon | Tähendus |
|---|---|
| 🟢 | **Värskelt salvestatud** – viimane edukas koopia on noorem kui 24 h; link avab täpse koopia. |
| 🟡 | **Eelmine kehtiv koopia** – viimane edukas koopia on vanem kui 24 h (või värsket salvestust ei õnnestunud teha); varasem töötav koopia on alles. |
| ⏳ | **Järjekorras** – leht ootab käesolevas jooksus arhiveerimist. |
| 🔴 | **Ajutine tõrge** – leht ei vastanud viimasel kontrollil; lehte sellepärast ei kustutata. |
| 🕒 | **Üle 3 päeva ilma uue koopiata** – leht pole ammu värskendunud; võib vajada tähelepanu. |
| ↪️ | **Ümber suunatud** – leht suunab nüüd teisele aadressile. |
| ⏸️ | **Ajutiselt peatatud** – leht on pikalt katki ja pausil; süsteem proovib seda hiljem automaatselt uuesti. |

> 💡 **Nõuanne:** iga lehe juures on kolm linki – **Ava koopia** (täpne
> salvestatud versioon), **Võrdle muudatusi** (mis ja millal muutus) ning
> **Ajalugu** (kõik salvestatud hetked). Alusta alati lingist *Võrdle muudatusi*,
> kui soovid näha, mis täpselt muutus.

## Töövoog 5 — Isikkooseisu muudatuste jälgimine (uued, lahkunud, ametikoha muutused)

Projekt tuvastab automaatselt, kui mõne asutuse **isikkooseis** (kontaktide/
personali nimekiri) on kahe arhiveeritud koopia vahel muutunud – keegi lisandus,
lahkus või vahetas ametikohta. Tulemus on kumulatiivne logi ja RSS-voog:

1. **Vaata logi:** ava
   [ISIKKOOSEIS-MUUDATUSED.md](https://github.com/accessone67/eesti-veebiarhiveerija/blob/main/ISIKKOOSEIS-MUUDATUSED.md).
   Iga kirje näitab asutust, muutuse tüüpi (**koosseis** või **ametikohad**),
   isikute arvu (enne → pärast) ning linke arhiveeritud koopiatele ja
   originaallehele.
2. **Telli RSS:** lisa uudistelugejasse voog
   [roster-muudatused.xml](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/roster-muudatused.xml)
   – samad teavitused jõuavad sinuni automaatselt (tellimise sammud on ülal
   Töövoog 3 juures).
3. **Kontrolli muutust:** ava logis link **„pärast“** ja võrdle seda lingiga
   **„enne“** – need viivad kahele Wayback Machine'i koopiale, mille vahel
   muutus toimus.

> ℹ️ Logi ei salvesta nimesid ega ametikohti – ainult asutuse nime, arve ja
> viiteid. Et näha, kes täpselt muutus, ava Waybacki koopiad ja võrdle neid.
