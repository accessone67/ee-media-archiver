#!/usr/bin/env bash
# =============================================================================
# Wayback Machine'i (Internet Archive) arhiveerimisskript.
#
# Loeb failist links.txt URL-id (iga rida = üks link) ja saadab iga URL-i
# Wayback Machine'i Save Page Now (SPN2) API-le.
#
# Autentimine (valikuline, kuid soovitatav):
#   Kui keskkonnamuutujad IA_ACCESS_KEY ja IA_SECRET_KEY on seatud, kasutab
#   skript autenditud päringuid (kõrgem rate-limit, stabiilsem).
#   Võtmed saad tasuta: https://archive.org/account/s3.php
#   Lisa need GitHubis: Settings -> Secrets and variables -> Actions.
#
# Kasutamine:
#   bash archive.sh                 # loeb vaikimisi faili links.txt
#   LINKS_FILE=muu.txt bash archive.sh
#   DELAY=5 bash archive.sh         # ooteaeg (s) päringute vahel
# =============================================================================

set -euo pipefail

LINKS_FILE="${LINKS_FILE:-links.txt}"
DELAY="${DELAY:-10}"

SUCCESS=0
FAILED=0

if [[ ! -f "${LINKS_FILE}" ]]; then
  echo "Viga: faili '${LINKS_FILE}' ei leitud." >&2
  exit 1
fi

echo "Loen linke failist: ${LINKS_FILE}"
echo "Ooteaeg päringute vahel: ${DELAY}s"
if [[ -n "${IA_ACCESS_KEY:-}" && -n "${IA_SECRET_KEY:-}" ]]; then
  echo "Autentimine: JAH (IA_ACCESS_KEY / IA_SECRET_KEY)"
else
  echo "Autentimine: EI (anonüümne – võib tabada rate-limit'i)"
fi
echo "-------------------------------------------"

archive_url() {
  local url="$1"
  local response http_code body

  echo "==> Arhiveerin: ${url}"

  if [[ -n "${IA_ACCESS_KEY:-}" && -n "${IA_SECRET_KEY:-}" ]]; then
    # Autenditud SPN2 API päring
    response=$(curl -sS -w "\n%{http_code}" -X POST "https://web.archive.org/save" \
      -H "Accept: application/json" \
      -H "Authorization: LOW ${IA_ACCESS_KEY}:${IA_SECRET_KEY}" \
      --data-urlencode "url=${url}" \
      -d "capture_all=1" \
      -d "skip_first_archive=1")
  else
    # Anonüümne päring
    response=$(curl -sS -w "\n%{http_code}" "https://web.archive.org/save/${url}")
  fi

  http_code=$(echo "${response}" | tail -n1)
  body=$(echo "${response}" | sed '$d')

  echo "    HTTP staatus: ${http_code}"
  echo "    Vastus: ${body}"

  if [[ "${http_code}" -ge 400 ]]; then
    echo "    HOIATUS: arhiveerimine ebaõnnestus (HTTP ${http_code})." >&2
    return 1
  fi

  return 0
}

while IFS= read -r line || [[ -n "${line}" ]]; do
  # Trimmi tühikud rea algusest/lõpust.
  url=$(printf '%s' "${line}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')

  # Jäta vahele tühjad read ja kommentaarid.
  [[ -z "${url}" || "${url}" == \#* ]] && continue

  if archive_url "${url}"; then
    SUCCESS=$((SUCCESS + 1))
  else
    FAILED=$((FAILED + 1))
  fi

  sleep "${DELAY}"
done < "${LINKS_FILE}"

echo "-------------------------------------------"
echo "Kokkuvõte: õnnestus ${SUCCESS}, ebaõnnestus ${FAILED}."

if [[ "${FAILED}" -gt 0 ]]; then
  echo "Mõni link jäi arhiveerimata – kontrolli ülaltoodud logi." >&2
  exit 1
fi

exit 0
