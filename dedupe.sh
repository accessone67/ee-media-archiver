#!/usr/bin/env bash
# =============================================================================
# Dublikaatide kontroll.
#
# Käib läbi kõik linkide failid (vaikimisi master.txt ja community.txt) ja
# kommenteerib automaatselt välja korduvad URL-id. Esimene kirje jääb alles,
# kõik järgnevad duplikaadid kommenteeritakse rea algusesse '#' lisamisega.
#
# Failide järjekord määrab prioriteedi: eespool olev fail võidab. Seega
# master.txt kirjeid ei kirjutata community.txt duplikaatide pärast üle.
#
# Seadistamine:
#   LINKS_FILES – failid tühikuga eraldatult (vaikimisi: master.txt community.txt)
# =============================================================================

set -uo pipefail

if [[ -n "${LINKS_FILES:-}" ]]; then
  FILES="${LINKS_FILES}"
else
  FILES="master.txt community.txt"
fi

declare -A SEEN=()
TOTAL=0

comment_out() {
  local file="$1" url="$2"
  local tmp="${file}.tmp"

  awk -v u="${url}" '
    {
      t = $0
      gsub(/^[ \t]+|[ \t]+$/, "", t)
      if (t == u) { print "# " t } else { print $0 }
    }
  ' "${file}" > "${tmp}"

  if grep -qxF "# ${url}" "${tmp}"; then
    mv "${tmp}" "${file}"
    return 0
  fi
  rm -f "${tmp}"
  return 1
}

for f in ${FILES}; do
  [[ -f "${f}" ]] || { echo "Hoiatus: faili '${f}' ei leitud – jätan vahele." >&2; continue; }

  mapfile -t lines < "${f}"
  queue=()

  for line in "${lines[@]}"; do
    url=$(printf '%s' "${line}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
    url="${url%$'\r'}"
    [[ -z "${url}" || "${url}" == \#* ]] && continue
    [[ "${url}" =~ ^https?:// ]] || continue

    # Normaliseeri võrdlusvõti: eemalda üks lõpu-kaldkriips.
    key="${url%/}"
    if [[ -n "${SEEN[$key]:-}" ]]; then
      queue+=("${url}")
    else
      SEEN["$key"]="$f"
    fi
  done

  for url in "${queue[@]}"; do
    if comment_out "${f}" "${url}"; then
      echo "Dublikaat välja kommenteeritud: ${url} (failis ${f})"
      TOTAL=$((TOTAL + 1))
    fi
  done
done

echo "Dublikaate kommenteeritud kokku: ${TOTAL}"
exit 0
