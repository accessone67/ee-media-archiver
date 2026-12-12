# CHANGELOG

Kõik olulised muudatused selles projektis on kirjas selles failis.

Vorming järgib standardit [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/)
ning versiooninumbrid järgivad [Semantic Versioning 2.0.0](https://semver.org/spec/v2.0.0.html)
standardit.

## [Avaldamata]

### Muudetud

- **Ööpäevane arhiveerimistsükkel (kalendripäeva ankur)** – `archive.sh`
  arhiveerib nüüd iga lehe ööpäevas täpselt ühe korra. Tsükkel on ankurdatud
  UTC kalendripäevale (mitte libisevale 24 h aknale), nii et ükski leht ei jää
  triivi tõttu vahele isegi siis, kui nimekiri jookseb läbi kauem kui ööpäev.
  Jooks jätkab eelmise poolelijäänud tööst ("vanim-enne") ja lõpetab kohe, kui
  kõik lehed on 100% läbi proovitud; töövoog käivitub **3× ööpäevas**
  (`41 1,9,17 * * *`).
- **Rohelised snapid püsivad rohelisena 24 h** – uus `FRESH_WINDOW`
  (vaikimisi 86 400 s = 24 h). Aruanded ja GitHub Pagesi vaade loevad lehe
  "värskelt salvestatuks" (roheliseks) seni, kuni viimane edukas koopia on
  sellest aknast noorem – mitte ainult käesolevas jooksus tehtud. Nii ei lähe
  esimese jooksu snapid teise jooksu järel enam kohe kollaseks, kui nimekiri
  jaguneb mitme jooksu vahel.
- **Isikkooseisu tuvastus on nüüd jätkuv ja tõrkekindlam** –
  `detect_isikkooseis.py` jätab vahele lehed, mille praegune hetktõmmis on juba
  baasis (`roster-baseline.tsv`), ja võtab järgmises jooksus sealt edasi.
  `http_get` kordab ajutisi tõrkeid kasvava taganemisega ning `RateLimiter`
  sai kaitselüliti: pärast mitut järjestikust tõrget (nt Waybacki
  "Connection refused") tehakse pikem paus (vaikimisi 300 s), et mitte põletada
  kogu jooksu eelarvet maas oleva serveri pihta.
- **Isikkooseisu tuvastus kasutab API-võtit ja rahulikku päringutempot** –
  Wayback Machine soft-banib liiga kiire anonüümse kliendi (see paistab
  "Connection refused", error 111). Seetõttu saadab `detect_isikkooseis.py`
  nüüd IA `LOW`-autentimispäise (`IA_ACCESS_KEY` / `IA_SECRET_KEY` – samad
  võtmed, mida kasutab `archive.sh`) ja töövoog käivitab selle
  `--workers 1 --delay 4.0` (≈15 päringut/min). Võtmete puudumisel või
  aegumisel langeb skript automaatselt anonüümsele režiimile.
- **Jooks ei lähe enam punaseks väikese jääkpartii pärast** – `archive.sh`
  tervisekontroll (`exit 1`) käivitub nüüd ainult siis, kui KOGU aktiivne
  nimekiri vajas arhiveerimist ja ükski snapshot ei õnnestunud ega jäänud
  järjekorda. Kui vaid üksikud eelmiste jooksude jäägid ebaõnnestuvad ajutiselt
  (nt Waybacki rate-limit), jääb jooks roheliseks ja need lehed proovitakse
  järgmises jooksus uuesti. Lisaks logib `poll_capture_once` nüüd SPN2
  `status: error` põhjuse, et sellised juhtumid oleksid logist diagnoositavad.
- **Isikkooseisu tuvastus: curl-fallback, fail-fast ja nähtavad õnnestumised** –
  kui urllib saab Waybackilt `Connection refused` (error 111), proovib
  `detect_isikkooseis.py` nüüd sama päringut esimesel katsel **curl-iga** (sama
  transport, mida kasutab `archive.sh`) ning logib, kui curl läbi saab. Kui ka
  curl ebaõnnestub, **ei korrata katset ega jääda kaitselüliti pausile** –
  `Connection refused` on IP-bloki sümptom, mitte hetkeline kõikumine, nii et
  kasutud kordused põletasid varem kogu jooksu eelarve (üks jooks jõudis vaid
  31/785 leheni). Lisaks prindib skript nüüd iga õnnestunud lehe kohta
  `✓ <nimetus>`, sest varem olid logis näha ainult tõrked.
- **Isikkooseisu tuvastust ei tehta meediaväljaannetele** – `snapshots.csv`
  sai uue `alarühm` veeru ning `detect_isikkooseis.py` jätab vaikimisi vahele
  lehed, mille alarühm sisaldab `Meedia` (uudised, tele/raadio, ajakirjad).
  Meedia toimetus ei ole personalinimekiri, mida projekt jälgiks. Vajadusel
  saab meedia taas sisse lülitada lipuga `--include-media`.
- **Üks edukas tuvastusjooks lehe kohta ööpäevas (UTC kalendripäeva ankur)** –
  `detect_isikkooseis.py` jätab nüüd vahele lehed, millel on juba **täna**
  (UTC kalendripäev) üks edukas kontroll tehtud (baseline'i
  `viimane_kontroll_iso`) – sama kalendripäeva ankur nagu `archive.sh`
  arhiveerimistsüklis, mitte libisev 24 h aken. Lisaks kehtib sama hetktõmmise
  idempotentsus. Nii ei laeta juba tehtud lehti uuesti alla, kui töövoog käib
  päevas mitu korda.
- **Isikkooseisu tuvastuse töökindlus ja vaadeldavus** –
  `detect_isikkooseis.py` sai mitu täiendust: TLS-kätluse tõrked (nt
  "handshake operation timed out") ebaõnnestuvad nüüd kiiresti nagu
  `Connection refused`; HTTP 403 loetakse ajutiseks ja proovitakse uuesti;
  korduskatse taganemisele lisati jitter; iga lehe katsele kehtib ajaeelarve
  (vaikimisi 90 s); checkpoint salvestatakse nüüd ka aja järgi (iga 5 min,
  mitte ainult iga 25 lehe järel); CDX-tulemused pannakse vahemällu
  `state/roster-cdx-cache.tsv` (AINULT URL-id ja ajatemplid – isikuandmeid ei
  salvestata); lõpus trükitakse ja kirjutatakse GITHUB_STEP_SUMMARY-sse
  veatüüpide arvestus. Töövoog toetab nüüd ka valikulist `HTTPS_PROXY`/
  `HTTP_PROXY` secretit, et Wayback päringud ei läheks GitHubi datacenter-IP-lt.

### Lisatud

- **Autorluse tõend** – uus `AUTORLUS.md` (GPG-allkirjastatav autorlusdeklaratsioon,
  mis seob autori repositooriumiga) ja `verify_autorsus.sh` (kontrollib dokumendi
  GPG-allkirja ning commit'ide allkirju). Dokument on seotud `TEAVITUSED.md`,
  `README.md`, `LICENSE` ja `OIGUSLIK-ANALUUS.md`-ga.
- **Päästeameti täielik kontaktstruktuur** – `master.txt`-sse lisati Päästeameti
  kogu `/et/kontaktid/` üksuste puu (170 lehte: keskasutus, 4 päästekeskust,
  päästepiirkonnad, komandod ja PK-üksused) ning Häirekeskus.
- **Arhiveerimise sharding** – `archive.sh` toetab nüüd `SHARD_TOTAL` /
  `SHARD_INDEX` keskkonnamuutujaid, millega nimekiri jaotatakse
  deterministlikult (SHA-256 mod N) osadeks; töövoos on vastavad `shard_total` /
  `shard_index` `workflow_dispatch` sisendid.
- **Isikkooseisu muudatuste tuvastamine** – uus skript `detect_isikkooseis.py`
  käivitatakse automaatselt pärast Waybacki arhiveerimispipeline'i (`archive.sh`)
  lõppu. See võrdleb iga avaliku sektori lehe viimast arhiveeritud hetktõmmist
  eelmise õnnestunud hetktõmmisega **ainult Wayback Machine'i koopiate põhjal**
  (originaallehti ei külastata). Isikkooseisust arvutatakse sõrmejäljed
  (`koosseisu_sha`, `ametite_sha`) ja gitti salvestatakse ainult rüsid, isikute
  arvud ja viited – nimesid ega ametikohti ei salvestata.
- **`ISIKKOOSEIS-MUUDATUSED.md`** – kumulatiivne, inimloetav muudatuste logi
  (asutus, muutuse tüüp, isikute arv enne → pärast, lingid Waybacki koopiatele
  ja originaallehele). Vanu kandeid ei kustutata.
- **`exports/roster-muudatused.xml`** – RSS 2.0 voog isikkooseisu muudatustest,
  mida saab tellida tavalise RSS-lugejaga. Samuti masinloetav
  `exports/roster-muudatused.json` (kumulatiivne ajalugu).
- **`state/roster-baseline.tsv`** – lehe kaupa viimase hea seisu sõrmejälg
  (räsi + arv + viide), et võrdlus oleks kiire ja ei nõuaks iga päev ajaloo
  uuesti allalaadimist.
- **Isikkooseisu allalaadimine** – `detect_isikkooseis.py --workers N` laeb
  hetktõmmised vajadusel mitme lõimega (vaikimisi 1 ehk järjestikune).
  Globaalne lõimeturvaline `RateLimiter` hoiab Waybacki päringute vahel
  vähemalt `--delay` (vaikimisi 4,0 s ≈ 15 päringut/min), nii et serverit ei
  uputata; 429/soft-bani korral viivitus kasvab.
- **Baseline'i prügikoristus** – kui URL on `master.txt`/`community.txt`-st
  eemaldatud (kadunud ka `snapshots.csv`-st), eemaldatakse selle vananenud
  rida automaatselt `state/roster-baseline.tsv`-st.
- **`roster_extract.py`** – isikkooseisu sõrmejälje ekstraktor (kolm tasandit:
  struktuur, tabel, heuristika), mida kasutab `detect_isikkooseis.py`.
- Töövoog `archive-snapshot.yml` käivitab tuvastuse arhiveerimise järel
  eraldiseisva jobina (`detect-isikkooseis`) ja commitib
  `ISIKKOOSEIS-MUUDATUSED.md` koos isikkooseisu oleku- ja ekspordifailidega.
- `lint.yml` kontrollib nüüd ka Pythoni failide süntaksit.
- **AvTS õiguslik analüüs** – uus `OIGUSLIK-ANALUUS.md` (vastavushinnang
  Avaliku teabe seadusele) ning käsiraamatu leht `wiki/Oiguslik-alus-AvTS.md`
  (seotud külgriba ja avalehega). Viited lisati `README.md`-sse, `SECURITY.md`-sse
  ja `CONTRIBUTING.md`-sse ning `lint.yml` kontrollib nüüd uue lehe olemasolu.
- **Ametlike teavituste logi** – uus `TEAVITUSED.md` dokumenteerib projekti
  autori poolt asutustele saadetud vabatahtlikud teavitused (esimene:
  Kaitsepolitseiamet, 10.12.2026) ning sisaldab forkide/kloonide kohta käivat
  piirangut. Viide lisati `README.md`-sse.
- **Eemaldamistaotluse vorm** – uus issue-template
  `.github/ISSUE_TEMPLATE/eemaldamistaotlus.yml` isikuandmete, autoriõiguse või
  asutuse taotluse jaoks; kontakt ja kord lisati `SECURITY.md`-sse.
- **Katvuse aruanne** – uus skript `coverage_report.py` koostab `exports/coverage.json`
  ja terminali kokkuvõtte URL-idest põhikategooriate ja koondgruppide kaupa;
  käivitub automaatselt arhiveerimisjooksus (tulemus commititakse koos seisuga).
- **Ühiktestid** – `tests/` sisaldab nüüd 164 testi, mis katavad kõik komponendid:
  `archive.sh` (Bash puhtad funktsioonid + mockitud võrk), `detect_isikkooseis.py`,
  `roster_extract.py`, `coverage_report.py`, `site/index.html` (Node'i kaudu) ja
  `dedupe.sh`. CI töövoog `.github/workflows/test.yml` jooksutab need automaatselt.
- **SonarCloud koodiskanner** – uus `.github/workflows/sonarcloud.yml` ja
  `sonar-project.properties`; analüüsib Pythoni skripte igal pushil/PR-il.
  Nõuab GitHub Secret `SONAR_TOKEN` ja SonarCloud'is imporditud projekti.
- **Ruff (Pythoni linter)** – `lint.yml` jooksutab nüüd `ruff`-i
  (kriitilised reeglid E4/E7/E9 + F), mis leiab määratlemata nimed, kasutamata
  impordid ja muud pyflakes-vead.
- **Mypy (tüübikontroll)** – `lint.yml` jooksutab nüüd `mypy`-t kolme Pythoni
  skripti vastu; selle käigus parandati 10 reaalset tüübiviga
  (`str | None`, `bytes | None`, annotatsioonid, return-tüübid).
- **Testide katvus** – `test.yml` mõõdab nüüd katvust
  (`coverage.py` + `coverage report -m`).
- **Surnud linkide hoiatus** – uus töövoog `.github/workflows/dead-links-alert.yml`
  avab automaatselt GitHub Issue (silt `dead-links`), kui peatatud linkide arv
  ületab künnise (5), ja sulgeb selle, kui arv langeb alla künnise.
- **Kahtlaste tuvastuste ülevaade** – `detect_isikkooseis.py` renderdab nüüd
  `ISIKKOOSEIS-MUUDATUSED.md`-sse eraldi jaotise „Kahtlased tuvastused
  (käsitsi ülevaatus)", kus on tabelis kõik üle 50% hüppega (tõenäoliselt
  parseri-tõrge) kanded.
- **HMAC-räsimine (valikuline)** – `roster_extract.py` arvutab isikkooseisu räsid
  võtmega, kui keskkonnamuutuja `ROSTER_HMAC_KEY` on seatud; võtmeta jääb
  käitumine varasemaga samaks (vt `OIGUSLIK-ANALUUS.md` p 8.4).
- **GitHub Pages'i veebivaade** – uus `site/index.html` ning töövoog
  `.github/workflows/pages.yml`. Leht laeb andmed otse `main` haru ekspordifailidest
  (alati värske) ja pakub: debounce-otsingut, jagatavaid filtreeritud vaateid
  (URL-hash), sortimist nooltega, kiirfiltreid, suhtelist aega, pagineerimist,
  grupeeritud vaadet (master.txt hierarhia järgi) koos laienda/sulge-kõik-nuppudega,
  muutuste vaadet (isikkooseisu RSS + sündmuste voog), jooksude ajalugu
  (`state/archive-history.tsv`), peatatud linkide loendit (`state/archive-dead.tsv`),
  rea detailvaadet (sh stabiilsus ja tsitaadi kopeerimine), olekute jaotuse
  kokkuvõtet, filtri lähtestamist, jagatavaid vahekaarte (URL-hash `tab`/`view`),
  klikitavat katvuse graafikut, tume režiimi, CSV-eksporti, lingi kopeerimist,
  veergude peitmist, olekute legendi, meta-/OG-silte ja favicon'i ning
  RSS-/dokumentatsioonilinke.
- **archive.today peegeldus (valikuline)** – uus skript `mirror_archive_today.sh`
  saadab URL-id best-effort viisil archive.today-sse (mitteametlik sisestuspunkt;
  käsitsi käivitatav, ei mõjuta põhipipeline'i).
- **Avaliku sektori URL-ide laiendamine** – `master.txt`-sse lisati 71 uut
  avalikku URL-i kuues uues alarühmas: riigiosalusega äriühingud, HVA haiglad,
  riiklikud rakenduskõrgkoolid, keskvalitsuse portaalid/registrid, KOV-ide
  liidud ja maakondlikud arenduskeskused ning riigi kultuuriasutused ja mõttekojad.
- **Politsei- ja Piirivalveameti kontaktide puu** – `master.txt`-s asendati
  senine üksik PPA kontaktide kirje terve `/et/kontaktid/` struktuuriüksuste
  puuga (324 lehte: 4 prefektuuri ning nende jaoskonnad, bürood, talitused ja
  grupid). Teenistujate (`/ametnik/*`) lehed jäeti nimekirjast välja.
- **Paralleelne arhiveerimine** – `archive.sh` hoiab nüüd korraga lennus kuni
  `PARALLEL` (vaikimisi 10) SPN2 capture-tööd: esitab uue URL-i iga `DELAY`
  järel ning pollib kõiki lennus olevaid töid mittelblokeerivalt, kuni need
  valmivad. Lehe salvestamise ooteaeg kattub teiste lehtedega, mis kiirendab
  jooksu umbes 5× (657 URL-i ≈ 1 tund varasema 3,5–5 tunni asemel). Uued
  funktsioonid `submit_capture`, `poll_capture_once`, `record_result`;
  `archive_url` säilib sünkroonse variandina.
- **Ajutiste tõrgete taastamiskatse** – jooksu lõpus proovitakse üks kord uuesti
  URL-e, mis ebaõnnestusid ajutisel põhjusel (taristuviga, rate-limit,
  pending-timeout); püsivaid linkivigu (`error:not-found` jne) ning
  tulemüüri/`robots.txt` blokeeringuid uuesti ei proovita. Õnnestumisel
  kustutatakse eelmine tõrkekanne ja leht kuvatakse aruandes värskena.
- **`STATUS.md` kahetasemeline hierarhia** – `Avaliku sektori asutused` ja
  `Meediaväljaanded` on nüüd jaotatud temaatilistesse koondgruppidesse
  (pesastatud `<details>` plokid); iga koondgrupi päis näitab koondolekut ja
  loendurit (`— 🟢 X / Y värskendatud`). Nimekirjades mainimata alakategooriad
  paigutatakse põhiploki lõppu koondgruppi „Muud allikad".
- **`master.txt` koondgrupi pealkirjad** – nimekiri toetab nüüd kolme taset:
  `# ===== Põhikategooria =====`, `# === Koondgrupp ===` ja `# Alakategooria`.
  `master.txt` sorteeriti ümber nii, et `Avaliku sektori asutused` on esimene ja
  `Meediaväljaanded` teine; PPA duplikaatpealkiri liideti üheks ja PPA allüksused
  jäävad selle kategooria alla. Koondgrupid loetakse otse `master.txt`-st
  (`URL_COHORT`) – eraldi kaardistust skriptis enam ei ole.
- **`Meediaväljaanded` viimaseks** – uus seadistus `PRIORITY_LAST_CATEGORIES`
  (vaikimisi `Meediaväljaanded`) töötleb määratud kategooriad järjekorras
  viimastena, nii et avaliku sektori (juriidiliselt olulisemad) lehed saavad
  esmajärjekorras arhiveeritud.
- **Aruanderežiim `REPORT_ONLY`** – `REPORT_ONLY=1` taasesitab ainult
  `STATUS.md` olemasolevatest `state/` andmetest ilma arhiveerimiseta ega
  olekufailide muutmiseta; `RUN_OK_SEED_FILE` võimaldab taastada „värskendatud"
  oleku viimasest jooksust.

### Muudetud

- **`master.txt` hierarhiline ümberstruktureerimine** – kogu nimekiri on nüüd
  kahe juurharu (`Riik` ja `Maakonnad`) all, sorteeritud riigi
  toimepidevuse/julgeoleku vaatest kahanevalt; politsei prefektuurid on
  prefektuurikeskuste maakondades, PPA staap ja Päästeamet on riigi harus.
- **Arhiveerimise ajakava 4× ööpäevas** – cron `41 1 * * *` →
  `41 1,7,13,19 * * *`; `SCHEDULE_HOURS_UTC` = `1,7,13,19`. Iga jooks jätkab
  suure nimekirja korral "vanim-enne" järjekorrast, kuhu eelmine jooks
  ajapiirangu tõttu pooleli jäi.
- **Kategooria „Meediaväljaanded“ → „Meedia“** – üleriigiline meedia on nüüd
  `Riik - Meedia` alarühmana; `PRIORITY_LAST_CATEGORIES` vaikeväärtus on `Meedia`.
- **Veebivaade struktureeritud ümber ja täiustatud kasutajamugavuseks**: kolm
  vahekaarti (**Arhiiv · Muutused · Statistika**), kompaktne näitajate riba,
  kleepuv filtri-/otsingurida ja eemaldatud tabeli sisemine kerimisriba; lisatud
  alagruppide filter (optgroup'idega) ning kolmetasandiline grupeeritud vaade
  (valdkond → koondgrupp → alagrupp), kus politsei lehed rühmitatakse prefektuuri
  (piirkonna) järgi; asutuse nimi on klikitav link, veerg „Kategooria" asendatud
  veeruga „Alagrupp" ning eemaldatud üleliigne „Nimekiri" veerg; muutused
  grupeeritakse kuupäevade järgi; korrastatud jaluse linkide veerud; lisatud
  „tagasi üles" nupp ja mobiilne horisontaalkerimine.
- **Ajakava järelevalve tagab nüüd 24-tunnise garantii** –
  `schedule-watchdog.yml` ei vaata enam pelgalt viimase jooksu vanust (künnis
  13 h), vaid loeb cron'i otse `archive-snapshot.yml`-st ja kontrollib, kas
  viimase ajastatud aja möödudes (pluss 2 h armuaeg) on mõni jooks tegelikult
  käivitunud. Kui ajastatud jooks jäi vahele, käivitab see asendusjooksu
  `workflow_dispatch`-iga ~1–2 tunni jooksul – mitte alles järgmisel päeval.
  Varukäivitus ja nähtav hoiatus rakenduvad ka siis, kui edukast jooksust on
  möödas üle 30 h (katab ebaõnnestunud jooksud). `stale_after_hours` sisend
  asendati sisenditega `grace_minutes` (vaikimisi 120) ja `stale_data_hours`
  (vaikimisi 30).
- `archive.sh` päises ja dokumentatsioonis kajastatakse, et 6 järjestikust
  ebaõnnestumist tähendab nüüd ~6 päeva (24 h intervall), mitte ~3 päeva.
- `STATUS.md` kiirtööriistade tabelisse lisati lingid isikkooseisu muudatuste
  logile ja RSS-voo.
- Wiki käsiraamatusse lisati leht „Isikkooseisu muudatuste jälgimine“ ja
  uuendati külgriba.
- **`archive.sh` läbilaske seadistusi kiirendati** – autenditud `DELAY` 8 → 5 s
  ning `STATUS_MAX_WAIT` 300 → 180 s, et vähendada kinni jäänud tööde ooteaega.
- **Isikkooseisu tuvastus on timeoutikindel** – `detect_isikkooseis.py` sai
  sisemise ajapiirangu `--max-runtime` (vaikimisi 1500 s), perioodilise
  checkpoint-salvestuse (`--checkpoint-interval`), SIGTERM/SIGINT-käsitleja
  graatsiliseks lõpetamiseks osaliste tulemuste säilitamisega ning lühemad
  võrguajad (`--timeout` 40 → 20 s, korduskatsed 3 → 2). Töövoog teavitab nüüd
  tuvastuse ebaõnnestumisest sildiga `detect-failed` Issue ning sulgeb selle
  taastumisel.

### Parandatud

- **`archive.sh` HTML/XML eskeipimine** – `html_escape` ja `xml_escape` ei
  maskeerinud `<`, `>`, `"` ega `'` õigesti (bash'i `${var//&/&lt;}` tõlgendas
  `&` asenduses „sobiva osa" asemel); nüüd kasutatakse `\&`, mistõttu väljund
  on korrektne HTML/XML (nt `<` → `&lt;`).
- **`roster_extract.py` faili sulgemine** – `extract()` avas faili ilma seda
  sulgemata (ResourceWarning); nüüd kasutab kontekstihaldurit.
- **Veebipuu orvukategooria „Avaliku sektori asutused“** – `site/index.html`
  normaliseerib URL-e (`www.` eesliide, päringuosa) ja seob arhiivikirjed
  `master.txt` alagruppidega ka nime järgi; varasemad 7 orbu (Õiguskantsler,
  Rahandusministeerium, Päästeamet, ELVL, Lennuakadeemia, Lõuna-Eesti Haigla,
  Hiiumaa Haigla) kuvatakse nüüd õigetes alagruppides (0 orbu).
- **RSS `<description>`** saadeti varem topelt-eskeituna (feed-lugeja näitas
  tooreid HTML-silte). Nüüd on kirjeldus päris HTML, dünaamilised väärtused
  (nimed, URL-id) eskeitakse eraldi.
- **Kahtlaste tuvastuste kuhjumine** – `KAHTLANE` kanded ei lähe enam
  kumulatiivsesse ajalukku (iga jooks oleks lisanud uue kirje uue snapshoti
  ajatempliga); alles jääb ainult viimane seis URL-i kohta (`hoiatused`).
- **Rikutud ajaloo kaitse** – kui `roster-muudatused.json` on vigane, tehakse
  sellest varukoopia (`.corrupt`) ega kirjutata ajalugu vaikselt üle.
- **URL-i fragment** (`#...`) eemaldatakse CDX päringust ja toorlaadimisest,
  et fragmendiga lehed (nt Eesti Kunstimuuseum) leiaksid eelmise hetktõmmise.
- **Prügikoristuse kaitse** – baseline'i ei tühjendata, kui `snapshots.csv` on
  tühi/vigane.
- **Vigaste kuupäevade kaitse** – `safe_parse_utc()` ei lase käsitsi rikutud/
  pärandajaloo vigasel kuupäeval tervet renderdamist kokku kukkuda.
- **Pakkimisviiside tugi** – lisaks gzip-ile toetatakse ka zlib/deflate'i ning
  tuvastatakse Waybacki „temporarily unavailable" vealehed.
- **Hoiatuskirjete prügikoristus** – ka `hoiatused` kirjetest eemaldatakse URL-id,
  mida enam ei jälgita.
- **Isikkooseisu tuvastus on nüüd omaette job** – `detect_isikkooseis.py`
  jookseb töövoos eraldiseisva `detect-isikkooseis` jobina (mitte enam
  `archive` jobi sammuna), nii et aeglane võrk ega tuvastuse ebaõnnestumine ei
  tarbi enam arhiveerimisjobi 350-minutilist eelarvet ega takista
  arhiveerimistulemuste commit'imist. Job laeb enne tuvastust haru värskeima
  tipu (sh arhiveerimisjobi värske `exports/snapshots.csv`) ning `timeout 1800`
  koos `continue-on-error`-ga tagab, et tuvastus jääb parimal juhul tehtavaks
  ja osalised tulemused commititakse ikkagi.
- **Tuvastus ei lõhu enam arhiveerimistöövoo tulemust** – `detect-isikkooseis`
  jobil on nii sammu- kui jobi-taseme `continue-on-error: true`: isegi kui
  tuvastus või selle commit/push ebaõnnestub, jääb töövoo lõpptulemus
  roheliseks (arhiveerimine on ju õnnestunud) ning `schedule-watchdog` ei
  hakanud valesti „arhiveerimine ebaõnnestus" hoiatust näitama.
- **Tuvastus loeb alati värskeimat andmestikku** – lisaks `checkout` `ref`-ile
  teeb `detect-isikkooseis` job veel eraldi `git fetch` + `git reset --hard`
  haru tippu, nii et arhiveerimisjobi just pushitud `exports/snapshots.csv`
  ei jääks (harvaesineva viite hilinemise tõttu) vanaks.
- **Aatomi(järgne) failikirjutus tuvastuses** – `ISIKKOOSEIS-MUUDATUSED.md` ja
  `exports/roster-muudatused.xml` kirjutatakse nüüd esmalt `.tmp`-faili ja
  vahetatakse `os.replace`-ga kohale (nagu baseline ja JSON juba varem), nii
  et `timeout 1800` SIGTERM ei jäta maha poolikuid faile, mida commit-etapp
  pimedalt pushiks.
- **Tuvastuse ootamatu vea kaitse** – `detect_isikkooseis.py` peamine lõim
  püüab nüüd ootamatu erindi, trükib jälje + GitHub Actionsi `::error::`
  annotatsiooni ning väljub nullist erineva koodiga (osalised, juba
  aatomiliselt kirjutatud tulemused commititakse töövoos ikkagi).
- **Järelevalve ei kirjuta STATUS.md-i arhiveerimisjooksu ajal** –
  `schedule-watchdog.yml` jätab hoiatusriba commit'i vahele, kui arhiveerimis-
  jooks parasjagu käib, vältides kahe töövoo rebase-konflikti samal
  `STATUS.md` failil; riba kirjutatakse järgmisel tunnijooksul lõpliku seisu järgi.
- **Artefaktid varundatakse ka katkestatud jooksu korral** – mõlema jobi
  `upload-artifact` käivitub nüüd `failure()` **või** `cancelled()` korral,
  nii et 350-minutilise timeout'i (või käsitsi katkestamise) tõttu pooleli
  jäänud jooksu tulemused ei kao enam jäädavalt.

## [1.1.0] - 2026-12-09

### Lisatud

- **Ajakava järelevalve töövoog** `.github/workflows/schedule-watchdog.yml`.
  GitHub Actionsi `schedule` on dokumenteeritult "best effort": kõrge koormuse
  ajal jooksud hilinevad või jäävad sootuks vahele, ilma et maha jääks
  ebaõnnestunud jooksu. Uus töövoog töötab iga tund (minut 23) ja arvutab
  viimase arhiveerimistegevuse vanuse kahest allikast (GitHubi API viimase
  jooksu loomise aeg + `state/archive-history.tsv` viimane lõpetamisaeg). Kui
  vanus ületab künnise (vaikimisi 13 h) ja ükski jooks ei ole käimas, käivitab
  see `archive-snapshot.yml`-i `workflow_dispatch`-iga (`permissions: actions:
  write` – GITHUB_TOKEN-iga dispatch on lubatud), avab sildiga `stale-run`
  Issue ning kirjutab `STATUS.md`-i nähtava hoiatusriba. Värske jooksu
  lõppedes suletakse Issue ja hoiatusriba eemaldatakse automaatselt.
  Kaitse tõrketsükli vastu: kui viimane lõpetatud jooks ebaõnnestus vähem kui
  6 tunni eest, automaatset korduskäivitust ei tehta (Issue ja `STATUS.md`
  hoiatusriba jäävad püsima, kuni jooks õnnestub). Eristatakse kahte vanust:
  *tegevuse vanus* (viimase jooksu loomine või lõpetamine) annab
  dispatch-otsuse, *andmete vanus* (ainult viimane lõpetatud jooks) hoiab
  hoiatusriba ja Issue avatuna kogu 4–5-tunnise jooksu vältel – muidu kaoks
  hoiatus hetkel, kui uus jooks alles töötab ja andmed on ikka veel vanad.
  Issue suletakse alles siis, kui jooks on lõppenud, õnnestunud ja andmed
  värsked. Testitav käsitsi (`workflow_dispatch` + valikuline
  `stale_after_hours`).
- `archive.sh` uued seadistusmuutujad `SCHEDULE_MINUTE_UTC` (vaikimisi `17`) ja
  `SCHEDULE_HOURS_UTC` (vaikimisi `2,14`) – ajakava ainus tõeallikas skripti
  jaoks, millest tuletatakse `next_check_epoch`, `STATUS.md` tekst ja
  `exports/status.json` (`next_check_eest`).
- `STATUS.md`-i hoiatusriba märgised (`<!-- ALGUS: ajakava hoiatus ... -->` /
  `<!-- LÕPP: ajakava hoiatus -->`), mille vahele järelevalvetöövoog kirjutab
  hoiatuse; iga uus jooks kirjutab ploki tühjaks.
- `lint.yml`-i uus samm „Ajakava kokkulangevuse kontroll“: cron
  `archive-snapshot.yml`-s peab kattuma `archive.sh` väärtustega
  `SCHEDULE_MINUTE_UTC` / `SCHEDULE_HOURS_UTC`, hoiatab kui minut on `0`
  (GitHubi kõrge koormuse aeg) ning kontrollib, et järelevalvetöövoog on olemas.
- `CHANGELOG.md` (Keep a Changelog 1.1.0 + SemVer 2.0.0) kogu senise töö kirjeldamiseks.
- Autori tagasihoidlik äramärkimine standardsetes kohtades: `LICENSE`
  (autoriõiguse rida), `README.md` (Autor ja litsents) ja käsiraamatu leht
  `wiki/Metoodika-ja-piirangud.md` (sõltumatuse jaotis).
- `archive.sh` lehe kaupa õnnestumise arvestus: uus olekufail
  `state/archive-url-stats.tsv` (iga lehe õnnestunud katsed / katsed eluea
  jooksul; järjekorda jäänuid ei loeta katseks). `STATUS.md` „Kogu arhiiv
  valdkondade kaupa“ tabelisse ja `exports/snapshots.csv`-sse lisati veerg
  „Õnnestumine“ (protsent + `ok/katseid`), et iga lehe töökindlus oleks eraldi
  ülevaatlikult näha. Arvestus algab puhtalt lehelt (0/0) — varasemat lehe
  kaupa ajalugu ei rekonstrueerita, vaid see täitub edaspidi iga jooksu järel.

### Muudetud

- `README.md`: **töövoo käivitumise viide** on nüüd esile tõstetud – `IMPORTANT`
  plokk koos otselingiga GitHub Actions'i jooksude lehele, eraldi jaotis
  „Kus näen, millal töövoog käivitub?“ (jooksude ajatemplid ja kestus, järgmine
  kontroll `STATUS.md`-s ja `exports/status.json`-s `next_check_eest`, kõik
  töövood korraga, värskuse/vahelejäämise signaalid) ning vastav rida ka
  kiirligipääsu tabelis. Selgitati ka, et 3,5–5-tunnise jooksu ajal on
  `STATUS.md` paratamatult eelmise jooksu seisuga.
- `README.md`: **`STATUS.md` viide on selgem** – pealkirja all `IMPORTANT`
  plokk („Vaata tulemust“), kiirligipääsus „👉 Ava STATUS.md →“ ning
  repositooriumi ülesehituses esimene rida on nüüd rasvases kirjas
  „Peamine tulemusleht“. Lisandus ka `.github/workflows/` rida koos linkidega
  arhiveerimise ja järelevalve jooksude lehtedele.
- **Arhiveerimise ajakava nihutati täistunnilt ära: `0 3,15 * * *` → `17 2,14 * * *`**
  (Eestis 04:17 ja 16:17 EET). Põhjus: 2026-12-08 seisuga oli ~8 oodatud
  ajastatud jooksust toimunud ainult üks (ja seegi 80 minutit hiljem) – GitHub
  dokumenteerib täistunni alguse kõrge koormuse ajana, mil `schedule`-jooksud
  hilinevad või jäävad vahele. Uued ajad on kajastatud ka `README.md`-s,
  `wiki/Metoodika-ja-piirangud.md`-s ja `wiki/Kogutavad-andmed-ja-kasutusjuhud.md`-s.
- `archive.sh` ei sisalda enam kõvakodeeritud kellaaegu: `next_check_epoch()`
  ja `STATUS.md` (tehniline tabel + jaluse tekst) kasutavad nüüd
  `SCHEDULE_MINUTE_UTC` / `SCHEDULE_HOURS_UTC` väärtusi, mis kuvatakse nii UTC
  kui Eesti aja järgi. Varem juhtus, et aruanne ja `exports/status.json`
  näitasid juba muudetud cron'i puhul vana „järgmine kontroll“ aega.
- Käsiraamatu kataloog `docs/wiki/` nimetati ümber `wiki/`-ks; viited
  `README.md`-s, `CONTRIBUTING.md`-s, `lint.yml`-s ja `wiki-sync.yml`-s uuendati.
- `CONTRIBUTING.md` kirjutati ümber nii, et see kajastab mõlemat
  panustamisteekonda (veebivorm `lisa-url.yml` ilma Gitita + Pull Request faili
  `community.txt`), valikulist `URL # Asutuse nimi` vormingut,
  `bash dedupe.sh --check` käsku, `lint.yml` reegleid ja `wiki/` muutmist.
- `SECURITY.md` õiguste kirjeldus viidi vastavusse töövooga (`contents: write`
  + `issues: write`) ja täpsustati aegunud linkide automaatset käsitlust.
- `STATUS.md` (automaatselt genereeritav aruanne) aegunud tehnilised viited
  parandati: `juhuslik (shuf)` → vanim-enne + juhuslik nihe (LRU) ning
  `archive-state.tsv` → `state/archive-state.tsv`.
- `archive.sh` aruandlus: `STATUS.md` „Kogu arhiiv valdkondade kaupa“ osas
  rühmitatakse lingid nüüd sektsiooni sees olevate alarühmade kaupa (`# Pealkiri`
  read `# ===== Sektsioon =====` blokkides) ja kuvatakse `#### Alarühm`
  pealkirjade all, säilitades linkide faili ilmumisjärjekorra.
- `archive.sh` läbilaske vaikeväärtusi suurendati: autenditud `DELAY` 15 → 8 s,
  `STATUS_POLL_INTERVAL` 15 → 10 s ning `MAX_RUNTIME` 18000 → 20000 s
  (≈ 5 h 33 min), et 262 lingi nimekiri mahuks ühte jooksu.

### Parandatud

- Sõnastus ühtlustati üle kogu projekti: `dublikaat` → `duplikaat`.
- GFM-i sisukorra ankur `STATUS.md` mallis: `#️-tehniline-info-ja-arendajatele`
  → `#tehniline-info-ja-arendajatele` (emotikoni variatsioonivalija eemaldatud).
- `archive.sh` ShellChecki hoiatused (SC2155, SC2034, SC1111) kõrvaldati –
  skript läbib nüüd `shellcheck --severity=warning` null veaga.
- Aegunud `shuf`-viited eemaldati (skript ei kasuta seda enam; juhuslikkuse
  annab `RANDOM`-põhine nihe).
- `archive.sh` JSON-validatsioon: `jq -e empty` → `jq empty` (autenditud
  `POST /save` ja `status`-API vastuste tuvastamine ei jäänud enam bash 5.x-is
  valesti „vigaseks JSON-iks").
- `archive.sh` assotsiatiivse massiivi `unset` topeltjutumärgid: üksikjutumärgid
  koos `shopt -s assoc_expand_once`-ga ei eemaldanud bash 5.2-s võtit; nüüd
  eemalduvad surnud/taastatud linkide olekud korrektselt.
- `archive.sh` aktiivsete linkide elutsükkel: automaatselt peatatud link
  eemaldatakse `ACTIVE_URLS`-ist, taastatud link kantakse sinna tagasi ning
  peatatud linkide viimane edukas koopia säilib aruannetes.
- `.github/workflows/lint.yml` sisseehitatud skriptid läbivad nüüd ka
  `actionlint`/ShellChecki info-tasemel: parandati Python heredoc'i taane,
  `echo`→`printf` ning ohtlike märkide kontroll (regex-põhine).

### Eemaldatud

- `shuf` sõltuvuskontroll `archive.sh`-st ja sõltuvuste loetelust `README.md`-s.

## [1.0.0] - 2026-12-07

Tootmisvalmis autonoomne arhiveerija: kataloogistruktuur, masinloetavad
ekspordid, kogukonnale ja ajakirjanikele suunatud käsiraamat ning töökindel
tõrketöötlus.

### Lisatud

- Kataloogistruktuur `state/` (masinloetavad olekufailid) ja `exports/`
  (kogukonna/ajakirjanduse ekspordid).
- Ekspordifailid: `exports/snapshots.csv` (UTF-8 koos BOM-iga, Exceli-valmis),
  `exports/events.xml` (RFC 4287 Atom voog) ja `exports/status.json`
  (masinloetav koondseis).
- 7-leheline Wiki käsiraamat kataloogis `docs/wiki/` ning sünkroonimistöövoog
  `.github/workflows/wiki-sync.yml`.
- Veebivorm `.github/ISSUE_TEMPLATE/lisa-url.yml` uute lehtede soovitamiseks
  ilma Gitita.
- `.github/workflows/dependabot-auto-merge.yml` (github-actions uuenduste
  automaatne kinnitamine ja squash-liitmine).
- `master.txt` inimloetavad `# Nimetus` sildid koos sektsioonipealkirjadega.
- Pehme ajapiirang `MAX_RUNTIME` (vaikimisi 18000 s = 5 h).
- Kaitselüliti `CIRCUIT_BREAKER_LIMIT` (vaikimisi 10 järjestikust taristuviga).
- HTTP 401 automaatne teavitus: aegunud Internet Archive'i võtmete korral avab
  töövoog sildiga `auth-expired` GitHubi teate.
- Ajaloofailid `state/archive-history.tsv`, `state/archive-monthly.tsv`,
  `state/archive-events.tsv` ja `state/archive-totals.json`.
- CI suitsutestid (`.github/workflows/lint.yml`): Bashi süntaks, ShellCheck,
  YAML-i valideerimine, nimekirjade ja Wiki lehtede kontroll, duplikaatide
  kontroll ning kuivkäivituse suitsutest.

### Muudetud

- `STATUS.md` kujundati ümber kogukonna- ja ajakirjandussõbralikuks
  armatuurlauaks: Eesti kohalik aeg (`EET`/`EEST`) + UTC, kategooriad,
  Mermaid trendigraafik ning Waybacki „Võrdle muudatusi“ lingid.
- `README.md` ja `CONTRIBUTING.md` uuendati.
- Töötlemisjärjekord: vanim-enne (LRU) + juhuslik nihe – `shuf` asendati
  numbrilise sortimise ja `RANDOM`-põhise nihkega.
- Adaptiivne `DELAY` (15 s autenditult / 30 s anonüümselt; 429 korral suureneb).
- Whitelist-põhine veaklassifikatsioon SPN2 `.status_ext` väärtuste järgi.
- JSON-parsimine `jq` abil (asendab `grep`/`sed`).
- Töövoog: `fetch-depth: 20` ja 3-kordne konflikti-ohutu rebase/push tsükkel
  koos rikkeartefakti varundamisega (säilitusaeg 7 päeva).

### Parandatud

- `dedupe.sh` failisisese duplikaadi andmekao viga: ühekäiguline töötlus ja
  `--check` režiim.
- `wait_for_status` seinakella ajalimiit ja ühesed tagastuskoodid.
- `POST /save` HTTP 200 JSON-vea ja `curl_rc != 0` käsitlus.
- Katkestatav `smart_sleep()` (SIGTERM/SIGINT) ning korrektne signaalikäsitlus.
- CRLF-, kaheksandarvu- ja `awk -v` vältimise vead.
- `retry_dead_links` ja zombie-kirjete puhastus olekufailides.
- `master.txt` `#kontakt` fragmendi ja duplikaat-ümbersuunamise käsitlus.
- Dokumentatsiooni ja linkide audit.

### Turvalisus

- Bashi assotsiatiivse massiivi Command Injection ja aritmeetilise süstimise
  kõrvaldamine (`assoc_expand_once`, üksikjutumärgid `unset`-is).
- `curl` API-võtmete edastamine `chmod 600` konfiguratsioonifailiga (`-K`).
- Range URL-i sisendivalideerimine (skeem, tühikud, ohtlikud märgid).
- Job'i taseme `permissions` iga töövoo jaoks.
- `workflow_dispatch` sisendite edastamine ainult `env:` kaudu (mitte
  vahetult käsureale).

### Eemaldatud

- Vanad juurkataloogi `archive-*.tsv` olekufailid (automaatne ränne `state/` alla).
- Vaikimisi `capture_all=1` lipp (nüüd valikuline `CAPTURE_ALL=1`, vaikimisi väljas).
- `grep`/`sed`-põhine JSON-parsimine.

## [0.1.0] - 2026-12-06

Esialgne seadistus.

### Lisatud

- `archive.sh` – Wayback Machine'i Save Page Now arhiveerimisskript.
- `.github/workflows/archive-snapshot.yml` – ajastatud arhiveerimistöövoog.
- Esimesed Eesti meediaväljaannete lingid.

[1.1.0]: https://github.com/accessone67/eesti-veebiarhiveerija/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/accessone67/eesti-veebiarhiveerija/compare/v0.1.0...v1.0.0
[0.1.0]: https://github.com/accessone67/eesti-veebiarhiveerija/releases/tag/v0.1.0
[Avaldamata]: https://github.com/accessone67/eesti-veebiarhiveerija/compare/v1.1.0...HEAD
