# Isikkooseisu muudatuste jälgimine

See leht selgitab, kuidas projekt tuvastab avaliku sektori asutuste
**isikkooseisu** (personali, kontaktide nimekirja) muutusi ja kuidas ajakirjanik
või kodanik saab neid muutusi mugavalt jälgida – ilma ühegi tehnilise oskuseta.

## Mis on isikkooseisu muudatus?

Paljud asutused avaldavad oma veebilehel kontaktide nimekirja: kes asutuses
töötab, mis ametikohal ja millised on kontaktandmed. Kui sealt keegi **lisandub**,
**lahkub** või kellegi **ametikoht muutub**, on see isikkooseisu muudatus – sageli
avaliku huvi seisukohalt oluline signaal (uued juhid, nõunikud, pressiesindajad,
struktuurimuutused).

## Kuidas muudatus tuvastatakse?

1. Arhiveerimispipeline salvestab iga lehe **üks kord ööpäevas**
   **Internet Archive'i Wayback Machine'i**.
2. Pärast arhiveerimist võrdleb eraldi skript iga lehe **viimast** arhiveeritud
   koopiat **eelmise õnnestunud** koopiaga.
3. Võrdlus toimub **ainult Wayback Machine'i hetktõmmistelt** – originaallehti ei
   külastata. Lehe isikkooseisust arvutatakse **sõrmejälg** (rüsi), mida
   võrreldakse; nimesid ega ametikohti süsteem **gitti ei salvesta**.
4. Kui sõrmejälg muutus, kirjutatakse sellest kumulatiivne märge koos
   **Wayback Machine'i viitega** ja **originaallehe lingiga**.

Tuvastus **ei hõlma meediaväljaandeid** (uudised, tele/raadio, ajakirjad) –
nende toimetus ei ole asutuse personalinimekiri, mida projekt jälgiks. Meedia
jäetakse vaikimisi alarühma `Meedia` järgi välja.

**Iga leht teeb ühe eduka kontrolli ööpäevas** (UTC kalendripäeva ankur, sama
loogika nagu arhiveerimistsüklis): lehed, mida on juba **täna** edukalt
kontrollitud, jäetakse vahele ja neid ei laeta uuesti alla – nii ei korrata
sama päeva jooksul juba tehtud tööd.

Wayback Machine'i päringud tehakse projekti Internet Archive'i **API-võtmega**
(kõrgem limiit, väiksem blokeeringuoht) ja **rahuliku tempoga**
(≈15 päringut/min), et mitte ületada Wayback Machine'i limiiti ega saada
ajutist "Connection refused" blokeeringut. Võtme puudumisel või aegumisel
jätkub töö automaatselt anonüümselt. Soovi korral saab töövoo käima panna ka
läbi **proxy** (`HTTPS_PROXY`/`HTTP_PROXY` secretid), kui Internet Archive
GitHubi datacenter-IP-d blokib.

**Privaatsus:** giti salvestatakse ainult räsid, arvud, URL-id ja ajatemplid.
CDX-vahemälu (`state/roster-cdx-cache.tsv`) sisaldab **ainult** lehtede URL-e
ja Waybacki ajatempleid – sinna ei kirjutata lehtede HTML-i, nimesid, ametikohti
ega muid isikuandmeid.

> ℹ️ **Mis jääb alles?** Ainult viide muutusele: asutuse nimi, muutuse tüüp,
> isikute arvu muutus (enne → pärast) ning lingid arhiveeritud koopiatele ja
> originaallehele. Konkreetseid nimesid, e-poste ega telefoninumbreid ei kopeerita.

## Kust muutusi näeb?

| Mida vajad? | Link | Milleks? |
|---|---|---|
| 👥 **Muudatuste logi** | [ISIKKOOSEIS-MUUDATUSED.md](https://github.com/accessone67/eesti-veebiarhiveerija/blob/main/ISIKKOOSEIS-MUUDATUSED.md) | Kumulatiivne, inimloetav nimekiri kõigist tuvastatud muutustest. |
| 🔔 **RSS-voog** | [roster-muudatused.xml](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/roster-muudatused.xml) | Telli oma RSS-lugejasse ja saad muudatustest automaatselt teada. |
| 📊 **Alusandmed** | [snapshots.csv](https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/snapshots.csv) | Kõikide lehtede hetkeseis ja viited koopiatele. |

## Kuidas RSS-voogu tellida?

1. Kopeeri voo aadress:
   `https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/roster-muudatused.xml`
2. Ava oma RSS-lugeja (näiteks Feedly, Inoreader, NewsBlur, Thunderbird või
   mõni mobiilirakendus) ja vali **Lisa voog / Subscribe**.
3. Kleebi aadress ja kinnita. Edaspidi näed uued isikkooseisu muudatused
   automaatselt, nagu uudiste pealkirju.

### Kõige lihtsam viis Chrome'is – laiendus „The RSS Aggregator“

Chrome'i (või Edge'i) kasutajale on kõige mugavam tellida otse brauseris, ilma
eraldi lugeja kontot loomata:

1. Lisa Chrome'i tasuta laiendus
   [**The RSS Aggregator**](https://chromewebstore.google.com/detail/the-rss-aggregator/ffhafkagcdhnhamiaecajogjcfgienom?hl=en)
   (klõpsa lehel **Add to Chrome**).
2. Mine otse RSS-lingile:
   `https://raw.githubusercontent.com/accessone67/eesti-veebiarhiveerija/main/exports/roster-muudatused.xml`
3. Laiendus tunneb voo automaatselt ära ja näitab nuppu **Subscribe**.
4. Klõpsa **Subscribe** – voog lisatakse sinu loendisse ja edaspidi näed
   uued isikkooseisu muudatused laienduse ikoonil, kus kuvatakse ka lugemata
   kirjete arv.

Iga voo kirje sisaldab:

- asutuse nime ja muutuse tüüpi (koosseis või ametikohad),
- **muutuse suunda arvudena**: kui mitu isikut *lisandus* või *lahkus* ning kui
  mitmel isikul *ametikoht muutus* (nimesid seejuures ei avaldata),
- linki **Wayback Machine'i arhiveeritud koopiale** (enne ja pärast),
- linki **originaallehele**,
- isikute arvu muutust (enne → pärast).

## Kuidas muutust kontrollida ja artiklis viidata?

1. Ava muudatuste logis huvipakkuv rida.
2. Klõpsa lingil **„pärast“** – see avab Wayback Machine'is täpse arhiveeritud
   koopia hetkest, mil muutus tuvastati.
3. Võrdle lingiga **„enne“** – nii näed, mis on kahe koopia vahel muutunud.
4. Artiklis viita arhiveeritud koopiale (Waybacki link on püsiv ja tõendusjõuline);
   originaallehe link näitab, kus leht praegu asub.

Täpsemad viitamisjuhised: [Viitamine ja tõendatavus](Viitamine-ja-toendatavus).

## Mida süsteem teadlikult EI tee

- **Ei salvesta nimesid ega ametikohti** giti loetaval kujul – ainult sõrmejäljed,
  arvud ja viited.
- **Ei külasta originaallehti** muutuste tuvastamisel – kogu võrdlus toimub
  Wayback Machine'i arhiveeritud koopiate põhjal.
- **Ei kustuta vanu kandeid** – muudatuste logi ja RSS-voog on kumulatiivsed,
  ajalugu jääb alles.
- **Ei kuuluta kahtlaseid hüppeid muutuseks** – kui isikute arv muutub järsult
  üle 50% või leht on tühi, loetakse see pigem lehe/parseri tõrkeks kui
  personalimuutuseks ja seda ei avaldata logis.

Isikkooseisu jälgimise õiguslik alus ja selle vastavus Avaliku teabe seadusele
(AvTS) ning isikuandmete kaitse põhimõtetele on selgitatud lehel
[Õiguslik alus (AvTS)](Oiguslik-alus-AvTS).
