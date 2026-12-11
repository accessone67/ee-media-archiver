# Autorlus ja autentsuse tõend

Käesolevaga kinnitan, et mina, **Tambet Paide**
(GitHub: [@accessone67](https://github.com/accessone67) · e-post:
ptamps@gmail.com), olen selle repositooriumi originaalne autor ja haldaja.

## Tõend

| | |
|---|---|
| Repositoorium | <https://github.com/accessone67/eesti-veebiarhiveerija> |
| Litsents | MIT · Copyright (c) 2026 Tambet Paide (accessone67) |
| GPG võti | `C31D 3051 0A28 E933 B25B 0CB4 8619 B024 AEEF 240A` |
| Allkiri | kõik commit'id on allkirjastatud ülaltoodud GPG-võtmega (GitHub kuvab „Verified" märget). See dokument on täiendavalt allkirjastatud failis [`AUTORLUS.md.asc`](AUTORLUS.md.asc). |

## Kontrollimine

Autorluse kontrollimiseks jooksuta repositooriumi juures:

```bash
./verify_autorsus.sh
```

Skript kontrollib:

1. et selle dokumendi GPG-allkiri (`AUTORLUS.md.asc`) kehtib ja on tehtud
   ülaltoodud võtmega;
2. et viimased commit'id on allkirjastatud sama võtmega.

Avaliku GPG-võtme saad alla laadida võtmeserverist:

```bash
gpg --keyserver keys.openpgp.org --recv-keys C31D30510A28E933B25B0CB48619B024AEEF240A
```

---

> **Forkidele ja kloonidele see deklaratsioon ei laiene.** See puudutab üksnes
> originaalrepositooriumi [`accessone67/eesti-veebiarhiveerija`](https://github.com/accessone67/eesti-veebiarhiveerija)
> autori **Tambet Paide** ([@accessone67](https://github.com/accessone67))
> tegevust. Forkid ja kloonid on iseseisvad projektid ning nende haldajad
> vastutavad ise oma autorluse tõendamise eest.

## Seotud dokumendid

- [**TEAVITUSED.md**](TEAVITUSED.md) – asutustele saadetud vabatahtlike teavituste logi (samuti üksnes originaalrepositooriumi autori tegevuse kohta).
- [**LICENSE**](LICENSE) – MIT litsents (õiguslikult siduv).
- [**README.md**](README.md) – projekti üldine dokumentatsioon.
- [**OIGUSLIK-ANALUUS.md**](OIGUSLIK-ANALUUS.md) – õiguslik alus (Avaliku teabe seadus).
- [**CHANGELOG.md**](CHANGELOG.md) – versiooniajalugu.
