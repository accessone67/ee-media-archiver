# Kogutavad andmed ja kasutusjuhud

See leht kirjeldab kõiki andmekihte, mida projekt loob, ja näitab kuue
konkreetse stsenaariumi abil, kuidas neid uurivas ajakirjanduses ja
kodanikukontrollis kasutada.

## Arhiivi loodavad andmekihid

| Andmekiht | Mis see on? | Uuenemise sagedus | Kust saab? |
|---|---|---|---|
| **Waybacki hetketõmmised** | Täpsed, ajatembeldatud koopiad igast jälgitavast leheküljest Internet Archive'is. | 1× ööpäevas lehe kohta (jooksud 01:41, 09:41, 17:41 UTC) | Lingid leiad [STATUS.md](https://github.com/accessone67/eesti-veebiarhiveerija/blob/main/STATUS.md) ja Exceli tabelist. |
| **STATUS.md** | Inimloetav aruanne: kokkuvõte, muudatused, kõik lehed valdkondade kaupa, tõrked. | Pärast iga jooksu | [STATUS.md](https://github.com/accessone67/eesti-veebiarhiveerija/blob/main/STATUS.md) |
| **snapshots.csv** | Exceli-valmis tabel kõigi lehtede ja nende olekutega. | Pärast iga jooksu | [snapshots.csv](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/snapshots.csv) |
| **events.xml** | RSS/Atom voog sündmustest (kadunud, kolinud, taastunud lehed). | Pärast iga jooksu | [events.xml](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/events.xml) |
| **roster-muudatused.xml** | RSS-voog asutuste isikkooseisu muutustest (viited Waybackile ja originaalile). | Pärast iga jooksu | [roster-muudatused.xml](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/roster-muudatused.xml) |
| **ISIKKOOSEIS-MUUDATUSED.md** | Kumulatiivne inimloetav logi isikkooseisu muutustest. | Pärast iga jooksu | [ISIKKOOSEIS-MUUDATUSED.md](https://github.com/accessone67/eesti-veebiarhiveerija/blob/main/ISIKKOOSEIS-MUUDATUSED.md) |
| **status.json** | Masinloetav koondseis (arvud, kestus, aeg) edasiseks analüüsiks. | Pärast iga jooksu | [status.json](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/status.json) |
| **coverage.json** | Katvuse aruanne: URL-id põhikategooriate ja koondgruppide kaupa. | Pärast iga jooksu | [coverage.json](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/coverage.json) |

## snapshots.csv veergude kirjeldus

Exceli tabelis on 15 veergu. Siin on igaühe selgitus ja näidisväärtus.

| Veerg | Selgitus | Näidisväärtus |
|---|---|---|
| `nimekiri` | Millisest nimekirjast leht pärineb: põhinimekiri või kogukonna nimekiri. | `master.txt` |
| `kategooria` | Põhikategooria (nimekirja tippsektsioon), kuhu leht kuulub. | `Eesti avalik veeb` |
| `alarühm` | Alarühm nimekirjas, nt meedia, omavalitsus, ministeerium; media puhul sisaldab `Meedia`. | `Riik - Meedia - Üleriigilised uudisteportaalid` |
| `nimetus` | Inimloetav asutuse või väljaande nimi. | `Riigikohus` |
| `url` | Algne jälgitav aadress. | `https://www.riigikohus.ee/et/kontaktid` |
| `final_url` | Lõplik aadress pärast kõiki ümbersuunamisi; kui ümbersuunamisi pole, on sama mis `url`. | `https://www.riigikohus.ee/et/kontaktid` |
| `umbersuunamine` | Kas `url` ja `final_url` erinevad: `jah` või `ei`. | `ei` |
| `olek` | Lehe hetkeseis: `Värskelt salvestatud` (viimane edukas koopia on noorem kui 24 h), `Eelmine koopia` (viimane edukas koopia on vanem kui 24 h), `Järjekorras`, `Ajutine tõrge` või `Ootel`. | `Värskelt salvestatud` |
| `ajatempel_eesti` | Viimase koopia aeg Eesti kohalikus ajas. | `07.12.2026 08:38 EET` |
| `ajatempel_utc` | Sama aeg UTC ISO-vormingus. | `2026-12-07T06:38:00Z` |
| `ava_koopia_url` | Otselink täpsele salvestatud koopiale. | `https://web.archive.org/web/20261207063800/https://www.riigikohus.ee/et/kontaktid` |
| `vordle_muudatusi_url` | Link Wayback Machine'i muudatuste vaatesse, kus näeb lisatud ja kustutatud sisu. | `https://web.archive.org/web/changes/https://www.riigikohus.ee/et/kontaktid` |
| `ajalugu_url` | Link kõigile selle lehe salvestatud hetkedele. | `https://web.archive.org/web/*/https://www.riigikohus.ee/et/kontaktid` |
| `onnestumine_protsent` | Lehe ajalooline õnnestumise määr protsentides (õnnestunud arhiveerimiskatsed / katsed). Tühi, kui katseid veel pole. | `100` |
| `onnestumine` | Sama määr loetaval kujul: protsent ja sulgudes `õnnestunud/katsed`. | `100% (3/3)` |

## Kuus uuriva ajakirjanduse ja kodanikukontrolli kasutusjuhtu

### Juhtum 1 — Ametnike ja nõunike vaiksete lahkumiste tuvastamine

- **Eesmärk:** avastada, kui asutuse kontakt- või struktuurilehelt kaob mõni
  ametnik, nõunik või osakond ilma avaliku selgituseta.
- **Fail/vaade:** [STATUS.md](https://github.com/accessone67/eesti-veebiarhiveerija/blob/main/STATUS.md) ja iga lehe link *Võrdle muudatusi*.
- **Sammud:** otsi asutuse nimi → ava *Võrdle muudatusi* → vaata kollasega
  märgitud kustutatud ridu → märgi üles, kes ja millal kadus → võrdle varasema
  koopiaga.

### Juhtum 2 — Meediaväljaannete esilehtede ja kriisikajastuse võrdlemine

- **Eesmärk:** näidata tagantjärele, kuidas väljaanne mõnd teemat või kriisi
  kajastas ja kuidas pealkirjad või rõhuasetused ajas muutusid.
- **Fail/vaade:** Exceli tabel [snapshots.csv](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/snapshots.csv) ja *Ajalugu*-lingid.
- **Sammud:** filtreeri `kategooria` järgi meedia → ava huvipakkuva
  väljaande *Ajalugu* link → vali kaks erineva kuupäevaga koopiat → võrdle
  esilehe pealkirju ja ülesehitust.

### Juhtum 3 — Riigiasutuste ja omavalitsuste domeenireformide jälgimine

- **Eesmärk:** tuvastada, millal asutus vahetas veebiaadressi, milline on vana ja
  uus aadress ning kas ümbersuunamine säilib.
- **Fail/vaade:** Exceli tabel ja automaatne voog
  [events.xml](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/events.xml).
- **Sammud:** filtreeri veergu `umbersuunamine` väärtusega `jah` või telli
  voog ja jälgi teavitusi tüübiga `REDIRECT_CHANGED` → võrdle veerge `url` ja
  `final_url` → salvesta mõlemad koopiad.

### Juhtum 4 — Arhiivirobotit blokeerivate avalike asutuste kaardistamine

- **Eesmärk:** leida avaliku sektori lehed, mis on arhiveerijale kättesaamatud
  (tulemüürid, robotitele seatud piirangud), ja hinnata seeläbi asutuste
  läbipaistvust.
- **Fail/vaade:** Exceli tabel [snapshots.csv](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/snapshots.csv) ja [STATUS.md](https://github.com/accessone67/eesti-veebiarhiveerija/blob/main/STATUS.md).
- **Sammud:** filtreeri `olek` väärtusega `Ajutine tõrge` → kogu nimekiri
  asutustest → kontrolli STATUS.md tõrgete tabelist põhjuseid (näiteks 403 või
  robots.txt) → koosta kokkuvõte, millised asutused on raskesti kontrollitavad.

### Juhtum 5 — Kadunud lehtede ja õiguslike piirangute avastamine ning varasema seisu taastamine

- **Eesmärk:** tuvastada, et avalik leht on kustutatud või õigusliku piiranguga
  (HTTP 451) kättesaamatuks muudetud, ning taastada varasem sisu.
- **Fail/vaade:** [STATUS.md](https://github.com/accessone67/eesti-veebiarhiveerija/blob/main/STATUS.md) tõrgete jaotis ning *Eelmine koopia* lingid.
- **Sammud:** ava STATUS.md jaotis *Hetkel kättesaamatud või aegunud lehed* →
  leia leht ja selle põhjus (näiteks *Õiguslik piirang (451)*) → klõpsa
  *Ava eelmine koopia*, et näha, mis seal varem oli.

### Juhtum 6 — Teabenõuete (AvTS) ettevalmistamine, kui teave on eemaldatud

- **Eesmärk:** esitada asutusele täpne ja tõenduspõhine teabenõue, kui veebilehelt
  on eemaldatud avalik teave.
- **Fail/vaade:** arhiivikoopia püsiaadress koos ajatempliga.
- **Sammud:** ava lehe *Võrdle muudatusi* või *Eelmine koopia* → kopeeri püsiv
  Waybacki aadress ja ajatempel → koosta teabenõue, viidates sõltumatule
  arhiivikoopiale (valmis mall on lehel
  [Viitamine ja tõendatavus](Viitamine-ja-toendatavus)).

---

Projekti andmete kogumise ja talletamise õiguslik alus (Avaliku teabe seadus)
on selgitatud lehel [Õiguslik alus (AvTS)](Oiguslik-alus-AvTS).
