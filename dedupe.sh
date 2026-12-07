#!/usr/bin/env bash
# =============================================================================
# Duplikaatide kontroll ja eemaldamine (single-pass, atomaarne).
#
# Käib läbi kõik linkide failid ja kommenteerib välja korduvad URL-id.
# Esimene kirje jääb alles, kõik järgnevad duplikaadid kommenteeritakse rea
# algusesse '#' lisamisega (nii failisisesed kui failidevahelised duplikaadid).
#
# Failide järjekord määrab prioriteedi: eespool olev fail võidab. Seega
# master.txt kirjeid ei kirjutata community.txt duplikaatide pärast üle.
#
# Toetab valikulist inimloetavat nimetust rea lõpus:
#   https://www.riigikohus.ee/et/kontaktid # Riigikohus
# Võrdluses kasutatakse AINULT rea URL-i osa (enne '[[:space:]]+#') ja
# '# Nimetus' kommentaar säilitatakse täpselt muutumatuna:
#   URL # Nimi  <->  # URL # Nimi
#
# Võrdlusvõti normaliseeritakse RFC 3986 kohaselt:
#   - skeem ja host väiketähtedeks
#   - vaikeport eemaldatakse (:80 http-l, :443 https-il)
#   - #fragment eemaldatakse
#   - lõpu-kaldkriipsud eemaldatakse
#   - path ja query säilitatakse tõstutundlikult
#
# Seadistamine:
#   LINKS_FILES – failid tühikuga eraldatult (vaikimisi: master.txt community.txt)
#   LINKS_FILE   – üks linkide fail (legacy; LINKS_FILES on ülimuslik)
#
# Kasutamine:
#   bash dedupe.sh          – parandab faile (atomaarne ülekirjutus)
#   bash dedupe.sh --check  – ei muuda faile; väljub koodiga 1, kui leidub
#                             duplikaate (CI / dry-run jaoks)
# =============================================================================

set -uo pipefail

CHECK_ONLY=0
if [[ "${1:-}" == "--check" ]]; then
  CHECK_ONLY=1
elif [[ -n "${1:-}" ]]; then
  echo "Viga: tundmatu argument '${1}' (toetatud: --check)" >&2
  exit 2
fi

# Linkide failid: LINKS_FILES > LINKS_FILE > vaikimisi mõlemad nimekirjad.
if [[ -n "${LINKS_FILES:-}" ]]; then
  FILES="${LINKS_FILES}"
elif [[ -n "${LINKS_FILE:-}" ]]; then
  FILES="${LINKS_FILE}"
else
  FILES="master.txt community.txt"
fi

# Faililoend Bashi massiivi – väldib sõnadeks jagamist ja globbingut.
read -ra FILES_ARR <<< "${FILES}"

# Normaliseerimisprogramm. URL tuleb ENVIRON kaudu (mitte awk -v), et
# kaldkriipsud ja muud märgid ei põhjustaks escape-vigu.
NORM_AWK='
function norm(u,    l, scheme, rest, authority, path, host, port, colon, out) {
  sub(/#.*$/, "", u)          # eemalda #fragment
  sub(/\/+$/, "", u)          # eemalda lõpu-kaldkriipsud
  l = tolower(u)              # skeemi tuvastamiseks (path/query jääb alles)
  if (match(l, /^http:\/\//)) { scheme="http";  rest=substr(u, 8) }
  else if (match(l, /^https:\/\//)) { scheme="https"; rest=substr(u, 9) }
  else return u

  idx = index(rest, "/")
  if (idx == 0) { authority = rest; path = "" }
  else { authority = substr(rest, 1, idx-1); path = substr(rest, idx) }

  host = authority; port = ""; colon = 0
  for (i = length(authority); i > 0; i--) {
    if (substr(authority, i, 1) == ":") { colon = i; break }
  }
  if (colon > 0) { host = substr(authority, 1, colon-1); port = substr(authority, colon+1) }

  host = tolower(host)
  if ((scheme == "http" && port == "80") || (scheme == "https" && port == "443")) { port = "" }

  out = scheme "://" host
  if (port != "") { out = out ":" port }
  out = out path
  return out
}
BEGIN { u = ENVIRON["TARGET_URL"]; print norm(u) }
'

# Eraldab realt URL-i osa (enne '[[:space:]]+#'); säilitab võimaliku nimetuse.
url_part() {
  local t="$1"
  if [[ "${t}" =~ ^(https?://[^[:space:]]+)[[:space:]]+#(.*)$ ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
  else
    printf '%s' "${t}"
  fi
}

declare -A SEEN=()
TOTAL=0
FOUND_DUP=0

for f in "${FILES_ARR[@]}"; do
  if [[ ! -f "${f}" ]]; then
    echo "Hoiatus: faili '${f}' ei leitud – jätan vahele." >&2
    continue
  fi

  changed=0
  tmp=""

  if (( CHECK_ONLY )); then
    # Mitte-destruktiivne režiim: ainult skaneeri.
    while IFS= read -r line; do
      t=$(printf '%s' "${line}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
      t="${t%$'\r'}"
      [[ -z "${t}" || "${t}" == \#* ]] && continue
      url=$(url_part "${t}")
      [[ "${url}" =~ ^https?:// ]] || continue
      key=$(TARGET_URL="${url}" awk "${NORM_AWK}")
      if [[ -n "${SEEN[$key]:-}" ]]; then
        FOUND_DUP=1
        TOTAL=$((TOTAL + 1))
      else
        SEEN["$key"]="$f"
      fi
    done < "${f}"
    continue
  fi

  tmp="$(mktemp "${f}.tmp.XXXXXX")"

  while IFS= read -r line; do
    t=$(printf '%s' "${line}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
    t="${t%$'\r'}"
    if [[ -z "${t}" || "${t}" == \#* ]]; then
      printf '%s\n' "${line}" >> "${tmp}"
      continue
    fi
    url=$(url_part "${t}")
    if [[ ! "${url}" =~ ^https?:// ]]; then
      printf '%s\n' "${line}" >> "${tmp}"
      continue
    fi

    key=$(TARGET_URL="${url}" awk "${NORM_AWK}")
    if [[ -n "${SEEN[$key]:-}" ]]; then
      printf '# %s\n' "${t}" >> "${tmp}"
      changed=1
      TOTAL=$((TOTAL + 1))
    else
      SEEN["$key"]="$f"
      printf '%s\n' "${line}" >> "${tmp}"
    fi
  done < "${f}"

  # Kirjuta fail atomaarselt üle ainult siis, kui selles tehti muudatus.
  if (( changed )); then
    mv "${tmp}" "${f}"
  else
    rm -f "${tmp}"
  fi
done

if (( CHECK_ONLY )); then
  if (( FOUND_DUP )); then
    echo "Leiti duplikaate: ${TOTAL}" >&2
    exit 1
  fi
  echo "Duplikaate ei leitud."
  exit 0
fi

echo "Duplikaate kommenteeritud kokku: ${TOTAL}"
exit 0
