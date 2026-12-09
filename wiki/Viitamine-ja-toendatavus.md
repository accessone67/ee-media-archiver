# Viitamine ja tõendatavus

See leht õpetab, kuidas lugeda Wayback Machine'i püsiaadresse, kuidas teisendada
ajatempleid Eesti ajaks ja kuidas arhiivikoopiale korrektselt ning tõendusjõuliselt
viidata.

## Kuidas lugeda Wayback Machine'i püsilingi ajatemplit

Iga salvestatud koopia püsiaadress sisaldab 14-kohalist ajatemplit kujul
`AAAALLKKTTMMSS`:

```
https://web.archive.org/web/20261207063800/https://www.riigikohus.ee/et/kontaktid
                         └─────┬─────┘
                        ajatempel 20261207063800
```

- `AAAA` = aasta, `LL` = kuu, `KK` = päev, `TT` = tund, `MM` = minut, `SS` = sekund.
- Näide: `20261207063800` = **2026-12-07 kell 06:38:00 UTC**.
- Ajatempel on alati **UTC** ajavööndis (maailmaaeg) ning vastab rahvusvahelisele
  standardile **RFC 7089 (Memento)** – seepärast nimetatakse seda ka Memento
  ajatempliks.

### Teisendamine Eesti kohalikuks ajaks

- **Talvel** kehtib **EET = UTC + 2 tundi**.
- **Suvel** kehtib **EEST = UTC + 3 tundi**.

| Waybacki ajatempel (UTC) | Aastaaeg | Eesti kohalik aeg |
|---|---|---|
| `20260115090000` | talv (EET) | 15.01.2026 kell **11:00** |
| `20260715090000` | suvi (EEST) | 15.07.2026 kell **12:00** |
| `20260328010000` | talv (EET) | 28.03.2026 kell **03:00** |
| `20261101020000` | talv (EET) | 01.11.2026 kell **04:00** |

> ⚠️ **Levinud viga:** ärge jätke ajatemplit lihtsalt "Eesti ajaks" nimetamata
> arvutamata. Kui kirjutate artiklisse kellaaja, arvutage see UTC-st ümber: talvel
> liitke 2 tundi, suvel liitke 3 tundi. Kahtluse korral märkige mõlemad – näiteks
> *"06:38 UTC (08:38 EET)"*.

## Valmis viitemallid

### Veebiartiklis (teksti sees)

> „[Asutuse] leht seisuga [pp.kk.aaaa kell hh:mm EET]:
> https://web.archive.org/web/[AAAALLKKTTMMSS]/[algne-aadress]
> (Internet Archive'i Wayback Machine, salvestatud [pp.kk.aaaa], kontrollitud
> [pp.kk.aaaa]).“

### Trükiartiklis (allikaloend)

> [Asutuse nimi]. „[Lehe pealkiri]“. Internet Archive'i Wayback Machine'i
> arhiivikoopia seisuga [pp.kk.aaaa].
> https://web.archive.org/web/[AAAALLKKTTMMSS]/[algne-aadress] (kontrollitud
> [pp.kk.aaaa]).

### Teabenõudes (Avaliku teabe seadus, AvTS) või selgitustaotluses

> „Taotlen selgitust, miks leheküljelt [aadress] on eemaldatud teave, mis oli
> seal nähtav [pp.kk.aaaa]. Viide sõltumatule arhiivikoopiale:
> https://web.archive.org/web/[AAAALLKKTTMMSS]/[aadress] (Internet Archive'i
> Wayback Machine, kontrollitud [pp.kk.aaaa]).“

### Faktikontrollis ja teadustöös

> „Avalik lehekülg [aadress], arhiveeritud [pp.kk.aaaa kell hh:mm UTC].
> Wayback Machine'i püsikoopia:
> https://web.archive.org/web/[AAAALLKKTTMMSS]/[aadress]
> (RFC 7089 Memento ajatempel [AAAALLKKTTMMSS]).“

## Kuidas verifitseerida koopia usaldusväärsust

1. **Sõltumatu kolmas osapool** – koopia ei asu projekti enda, vaid rahvusvahelise
   mittetulundusliku **Internet Archive'i** serverites, mida projekt ei kontrolli.
2. **Avalik muutuste ajalugu** – projekti repositoorium on avalik: iga muudatus
   on nähtav ja kontrollitav, nii et saab veenduda, kuidas jälgitavate lehtede
   nimekiri on aja jooksul kujunenud.
3. **Kooskõla Berkeley protokolliga** – püsiaadressi, ajatempli ja sõltumatu
   talletaja kombinatsioon järgib *Berkeley Protocol on Digital Open Source
   Investigations* põhimõtteid: salvesta, kinnita ja säilita algallikas
   muutumatul kujul, enne kui seda analüüsid või tsiteerid.

## Mida arhiivikoopia tõendab – ja mida mitte

**Tõendab:**

- et konkreetne lehekülg oli avalikult kuvatud kindlal hetkel,
- et see sisu oli selles vormis (tekst, ülesehitus, lingid) sellel hetkel nähtav,
- et koopia on salvestatud ja talletatud sõltumatu osapoole poolt.

**Ei tõenda:**

- väite **sisulist tõesust** – arhiiv tõendab kuvamise fakti, mitte sisu õigsust,
- et kõik pildid, videod või **PDF-manused** on täielikult talletunud – arhiveeritakse
  konkreetne veebileht, mitte alati kõik selle manused,
- et leht nägi igal ajahetkel täpselt samasugune välja – koopia jäädvustab ühe
  konkreetse hetke.

## Isikkooseisu muudatuste logi kasutamine allikana

[Isikkooseisu muudatuste logi](https://github.com/accessone67/eesti-veebiarhiveerija/blob/main/ISIKKOOSEIS-MUUDATUSED.md)
on automaatne **teavitus**, mitte ise tõend. Tõendiks kasuta alati Wayback
Machine'i koopiaid, millele logi viitab:

- **„pärast“** – arhiveeritud koopia hetkest, mil muutus tuvastati,
- **„enne“** – eelmine koopia, millega võrreldi.

Artiklis viita konkreetsele Waybacki koopiale (vt ülaltoodud viitemallid) ja
vajadusel märkida, et muutus on tuvastatud projekti automaatse isikkooseisu
võrdluse kaudu. Logi ise nimesid ei sisalda – need tuleb kontrollida koopiatest.
