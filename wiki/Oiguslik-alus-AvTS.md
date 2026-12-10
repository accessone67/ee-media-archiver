# Õiguslik alus (Avaliku teabe seadus)

See leht selgitab inimkeeles, **millel põhineb projekti seaduslikkus**, mida
projekt teeb ja mida ta teadlikult ei tee. Aluseks on Eesti **Avaliku teabe
seadus (AvTS)**, mis reguleerib avaliku teabe kättesaadavust ja taaskasutamist.
Täpne, paragrahvidele viitav juriidiline analüüs on repositooriumi failis
[OIGUSLIK-ANALUUS.md](https://github.com/accessone67/eesti-veebiarhiveerija/blob/main/OIGUSLIK-ANALUUS.md).

> ℹ️ Selle lehe eesmärk on anda lihtne ja täpne ülevaade. See ei ole
> õigusnõustamine, vaid projekti enda avalik selgitus.

## Põhijäreldus ühe lausega

Projekt arhiveerib **ainult juba avalikult kättesaadavat** avalikku teavet ja
talletab oma repositooriumis **ainult aadresse, nimesid asutuste kohta, arve ja
räsisid** – mitte lehtede sisu ega inimeste nimesid –, mistõttu on tegevus
Avaliku teabe seadusega kooskõlas.

## Mida seadus ütleb?

| Seaduse mõte | AvTS säte | Mida see projekti jaoks tähendab? |
|---|---|---|
| Avalik teave on avalikes ülesannetes loodud teave | § 3 | Asutuste kontakt- ja infolehed on **avalik teave**. |
| Asutus peab oma teabe ise avalikustama | § 28–31 | Avaliku sektori lehed on juba avalikud – eraldi luba pole vaja. |
| Juurdepääs on vaba ja tasuta | § 4 lg 2, lg 4 | Igaüks võib seda teavet vaadata ja kasutada. |
| Avalikustatud teave on kättesaadav ilma teabenõueta | § 8 lg 2 | Projekt ei pea esitama teabenõudeid. |
| Avalikku teavet võib **taaskasutada** | § 3¹ | Salvestamine ja viitamine on lubatud **taaskasutamine**. |
| Isikuandmeid tuleb kasutada eraelu säästvalt | § 3¹ lg 7–8, § 35 lg 1 p 12 | Projekt talletab nimesid **ei** – ainult räsid ja arvud. |
| Piiratud teavet ei kasutata | § 3¹ lg 5, § 34–35 | Projekt arhiveerib ainult piiranguta avalikke lehti. |

## Mida projekt teeb – ja miks see on lubatud

### 1. Avaliku sektori lehtede arhiveerimine

Asutuse kontaktleht (ministeerium, kohus, omavalitsus jne, samuti jõustruktuuride
nagu Politsei- ja Piirivalveameti avalikud kontaktlehed) on **avalik teave**
(AvTS § 3), mille asutus on ise avalikustanud (§ 28–31). Projekti tegevus –
sellise lehe salvestamine sõltumatusse arhiivi ja sellele viitamine – on seadusega
ette nähtud **teabe taaskasutamine** (§ 3¹). Eesmärk on täpselt see, mida AvTS § 1
nimetab: **avalikkuse kontroll avalike ülesannete täitmise üle**.

### 2. Isikkooseisu muutuste tuvastamine – ilma nimesid salvestamata

Avaliku sektori lehel avaldatud isikkooseis (nimed, ametikohad) on isikuandmeid
sisaldav, kuid avalikustatud teave. Seadus ütleb: kui isikuandmeid sisaldava teabe
kasutamine võiks kahjustada eraelu, tuleb see anda kasutamiseks **viisil, mis
eraelu ei kahjusta** (AvTS § 3¹ lg 7–8).

Projekt teeb seda nii:

- loeb nimekirja **ajutiselt mälus**, arvutab sellest **sõrmejälje** (SHA-256
  räsi) ja isikute arvu;
- salvestab **ainult räsid ja arvud** – mitte ühtegi nime, e-posti ega telefoninumbrit;
  muutuse suunda näidatakse ainult **agregaatarvudena** (lisandus / lahkus /
  ametikohamuutus), mis ei võimalda isikuid tuvastada;
- alla 3 isiku lehti ja järske, üle 50% hüppeid **ei avaldata** (kaitseb tundlikke
  väikekollektiive ja väldib valehäireid).

Seega on tulemus anonümiseeritud: muutuse **fakt** on avalikkusele nähtav,
konkreetsed isikud aga mitte. Täpsemalt:
[Isikkooseisu muudatuste jälgimine](Isikkooseisu-muudatuste-jalgimine).

### 3. Meediaväljaanded – autoriõiguse reservatsiooniga

Meediaväljaannete sisu on autoriõigusega kaitstud. Seadus nõuab, et teabe
kasutamisel oleks tagatud **autoriõiguste kaitse** (AvTS § 3¹ lg 3, § 4 lg 3).
Projekt vastab sellele:

- repositoorium **ei reprodutseeri** artiklite teksti ega pilte – ainult aadressi,
  väljaande nime, oleku ja viite;
- täiskoopia asub **Internet Archive'i** arhiivis, millel on oma arhiivieeskirjad
  ja õiguste omajate eemaldamisprotsess;
- projekt austab `robots.txt` keelde ja lehe seatud piiranguid.

### 4. Mida projekt teadlikult ei tee

- **ei** lähe sisselogimise ega suletud keskkondade taha;
- **ei** salvesta lehtede sisu oma repositooriumi;
- **ei** salvesta inimeste nimesid, ametikohti ega kontaktandmeid;
- **ei** pea avalikku andmekogu (AvTS § 43¹) – projekt ei ole seadusega asutatud
  riigi andmekogu;
- **ei** ole teabevaldaja (AvTS § 5) – autor on eraisikust kodanikualgatus, kes
  ei täida avalikke ülesandeid, seega ei pea ta pidama dokumendiregistrit ega
  menetlema teabenõudeid nagu riigiasutus.

## Korduma kippuvad küsimused

**Kas riigiasutuse lehe salvestamiseks on vaja luba?**
Ei. Avaliku sektori veebileht on juba avalikustatud avalik teave, millele
juurdepääs ja mille taaskasutamine on seadusega tagatud.

**Kas projekt rikub andmekaitset, kui jälgib isikkoosseisu?**
Ei. Projekt salvestab ainult räsid ja arvud, mitte nimesid. Väljund ei võimalda
isikuid tuvastada. Avaldatav isikute arv (näiteks „42 → 43 isikut") on
statistiline agregaat, mis ei ole isikuandmed – see ei ole seostatav ühegi
konkreetse inimesega.

**Kas projekt on illegaalne andmekogu?**
Ei. See ei ole AvTS-i mõttes andmekogu, sest seda ei ole asutatud seadusega ega
peeta avalike ülesannete täitmiseks.

**Kas politsei (jõustruktuuri) kontaktlehtede arhiveerimine on lubatud?**
Jah. Tegemist on asutuse enda avalikustatud avaliku teabega. Projekt arhiveerib
üksnes avalikke lehti ega taotle ligipääsupiiratud ega sisselogimist nõudvat
teavet. Ametnike nimesid ei salvestata – ainult räsid ja arvud (AvTS § 3¹ lg 7–8,
§ 35 lg 1 p 12). Avalikuks tulekul julgeolekut ohustavat teavet (§ 35 lg 1 p 3¹)
projekt ei hangi ega avalda: see puudutab asutuse kohustust piirata, mitte asutuse
enda avalikustatud kontaktlehti.

**Mida teha, kui soovin oma isikuandmeid või autoriõigusega kaitstud sisu
eemaldada?**
Esita [eemaldamistaotluse vorm](https://github.com/accessone67/eesti-veebiarhiveerija/issues/new?template=eemaldamistaotlus.yml)
või võta ühendust projekti haldajaga; lehtede täiskoopiate osas kehtib Internet
Archive'i eemaldamisprotsess, millele projekt suunab.

## Täpsem juriidiline analüüs

Kogu paragrahvidele viitav analüüs, tsitaadid ja soovitused on repositooriumi
failis
[OIGUSLIK-ANALUUS.md](https://github.com/accessone67/eesti-veebiarhiveerija/blob/main/OIGUSLIK-ANALUUS.md).

**Seotud lehed:** [Metoodika ja piirangud](Metoodika-ja-piirangud) ·
[Kogutavad andmed ja kasutusjuhud](Kogutavad-andmed-ja-kasutusjuhud) ·
[Isikkooseisu muudatuste jälgimine](Isikkooseisu-muudatuste-jalgimine)
