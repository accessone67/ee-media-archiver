# Panustamine

Aitäh, et soovid projekti panustada! Projekt arhiveerib Eesti veebiväljaandeid
ja avaliku sektori kontaktlehti Internet Archive'i Wayback Machine'i ning
jookseb täisautomaatselt GitHub Actions'is.

## Kuidas linke lisada

1. Tee repositooriumist **fork**.
2. Ava fail **`community.txt`**.
3. Lisa oma URL-id – iga link omaette reale:

   ```txt
   https://naide.ee/mingi-leht
   ```

4. Tee **pull request**.

## Reeglid

- Kasuta täisaadressi koos `https://` eesliitega.
- `#` algusega read on kommentaarid ja neid ignoreeritakse.
- Dublikaadid eemaldatakse automaatselt – `master.txt` on `community.txt`
  suhtes prioriteetne (esimene kirje jääb alles).
- Katkised lingid eemaldatakse automaatselt pärast kolme päeva pidevat
  ebaõnnestumist.

## Aruandlus

Iga jooksu järel uueneb **`STATUS.md`**, kus on näha kõik snapshotid (sh
kogukonna nimekirja omad) ja ebaõnnestunud lingid koos põhjustega.
