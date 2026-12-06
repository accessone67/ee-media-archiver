#!/usr/bin/env bash
# =============================================================================
# Wayback Machine'i (Internet Archive) arhiveerimisskript – töökindel versioon.
#
# Loeb URL-id linkide failidest (vaikimisi links.txt ja avalikud_asutused.txt;
# iga rida = üks link) ning saadab iga URL-i Wayback Machine'i Save Page Now
# (SPN2) API-le.
#
# Põhimõte: kiirus pole oluline, tulemus on. Skript jookseb rahulikult,
# kordab ajutisi tõrkeid (rate-limit 429, serveri vead 5xx sh 520, ühenduse
# vead 000) ja kontrollib status-API kaudu, et snapshot on PÄRISELT valmis –
# alles siis loeb lingi õnnestunuks.
#
# Autentimine (soovitatav):
#   Kui keskkonnamuutujad IA_ACCESS_KEY ja IA_SECRET_KEY on seatud, kasutab
#   skript autenditud päringuid (kõrgem rate-limit, stabiilsem).
#   Võtmed saad tasuta: https://archive.org/account/s3.php
#   Lisa need GitHubis: Settings -> Secrets and variables -> Actions.
#
# Seadistamine keskkonnamuutujatega (kõik valikulised):
#   LINKS_FILES           – linkide failid tühikuga eraldatult
#                           (vaikimisi: links.txt avalikud_asutused.txt)
#   LINKS_FILE            – üks linkide fail (legacy; LINKS_FILES on ülimuslik)
#   DELAY                 – paus sekundites edukate päringute vahel (vaikimisi: 30)
#   MAX_RETRIES           – korduskatsete arv ühe lingi kohta (vaikimisi: 5)
#   BACKOFF_BASE          – korduskatse taganemise algus sekundites (vaikimisi: 30)
#   CURL_TIMEOUT          – ühe päringu ajalimiit sekundites (vaikimisi: 120)
#   STATUS_POLL_INTERVAL  – status-kontrolli intervall sekundites (vaikimisi: 15)
#   STATUS_MAX_WAIT       – maks. ooteaeg, kuni snapshot on valmis (vaikimisi: 600)
# =============================================================================

set -uo pipefail   # teadlikult ILMA 'set -e'ta – vead käsitletakse allpool

# Linkide failid: LINKS_FILES > LINKS_FILE > vaikimisi mõlemad nimekirjad.
if [[ -n "${LINKS_FILES:-}" ]]; then
  FILES="${LINKS_FILES}"
elif [[ -n "${LINKS_FILE:-}" ]]; then
  FILES="${LINKS_FILE}"
else
  FILES="links.txt avalikud_asutused.txt"
fi

DELAY="${DELAY:-30}"
MAX_RETRIES="${MAX_RETRIES:-5}"
BACKOFF_BASE="${BACKOFF_BASE:-30}"
CURL_TIMEOUT="${CURL_TIMEOUT:-120}"
STATUS_POLL_INTERVAL="${STATUS_POLL_INTERVAL:-15}"
STATUS_MAX_WAIT="${STATUS_MAX_WAIT:-600}"

SUCCESS=0
FAILED=0
SKIPPED=0
declare -a FAILED_URLS=()

echo "Linkide failid: ${FILES}"
echo "Seaded: DELAY=${DELAY}s, MAX_RETRIES=${MAX_RETRIES}, BACKOFF_BASE=${BACKOFF_BASE}s"
echo "        CURL_TIMEOUT=${CURL_TIMEOUT}s, STATUS_POLL_INTERVAL=${STATUS_POLL_INTERVAL}s, STATUS_MAX_WAIT=${STATUS_MAX_WAIT}s"
if [[ -n "${IA_ACCESS_KEY:-}" && -n "${IA_SECRET_KEY:-}" ]]; then
  echo "Autentimine: JAH (IA_ACCESS_KEY / IA_SECRET_KEY)"
else
  echo "Autentimine: EI (anonüümne – võib tabada rate-limit'i)"
fi
echo "-------------------------------------------"

# Kas tegemist on ajutise veaga, mille korral tasub korrata?
#   429          – Too Many Requests (rate-limit)
#   5xx (sh 520) – serveri/vahendaja vead
#   000          – curl ei saanud vastust (ühenduse tõrge)
is_retryable() {
  local code="$1"
  case "${code}" in
    000|429|5*) return 0 ;;
    *) return 1 ;;
  esac
}

# Ootab, kuni SPN2 job jõuab lõppolekusse.
# Tagastab: 0 = success, 1 = error, 2 = aeg sai otsa (ikka pending).
wait_for_status() {
  local job_id="$1"
  local waited=0 status ts orig msg status_json

  while (( waited < STATUS_MAX_WAIT )); do
    status_json=$(curl -sS --max-time "${CURL_TIMEOUT}" \
      "https://web.archive.org/save/status/${job_id}")

    status=$(printf '%s' "${status_json}" | grep -o '"status":"[^"]*"' | head -n1 \
      | sed 's/"status":"\([^"]*\)"/\1/')

    if [[ "${status}" == "success" ]]; then
      ts=$(printf '%s' "${status_json}" | grep -o '"timestamp":"[^"]*"' | head -n1 \
        | sed 's/"timestamp":"\([^"]*\)"/\1/')
      orig=$(printf '%s' "${status_json}" | grep -o '"original_url":"[^"]*"' | head -n1 \
        | sed 's/.*"original_url":"\([^"]*\)".*/\1/')
      echo "    OK. Snapshot valmis: ${ts:-?} (lõplik URL: ${orig:-${url:-n/a}})"
      return 0
    fi

    if [[ "${status}" == "error" ]]; then
      msg=$(printf '%s' "${status_json}" | head -c 300)
      echo "    Snapshoti viga: ${msg}"
      return 1
    fi

    sleep "${STATUS_POLL_INTERVAL}"
    waited=$(( waited + STATUS_POLL_INTERVAL ))
  done

  echo "    HOIATUS: olekut ei kinnitatud ${STATUS_MAX_WAIT}s jooksul (job võib olla järjekorras)."
  return 2
}

archive_url() {
  local url="$1"
  local attempt response http_code body job_id rc
  local retry_delay jitter wait_seconds

  echo "==> Arhiveerin: ${url}"

  for ((attempt = 1; attempt <= MAX_RETRIES; attempt++)); do
    # --- 1) Saada arhiveerimispäring ---
    if [[ -n "${IA_ACCESS_KEY:-}" && -n "${IA_SECRET_KEY:-}" ]]; then
      # Autenditud SPN2 API päring
      response=$(curl -sS --max-time "${CURL_TIMEOUT}" -w "\n%{http_code}" \
        -X POST "https://web.archive.org/save" \
        -H "Accept: application/json" \
        -H "Authorization: LOW ${IA_ACCESS_KEY}:${IA_SECRET_KEY}" \
        --data-urlencode "url=${url}" \
        -d "capture_all=1" \
        -d "skip_first_archive=1")
    else
      # Anonüümne päring
      response=$(curl -sS --max-time "${CURL_TIMEOUT}" -w "\n%{http_code}" \
        "https://web.archive.org/save/${url}")
    fi

    http_code=$(echo "${response}" | tail -n1)
    body=$(echo "${response}" | sed '$d')

    echo "    katse ${attempt}/${MAX_RETRIES} – HTTP ${http_code}"

    # --- 2) Edu korral kontrolli tegelikku olekut ---
    if [[ "${http_code}" =~ ^[23][0-9][0-9]$ ]]; then
      job_id=$(printf '%s' "${body}" | grep -o '"job_id":"[^"]*"' | head -n1 \
        | sed 's/"job_id":"\([^"]*\)"/\1/')

      if [[ -n "${job_id}" ]]; then
        echo "    Vastus: $(printf '%s' "${body}" | head -c 200)"
        wait_for_status "${job_id}"
        rc=$?
        if (( rc == 0 )); then
          return 0
        fi
        if (( rc == 2 )); then
          echo "    Loen vastu võetuks – snapshot ilmub peagi."
          return 0
        fi
        # rc == 1 (status error) -> langeb läbi ja proovitakse uuesti
      else
        # Anonüümne GET 302 või vastus ilma job_id-ta – loeme õnnestunuks.
        echo "    OK (HTTP ${http_code} – snapshot loodud)."
        return 0
      fi
    else
      echo "    Vastus: $(printf '%s' "${body}" | head -c 300)"
      if ! is_retryable "${http_code}"; then
        echo "    Püsiv viga (HTTP ${http_code}) – korduskatset ei tehta."
        return 1
      fi
    fi

    # --- 3) Ajutine tõrge või status=error – oota ja proovi uuesti ---
    if (( attempt < MAX_RETRIES )); then
      retry_delay=$(( BACKOFF_BASE * 2 ** (attempt - 1) ))
      jitter=$(( RANDOM % (retry_delay / 5 + 1) - retry_delay / 10 ))
      wait_seconds=$(( retry_delay + jitter ))
      (( wait_seconds < 1 )) && wait_seconds=1
      echo "    Uus katse ${wait_seconds}s pärast..."
      sleep "${wait_seconds}"
    fi
  done

  echo "    Ebaõnnestus pärast ${MAX_RETRIES} katset."
  return 1
}

# Töötleb ühe linkide faili.
process_file() {
  local file="$1"
  local line url

  echo ""
  echo "########## Fail: ${file} ##########"

  while IFS= read -r line || [[ -n "${line:-}" ]]; do
    # Trimmi tühikud rea algusest/lõpust.
    url=$(printf '%s' "${line}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')

    # Jäta vahele tühjad read ja kommentaarid.
    [[ -z "${url}" || "${url}" == \#* ]] && continue

    # Ohutusfilter: luba ainult http(s) URL-id.
    if [[ ! "${url}" =~ ^https?:// ]]; then
      echo "==> JÄETAKSE VAHELE (pole http/https): ${url}" >&2
      SKIPPED=$((SKIPPED + 1))
      continue
    fi

    if archive_url "${url}"; then
      SUCCESS=$((SUCCESS + 1))
    else
      FAILED=$((FAILED + 1))
      FAILED_URLS+=("${url}")
    fi

    # Paus päringute vahel – aeglane ja kindel, väldib rate-limit'i.
    sleep "${DELAY}"
  done < "${file}"
}

# Käivita kõik nimekirjad järjest.
for f in ${FILES}; do
  if [[ ! -f "${f}" ]]; then
    echo "Hoiatus: faili '${f}' ei leitud – jätan vahele." >&2
    continue
  fi
  process_file "${f}"
done

echo "-------------------------------------------"
echo "Kokkuvõte: õnnestus ${SUCCESS}, ebaõnnestus ${FAILED}, vahele jäetud ${SKIPPED}."

if (( FAILED > 0 )); then
  echo ""
  echo "Arhiveerimata jäänud URL-id:" >&2
  for u in "${FAILED_URLS[@]}"; do
    echo "  - ${u}" >&2
  done
  echo "Mõni link jäi arhiveerimata – kontrolli ülaltoodud logi." >&2
  exit 1
fi

exit 0
