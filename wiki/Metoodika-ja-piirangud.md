# Metoodika ja piirangud

See leht selgitab inimkeeles, kuidas automaatne arhiveerimine töötab, kuidas
süsteem tõrgetega käitub ja millised on selle ausad piirangud. Läbipaistvus on
projekti alus – seepärast on kõik siin kirjeldatud reeglid avalikud.

## Kuidas automaatne arhiveerimine töötab

- **Kolm korda ööpäevas** – süsteem käivitub kell **01:41, 09:41 ja 17:41 UTC**
  (Eesti aja järgi talvel **03:41, 11:41, 19:41 EET**). Iga leht saab ööpäevas
  täpselt ühe koopia; jooks jätkab eelmise poolelijäänud tööst ja lõpetab, kui
  kõik lehed on läbi proovitud.
- **Ajakava on parima pingutusega** – GitHub Actionsi ajastatud jooksud võivad
  kõrge koormuse ajal hilineda või sootuks vahele jääda, ilma et sellest jääks
  maha ebaõnnestunud jooksu. Seetõttu valvab eraldi töövoog (`schedule-watchdog.yml`)
  iga tund, kas ajastatud jooks on tegelikult käivitunud, ja käivitab
  arhiveerimise uuesti, kui see on jäänud vahele (pluss ~2 h varu). Andmete
  vananemine on seega tavaliselt tunni, mitte ööpäeva küsimus – ja kui see peaks
  juhtuma, on sellest `STATUS.md`-s nähtav hoiatus ning avatud Issue sildiga
  `stale-run`. Järelevalve tagab, et arhiveerimine toimub kindlalt vähemalt kord
  24 tunni jooksul, mitte ei jää vahelejäänud jooksu järel ootama järgmist päeva.
- **Vanim-enne järjekord** – lehti töödeldakse nii, et kõige kauem ilma uue
  koopiata olnud lehed saavad järje esimesena; meedia töödeldakse
  teadlikult viimastena, et avaliku sektori lehed saaksid esmajärjekorras
  arhiveeritud.
- **Juhuslik nihe** – igale lehele lisatakse juhuslik ajavahemik, nii et
  arhiveerimise täpne hetk ei ole ette aimatav ega manipuleeritav.
- **Paralleelne arhiveerimine** – korraga hoitakse lennus kuni 10 lehte, nii et
  ühe lehe salvestamise ooteaeg kattub teiste lehtedega; see kiirendab jooksu
  umbes 5×.
- **Automaatne duplikaatide välistamine** – korduvad aadressid eemaldatakse iga
  jooksu käigus, nii et ühte lehte ei salvestata tarbetult mitu korda.

## Isikkooseisu muudatuste tuvastamine

Lisaks lehtede arhiveerimisele otsib süsteem pärast iga jooksu automaatselt,
kas mõne asutuse **isikkooseis** (kontaktide/personali nimekiri) on muutunud:

- võrreldakse iga lehe **viimast** arhiveeritud koopiat **eelmise õnnestunud**
  koopiaga;
- võrdlus toimub **ainult Wayback Machine'i** koopiate põhjal – originaallehti
  ei külastata;
- isikkooseisust arvutatakse **sõrmejälg** (räsi; võimalusel HMAC-võtmega) ja
  gitti salvestatakse ainult räsi, isikute arv ja viide – nimesid, ametikohti
  ega kontaktandmeid ei salvestata;
- muutus jääb kirja kumulatiivsesse
  [ISIKKOOSEIS-MUUDATUSED.md](https://github.com/accessone67/eesti-veebiarhiveerija/blob/main/ISIKKOOSEIS-MUUDATUSED.md)-sse
  ja RSS-voo
  [roster-muudatused.xml](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/roster-muudatused.xml)
  kaudu saab sellest automaatselt teada;
- Wayback Machine'i päringud tehakse Internet Archive'i **API-võtmega** ja
  **rahuliku tempoga** (≈15 päringut/min), et mitte ületada Wayback Machine'i
  limiiti; võtme puudumisel või aegumisel jätkub töö automaatselt anonüümselt.

## Kuidas süsteem tõrkeid kohtleb

- **Ajutised tõrked ei kustuta lehte** – kui server või võrk korraks ebaõnnestub,
  proovib süsteem hiljem uuesti ega märgi lehte kadunuks. Jooksu lõpus proovitakse
  ajutiselt ebaõnnestunud lehti veel üks kord uuesti; püsivaid linkivigu ja
  tulemüüri/`robots.txt` blokeeringuid uuesti ei proovita.
- **Jooksu tervisekontroll on konservatiivne** – jooks läheb punaseks ainult
  siis, kui kogu aktiivne nimekiri vajas arhiveerimist ja ükski leht ei
  õnnestunud ega jäänud järjekorda. Üksikute eelmiste jooksude jääkide ajutine
  ebaõnnestumine jätab jooksu roheliseks; tõrked on endiselt `STATUS.md`-s näha
  ja lehti proovitakse järgmises jooksus uuesti.
- **Püsiva vea korral paus** – kui leht ebaõnnestub korduvalt (6 järjestikust
  kontrolli, ligikaudu 6 päeva), pannakse see automaatselt pausile.
- **Taastamiskatse** – pausil olevaid lehti proovitakse pärast vähemalt **7 päeva**
  juhuslikel hetkedel uuesti; kui leht jälle töötab, taastatakse see arhiivi.
- **Varasem koopia säilib** – isegi kui leht on pausil või tõrkunud, jääb viimane
  õnnestunud koopia Internet Archive'i alles ja on edasi kättesaadav.

## Tehnilised ja sisulised piirangud

- **Tulemüürid ja WAF (HTTP 403)** – mõni asutus tõkestab automaatseid
  arhiveerijaid tulemüüri või veebirakenduse kaitsesüsteemiga. Selliseid lehti ei
  saa salvestada, kuigi need on tavainimesele sirvides kättesaadavad.
- **`robots.txt` piirangud** – kui veebiserver keelab robots.txt reegliga
  automaatse kopeerimise, austab süsteem seda ega salvesta lehte.
- **Maksumüürid meediaportaalides** – tasuliste artiklite puhul salvestub see,
  mis on avalikult nähtav (näiteks pealkiri ja sissejuhatuse eelvaade), mitte
  kogu tasuline sisu.
- **Keerulised JavaScripti rakendused ja dünaamilised kaardid** – täielikult
  dünaamiliselt joonistatud sisu (näiteks interaktiivsed kaardid) ei pruugi
  salvestatud koopias täielikult taasesitada.
- **Failimanused** – arhiveeritakse konkreetne HTML-leht, mitte kogu domeeni
  PDF-arhiiv; üksikud manused (PDF-id, dokumendid) ei pruugi alati kaasa
  talletuda.
- **Isikkooseisu tuvastamise piirangud** – lehed, kus kontaktandmed laetakse
  alles brauseris (JavaScript/SPA) või kus nimekiri on väga väike (alla 3
  isiku), jäetakse võrdlusest välja. Järsud, üle 50% kõikumised loetakse pigem
  lehe/parseri tõrkeks kui personalimuutuseks ja neid ei avaldata.

## Andmekaitse ja sõltumatus

- **Ainult avalik veeb** – projekt arhiveerib üksnes lehti, mis on ilma
  sisselogimiseta kõigile nähtavad; eraelulist ega suletud sisu ei koguta.
- **Avatud lähtekood** – kogu süsteem on avalik ja avatud lähtekoodiga
  (MIT-litsents), nii et igaüks saab selle tööpõhimõtteid kontrollida.
- **Iseseisev** – projekt on sõltumatu: see ei kuulu ühelegi asutusele ega
  meediaväljaandele ning selle eesmärk on olla neutraalne ja usaldusväärne
  avaliku teabe talletaja.

Tegemist on sõltumatu avatud lähtekoodiga kodanikualgatusega, mille autor ja
haldaja on **Tambet Paide** ([@accessone67](https://github.com/accessone67)).

Projekti tegevuse õiguslik alus Avaliku teabe seaduse (AvTS) järgi on selgitatud
lehel [Õiguslik alus (AvTS)](Oiguslik-alus-AvTS); täpne paragrahvidele viitav
analüüs on repositooriumi failis
[OIGUSLIK-ANALUUS.md](https://github.com/accessone67/eesti-veebiarhiveerija/blob/main/OIGUSLIK-ANALUUS.md).
