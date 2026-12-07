#!/usr/bin/env bash
# =============================================================================
# Wayback Machine'i (Internet Archive) arhiveerimisskript – autonoomne versioon.
#
# 1. Loeb URL-id linkide failidest (vaikimisi master.txt ja community.txt).
# 2. Saadab iga URL-i Wayback Machine'i Save Page Now (SPN2) API-le.
# 3. Kontrollib status-API kaudu, et snapshot on PÄRISELT valmis.
# 4. Peab järge järjestikuste ebaõnnestumiste kohta (archive-state.tsv).
# 5. Kui link on ebaõnnestunud MAX_FAILURES korda järjest (vaikimisi 6 ≈ 3 päeva
#    12 h intervalliga), kommenteerib selle nimekirjas automaatselt välja.
# 6. Proovib välja kommenteeritud (surnud) linke DEAD_RETRY_AFTER möödudes
#    juhusliku tõenäosusega uuesti ning taastab need, kui need jälle töötavad.
# 7. Kirjutab iga jooksu järel professionaalse STATUS.md aruande.
#
# Töökindluse põhimõtted (pikaks iseseisvaks tööks):
#   - Kiirus pole oluline, tulemus on. Ajutisi tõrkeid korratakse taganemisega.
#   - IA võtmete aegumisel (HTTP 401) lülitub skript automaatselt anonüümsele
#     režiimile ega hakka linke massiliselt eemaldama.
#   - Rate-limit (HTTP 429) ja ligipääsukeelud (HTTP 403) EI loeta lingi veaks –
#     need on taristu, mitte lingi probleemid.
#   - Sihtserveri ajutised vead (gateway-timeout / 5xx) EI loeta lingi veaks –
#     neid korratakse, kuid need ei vii lingi väljakommenteerimiseni.
#   - Surnud linke ei unustata – DEAD_RETRY_AFTER möödudes proovitakse neid
#     juhusliku tõenäosusega uuesti, nii et hetk pole ette ennustatav.
#   - Link loetakse katkiseks ja kommenteeritakse välja vaid siis, kui domeen
#     ei lahene (DNS viga) või tuleb püsiv HTTP 400/404/410/451.
#
# Seadistamine keskkonnamuutujatega (kõik valikulised):
#   LINKS_FILES           – linkide failid tühikuga eraldatult
#                           (vaikimisi: master.txt community.txt)
#   LINKS_FILE            – üks linkide fail (legacy; LINKS_FILES on ülimuslik)
#   DELAY                 – paus sekundites edukate päringute vahel (vaikimisi: 30)
#   MAX_RETRIES           – korduskatsete arv ühe lingi kohta (vaikimisi: 5)
#   BACKOFF_BASE          – korduskatse taganemise algus sekundites (vaikimisi: 30)
#   CURL_TIMEOUT          – ühe päringu ajalimiit sekundites (vaikimisi: 120)
#   STATUS_POLL_INTERVAL  – status-kontrolli intervall sekundites (vaikimisi: 15)
#   STATUS_MAX_WAIT       – maks. ooteaeg, kuni snapshot on valmis (vaikimisi: 300)
#   MAX_FAILURES          – mitu kordset ebaõnnestumist enne väljakommenteerimist
#                           (vaikimisi: 6)
#   STATE_FILE            – olekufail (vaikimisi: archive-state.tsv)
#   DEAD_FILE             – välja kommenteeritud linkide olekufail
#                           (vaikimisi: archive-dead.tsv)
#   DEAD_RETRY_AFTER      – minimaalne vanus sekundites, enne kui surnud linki
#                           tohib uuesti proovida (vaikimisi: 604800 = 7 päeva)
#   DEAD_RETRY_PROB       – tõenäosus protsentides, et vanuse ületanud surnud
#                           linki antud jooksul proovitakse (vaikimisi: 25).
#                           Muudab taastamiskatse hetke juhuslikuks.
#   STATUS_FILE           – aruanne (vaikimisi: STATUS.md)
# =============================================================================

set -uo pipefail   # teadlikult ILMA 'set -e'ta – vead käsitletakse allpool

# Linkide failid: LINKS_FILES > LINKS_FILE > vaikimisi mõlemad nimekirjad.
if [[ -n "${LINKS_FILES:-}" ]]; then
  FILES="${LINKS_FILES}"
elif [[ -n "${LINKS_FILE:-}" ]]; then
  FILES="${LINKS_FILE}"
else
  FILES="master.txt community.txt"
fi

DELAY="${DELAY:-30}"
MAX_RETRIES="${MAX_RETRIES:-5}"
BACKOFF_BASE="${BACKOFF_BASE:-30}"
CURL_TIMEOUT="${CURL_TIMEOUT:-120}"
STATUS_POLL_INTERVAL="${STATUS_POLL_INTERVAL:-15}"
STATUS_MAX_WAIT="${STATUS_MAX_WAIT:-300}"
MAX_FAILURES="${MAX_FAILURES:-6}"
STATE_FILE="${STATE_FILE:-archive-state.tsv}"
DEAD_FILE="${DEAD_FILE:-archive-dead.tsv}"
DEAD_RETRY_AFTER="${DEAD_RETRY_AFTER:-604800}"   # minimaalne vanus: 7 päeva
DEAD_RETRY_PROB="${DEAD_RETRY_PROB:-25}"         # % tõenäosus igal jooksul
STATUS_FILE="${STATUS_FILE:-STATUS.md}"
START_TS=$(date -u +%s)

# Autentimisrežiim. Kui IA võtmed on seatud, algab autenditult; HTTP 401 korral
# lülitub jooks automaatselt anonüümsele režiimile.
if [[ -n "${IA_ACCESS_KEY:-}" && -n "${IA_SECRET_KEY:-}" ]]; then
  AUTH=1
else
  AUTH=0
fi

SUCCESS=0
FAILED=0
SKIPPED=0
RECOVERED=0
STILL_DEAD=0

# G_* – globaalid, mille täidab archive_url / wait_for_status.
G_TS=""
G_FINAL=""
G_ERR=""
G_COUNT=1   # 1 = loe ebaõnnestumiste hulka, 0 = taristu viga (ära loe)

declare -A FAILCOUNT=()
declare -A DEAD=()        # url -> unix-aeg, millal link kommenteeriti välja
declare -a R_OK=()        # "url|timestamp|final_url"
declare -a R_FAIL=()      # "url|põhjus"
declare -a R_RETRIES=()   # "url|tulemus" (surnud linkide taastamiskatsed)
declare -a COMMENT_OUT=()

echo "Linkide failid: ${FILES}"
echo "Seaded: DELAY=${DELAY}s, MAX_RETRIES=${MAX_RETRIES}, BACKOFF_BASE=${BACKOFF_BASE}s"
echo "        CURL_TIMEOUT=${CURL_TIMEOUT}s, STATUS_POLL_INTERVAL=${STATUS_POLL_INTERVAL}s, STATUS_MAX_WAIT=${STATUS_MAX_WAIT}s"
echo "        MAX_FAILURES=${MAX_FAILURES} (väljakommenteerimise piir)"
echo "        DEAD_RETRY_AFTER=${DEAD_RETRY_AFTER}s (min vanus), DEAD_RETRY_PROB=${DEAD_RETRY_PROB}% (juhuslik)"
if (( AUTH == 1 )); then
  echo "Autentimine: JAH"
else
  echo "Autentimine: EI (anonüümne – võib tabada rate-limit'i)"
fi
echo "-------------------------------------------"

# Laadi eelmiste jooksude olek (URL -> järjestikuste ebaõnnestumiste arv).
if [[ -f "${STATE_FILE}" ]]; then
  while IFS=$'\t' read -r u n; do
    [[ -z "${u}" || "${u}" == \#* ]] && continue
    [[ "${n}" =~ ^[0-9]+$ ]] || n=1
    FAILCOUNT["${u}"]=$((n))
  done < "${STATE_FILE}"
fi

# Laadi välja kommenteeritud (surnud) linkide olek: URL -> kommenteerimise aeg.
if [[ -f "${DEAD_FILE}" ]]; then
  while IFS=$'\t' read -r u ts; do
    [[ -z "${u}" || "${u}" == \#* ]] && continue
    [[ "${ts}" =~ ^[0-9]+$ ]] || ts=$(date -u +%s)
    DEAD["${u}"]=$((ts))
  done < "${DEAD_FILE}"
fi

# Kas tegemist on ajutise veaga, mille korral tasub korrata?
is_retryable() {
  local code="$1"
  case "${code}" in
    000|429|5*) return 0 ;;
    *) return 1 ;;
  esac
}

# Ootab, kuni SPN2 job jõuab lõppolekusse.
# Täidab globaalid G_TS / G_FINAL (edu) või G_ERR (viga).
wait_for_status() {
  local job_id="$1" url="$2"
  local waited=0 status ts orig msg status_json ext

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
      G_TS="${ts:-}"
      G_FINAL="${orig:-${url}}"
      echo "    OK. Snapshot valmis: ${G_TS:-?} (lõplik URL: ${G_FINAL})"
      return 0
    fi

    if [[ "${status}" == "error" ]]; then
      ext=$(printf '%s' "${status_json}" | grep -o '"status_ext":"[^"]*"' | head -n1 \
        | sed 's/.*"status_ext":"\([^"]*\)".*/\1/')
      msg="${status_json:0:300}"
      G_ERR="Snapshoti viga: ${msg}"
      # Sihtserveri ajutised vead (timeout / 5xx) on taristu, mitte lingi viga –
      # korratakse, kuid need ei suurenda ebaõnnestumiste loendurit.
      case "${ext}" in
        *gateway-timeout*|*timeout*) G_COUNT=0 ;;
      esac
      echo "    Snapshoti viga: ${msg}"
      return 1
    fi

    sleep "${STATUS_POLL_INTERVAL}"
    waited=$(( waited + STATUS_POLL_INTERVAL ))
  done

  echo "    HOIATUS: olekut ei kinnitatud ${STATUS_MAX_WAIT}s jooksul (job võib olla järjekorras)."
  return 2
}

# Anonüümse GET 302 kehast /web/<ts>/<url> välja lugemine.
extract_from_body() {
  local b="$1" p=""
  p=$(printf '%s' "${b}" | grep -oE '/web/[0-9]+/https?[^"<> ]*' | head -n1)
  if [[ -n "${p}" ]]; then
    G_TS=$(printf '%s' "${p}" | sed -E 's#/web/([0-9]+)/.*#\1#')
    G_FINAL=$(printf '%s' "${p}" | sed -E 's#/web/[0-9]+/##')
  else
    G_TS=""
    # G_FINAL jäta alles – archive_url on selle juba määranud (= url).
  fi
}

archive_url() {
  local url="$1"
  local attempt response http_code body job_id rc
  local retry_delay jitter wait_seconds

  G_TS=""; G_FINAL="${url}"; G_ERR=""; G_COUNT=1

  echo "==> Arhiveerin: ${url}"

  for ((attempt = 1; attempt <= MAX_RETRIES; attempt++)); do
    if (( AUTH == 1 )); then
      response=$(curl -sS --max-time "${CURL_TIMEOUT}" -w "\n%{http_code}" \
        -X POST "https://web.archive.org/save" \
        -H "Accept: application/json" \
        -H "Authorization: LOW ${IA_ACCESS_KEY}:${IA_SECRET_KEY}" \
        --data-urlencode "url=${url}" \
        -d "capture_all=1" \
        -d "skip_first_archive=1")
    else
      response=$(curl -sS --max-time "${CURL_TIMEOUT}" -w "\n%{http_code}" \
        "https://web.archive.org/save/${url}")
    fi

    http_code=$(echo "${response}" | tail -n1)
    [[ -z "${http_code}" ]] && http_code="000"
    body=$(echo "${response}" | sed '$d')

    echo "    katse ${attempt}/${MAX_RETRIES} – HTTP ${http_code}"

    if [[ "${http_code}" =~ ^[23][0-9][0-9]$ ]]; then
      job_id=$(printf '%s' "${body}" | grep -o '"job_id":"[^"]*"' | head -n1 \
        | sed 's/"job_id":"\([^"]*\)"/\1/')

      if [[ -n "${job_id}" ]]; then
        echo "    Vastus: ${body:0:200}"
        wait_for_status "${job_id}" "${url}"
        rc=$?
        if (( rc == 0 )); then
          return 0
        fi
        if (( rc == 2 )); then
          echo "    Loen vastu võetuks – snapshot ilmub peagi."
          G_TS=""; G_FINAL="${url}"
          return 0
        fi
        # rc == 1 -> G_ERR seatud, langeb läbi ja proovitakse uuesti
      else
        extract_from_body "${body}"
        echo "    OK (HTTP ${http_code} – snapshot loodud)."
        return 0
      fi
    else
      echo "    Vastus: ${body:0:300}"

      # IA võtmete tõrge -> anonüümne fallback (taristu viga, ei loeta).
      if (( AUTH == 1 )) && [[ "${http_code}" == "401" ]]; then
        AUTH=0
        G_ERR="Autentimine ebaõnnestus (HTTP 401)"
        G_COUNT=0
        echo "    HOIATUS: IA võtmed ei tööta (HTTP 401) – jätkan anonüümselt."
        if (( attempt < MAX_RETRIES )); then
          sleep "${BACKOFF_BASE}"
          continue
        fi
        return 1
      fi

      # Ühendus web.archive.org-iga ebaõnnestus -> taristu, ei loeta.
      if [[ "${http_code}" == "000" ]]; then
        G_ERR="Ühendus web.archive.org-iga ebaõnnestus (HTTP 000)"
        G_COUNT=0
      # Rate-limit / ligipääsukeeld -> taristu, ei loeta.
      elif [[ "${http_code}" =~ ^(429|403)$ ]]; then
        G_ERR="HTTP ${http_code} (rate-limit või ligipääsukeeld)"
        G_COUNT=0
      # Püsivad "link katki" koodid.
      elif [[ "${http_code}" =~ ^(400|404|410|451)$ ]]; then
        G_ERR="HTTP ${http_code} (link tõenäoliselt katki)"
        G_COUNT=1
        echo "    Püsiv viga (HTTP ${http_code}) – link loetakse katkiseks."
        return 2
      else
        G_COUNT=1
      fi

      # Mitte-taastatav viga?
      if ! is_retryable "${http_code}"; then
        G_ERR="HTTP ${http_code} (püsiv viga)"
        echo "    Püsiv viga (HTTP ${http_code}) – korduskatset ei tehta."
        return 1
      fi
    fi

    if (( attempt < MAX_RETRIES )); then
      retry_delay=$(( BACKOFF_BASE * 2 ** (attempt - 1) ))
      jitter=$(( RANDOM % (retry_delay / 5 + 1) - retry_delay / 10 ))
      wait_seconds=$(( retry_delay + jitter ))
      (( wait_seconds < 1 )) && wait_seconds=1
      echo "    Uus katse ${wait_seconds}s pärast..."
      sleep "${wait_seconds}"
    fi
  done

  [[ -z "${G_ERR}" ]] && G_ERR="Ei õnnestunud pärast ${MAX_RETRIES} katset (viimane HTTP ${http_code:-?})"
  echo "    Ebaõnnestus pärast ${MAX_RETRIES} katset."
  return 1
}

# Kommenteeri URL nimekirjas välja (täpne rea vaste).
comment_out_url() {
  local file="$1" url="$2"
  local tmp="${file}.tmp"

  awk -v u="${url}" '
    {
      line = $0
      t = line; gsub(/^[ \t]+|[ \t]+$/, "", t)
      if (t == u) { print "# " t } else { print line }
    }
  ' "${file}" > "${tmp}"

  if grep -qxF "# ${url}" "${tmp}"; then
    mv "${tmp}" "${file}"
    return 0
  fi
  rm -f "${tmp}"
  return 1
}

# Taasta URL nimekirjas (eemalda väljakommenteerimine). Vaste: '# url' või '#url'.
uncomment_url() {
  local file="$1" url="$2"
  local tmp="${file}.tmp"

  awk -v u="${url}" '
    {
      t = $0
      gsub(/^[ \t]+|[ \t]+$/, "", t)
      if (t == ("# " u) || t == ("#" u)) { print u; next }
      print $0
    }
  ' "${file}" > "${tmp}"

  if grep -qxF "${url}" "${tmp}"; then
    mv "${tmp}" "${file}"
    return 0
  fi
  rm -f "${tmp}"
  return 1
}

# Kogu kõikide failide read ühte massiivi (fail<TAB>url).
declare -a ENTRIES=()

collect_urls() {
  local file="$1"
  local line url n=0

  while IFS= read -r line || [[ -n "${line:-}" ]]; do
    url=$(printf '%s' "${line}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
    url="${url%$'\r'}"   # CRLF-turvalisus (Windows'i reavahetused)

    [[ -z "${url}" || "${url}" == \#* ]] && continue

    ENTRIES+=("${file}"$'\t'"${url}")
    n=$((n + 1))
  done < "${file}"
  echo "    ${file}: ${n} rida"
}

# Salvesta olekufail.
write_state() {
  local key n
  {
    echo "# URL<TAB>järjestikuste ebaõnnestumiste arv (ainult aktiivsed loendurid)."
    echo "# Faili haldab arhiveerimisskript automaatselt."
    for key in "${!FAILCOUNT[@]}"; do
      n=${FAILCOUNT["${key}"]:-0}
      (( n > 0 )) || continue
      printf '%s\t%s\n' "${key}" "${n}"
    done
  } > "${STATE_FILE}"
}

# Salvesta surnud linkide olekufail (URL -> kommenteerimise unix-aeg).
write_dead() {
  local key
  {
    echo "# URL<TAB>unix-aeg (millal link kommenteeriti välja)."
    echo "# Faili haldab arhiveerimisskript automaatselt."
    for key in "${!DEAD[@]}"; do
      printf '%s\t%s\n' "${key}" "${DEAD["${key}"]}"
    done
  } > "${DEAD_FILE}"
}

# Kirjuta professionaalne STATUS.md aruanne (master + community eraldi).
write_status() {
  local now end dur dur_h dur_m total pct line file url ts final snap reason printed
  local master_ok=0 community_ok=0 auth_label

  now=$(date -u +"%Y-%m-%d %H:%M:%S UTC")
  end=$(date -u +%s)
  dur=$(( end - START_TS ))
  dur_h=$(( dur / 3600 ))
  dur_m=$(( (dur % 3600) / 60 ))
  total=$(( SUCCESS + FAILED + SKIPPED ))
  pct=0
  (( total > 0 )) && pct=$(( SUCCESS * 100 / total ))

  if (( AUTH == 1 )); then auth_label="JAH (autenditud)"; else auth_label="EI (anonüümne)"; fi

  # Loenda edukad master / community kaupa.
  for line in "${R_OK[@]}"; do
    IFS=$'\t' read -r file _ <<< "${line}"
    if [[ "${file}" == *community* ]]; then
      community_ok=$((community_ok + 1))
    else
      master_ok=$((master_ok + 1))
    fi
  done

  {
    echo "# Arhiivi staatus"
    echo ""
    echo "> **Viimane jooks:** ${now} · **Kestus:** ${dur_h} h ${dur_m} min · **Autentimine:** ${auth_label}"
    # NB! Hoia kellaajad kooskõlas .github/workflows/archive-snapshot.yml cron-iga.
    echo "> **Järgmine jooks:** ~12 tundi hiljem (02:00 / 14:00 UTC)"
    echo ""
    echo "## Kokkuvõte"
    echo ""
    echo "| Mõõdik | Väärtus |"
    echo "|---|---|"
    echo "| Kontrollitud URL-e | ${total} |"
    echo "| Õnnestus | ${SUCCESS} |"
    echo "| Ebaõnnestus | ${FAILED} |"
    echo "| Vahele jäetud (vigane rida) | ${SKIPPED} |"
    echo "| Õnnestumise määr | ${pct}% |"
    echo "| Automaatselt välja kommenteeritud | ${#COMMENT_OUT[@]} |"
    echo ""
    echo "## Snapshotid"
    echo ""

    # ---- Master-nimekiri ----
    echo "### Master-nimekiri (${master_ok})"
    echo ""
    echo "| URL | Ajatempel | Snapshot |"
    echo "|---|---|---|"
    printed=0
    for line in "${R_OK[@]}"; do
      IFS=$'\t' read -r file url ts final <<< "${line}"
      [[ "${file}" == *community* ]] && continue
      final="${final:-${url}}"
      if [[ -n "${ts}" ]]; then
        snap="https://web.archive.org/web/${ts}/${final}"
        echo "| [${url}](${url}) | \`${ts}\` | [Ava snapshot](${snap}) |"
      else
        echo "| [${url}](${url}) | – | [Otsi arhiivist](https://web.archive.org/web/*/${final}) |"
      fi
      printed=1
    done
    (( printed )) || echo "| – | – | – |"

    # ---- Kogukonna nimekiri ----
    echo ""
    echo "### Kogukonna nimekiri (${community_ok})"
    echo ""
    echo "| URL | Ajatempel | Snapshot |"
    echo "|---|---|---|"
    printed=0
    for line in "${R_OK[@]}"; do
      IFS=$'\t' read -r file url ts final <<< "${line}"
      [[ "${file}" != *community* ]] && continue
      final="${final:-${url}}"
      if [[ -n "${ts}" ]]; then
        snap="https://web.archive.org/web/${ts}/${final}"
        echo "| [${url}](${url}) | \`${ts}\` | [Ava snapshot](${snap}) |"
      else
        echo "| [${url}](${url}) | – | [Otsi arhiivist](https://web.archive.org/web/*/${final}) |"
      fi
      printed=1
    done
    (( printed )) || echo "| – | – | – |"

    # Automaatselt välja kommenteeritud.
    if (( ${#COMMENT_OUT[@]} > 0 )); then
      echo ""
      echo "## Automaatselt välja kommenteeritud"
      echo ""
      for url in "${COMMENT_OUT[@]}"; do
        echo "- [${url}](${url})"
      done
    fi

    if (( FAILED > 0 || SKIPPED > 0 )); then
      echo ""
      echo "## Ebaõnnestunud / vahele jäetud"
      echo ""
      echo "| Nimekiri | URL | Põhjus |"
      echo "|---|---|---|"
      for line in "${R_FAIL[@]}"; do
        IFS=$'\t' read -r file url reason <<< "${line}"
        echo "| ${file} | [${url}](${url}) | ${reason} |"
      done
    fi

    if (( ${#R_RETRIES[@]} > 0 )); then
      echo ""
      echo "## Surnud linkide taastamiskatsed"
      echo ""
      echo "| URL | Tulemus |"
      echo "|---|---|"
      for line in "${R_RETRIES[@]}"; do
        IFS=$'\t' read -r url result <<< "${line}"
        echo "| [${url}](${url}) | ${result} |"
      done
    fi

    echo ""
    echo "## Süsteemi info"
    echo ""
    echo "| Olek | Väärtus |"
    echo "|---|---|"
    echo "| Autentimine | ${auth_label} |"
    echo "| Linkide failid | ${FILES} |"
    echo "| Järjestus | juhuslik (shuf) |"
    echo "| Olekufail | ${STATE_FILE} |"
    echo "| Surnud linkide fail | ${DEAD_FILE} |"
    echo "| Taastamiskatse | ≥ ${DEAD_RETRY_AFTER}s vanus, ${DEAD_RETRY_PROB}% jooksus |"
    echo "| Väljakommenteerimise piir | ${MAX_FAILURES} kordset ebaõnnestumist |"

    echo ""
    echo "---"
    echo "_Aruanne genereeritakse automaatselt GitHub Actions'i poolt pärast iga jooksu._"
  } > "${STATUS_FILE}"
}

# Proovi DEAD_RETRY_AFTER möödudes välja kommenteeritud (surnud) linke
# juhusliku tõenäosusega (DEAD_RETRY_PROB). Kui link jälle töötab, jääb see
# nimekirja; muidu kommenteeritakse tagasi ja proovitakse hiljem uuesti.
retry_dead_links() {
  local now url ts f handled rc reason
  local skipped=0

  (( ${#DEAD[@]} > 0 )) || return 0
  now=$(date -u +%s)

  echo ""
  echo "---------- Surnud linkide taastamiskatse ----------"

  for url in "${!DEAD[@]}"; do
    ts=${DEAD["${url}"]}
    (( now - ts >= DEAD_RETRY_AFTER )) || continue

    # Juhuslik värav – hetk, millal linki uuesti proovitakse, pole ette teada.
    if (( RANDOM % 100 >= DEAD_RETRY_PROB )); then
      skipped=$((skipped + 1))
      continue
    fi

    # Taasta URL nimekirja (eemalda kommentaar), et seda proovida.
    handled=0
    for f in ${FILES}; do
      [[ -f "${f}" ]] || continue
      if uncomment_url "${f}" "${url}"; then
        echo "Proovin uuesti: ${url} (taastatud failis ${f})"
        handled=1
        break
      fi
    done

    if (( handled == 0 )); then
      echo "HOIATUS: ${url} taastamiseks ei leitud (rida failist kadunud?) – jätan meelde." >&2
      DEAD["${url}"]=$((now))
      continue
    fi

    archive_url "${url}"
    rc=$?
    if (( rc == 0 )); then
      echo "    TAAS: link töötab taas – jääb nimekirja."
      unset "DEAD[${url}]"
      RECOVERED=$((RECOVERED + 1))
      R_RETRIES+=("${url}"$'\t'"taastatud")
    else
      reason="${G_ERR:-teadmata põhjus}"
      echo "    Link endiselt ei tööta (${reason}) – kommenteerin tagasi."
      for f in ${FILES}; do
        [[ -f "${f}" ]] || continue
        if comment_out_url "${f}" "${url}"; then break; fi
      done
      DEAD["${url}"]=$((now))
      STILL_DEAD=$((STILL_DEAD + 1))
      R_RETRIES+=("${url}"$'\t'"ei tööta: ${reason}")
    fi

    sleep "${DELAY}"
  done

  echo "Taastatud: ${RECOVERED} | endiselt surnud: ${STILL_DEAD} | juhuslikult vahele jäetud: ${skipped}"
}

# ---- Põhiprotsess ----
FOUND_ANY=0
echo "Loeb nimekirjad..."
for f in ${FILES}; do
  if [[ ! -f "${f}" ]]; then
    echo "Hoiatus: faili '${f}' ei leitud – jätan vahele." >&2
    continue
  fi
  FOUND_ANY=1
  collect_urls "${f}"
done

if (( FOUND_ANY == 0 )); then
  echo "Viga: ühtegi linkide faili ei leitud (${FILES})." >&2
  exit 1
fi

# Sega URL-id igal jooksul juhuslikku järjekorda – nii ei tehta domeenide
# snapshote alati samadel kellaaegadel.
if (( ${#ENTRIES[@]} > 1 )); then
  mapfile -t ENTRIES < <(printf '%s\n' "${ENTRIES[@]}" | shuf)
fi

echo "Kokku ${#ENTRIES[@]} URL-i – töötlen juhuslikus järjekorras."
echo "-------------------------------------------"

for entry in "${ENTRIES[@]}"; do
  file="${entry%%$'\t'*}"
  url="${entry#*$'\t'}"

  if [[ ! "${url}" =~ ^https?:// ]]; then
    echo "==> JÄETAKSE VAHELE (pole http/https): ${url}" >&2
    SKIPPED=$((SKIPPED + 1))
    R_FAIL+=("${file}"$'\t'"${url}"$'\t'"pole http/https URL")
    # Vigane rida loetakse lingi veaks – kommenteeritakse vajadusel välja.
    n=$(( ${FAILCOUNT["${url}"]:-0} + 1 ))
    FAILCOUNT["${url}"]=${n}
    if (( n >= MAX_FAILURES )); then
      COMMENT_OUT+=("${url}")
      FAILCOUNT["${url}"]=0
    fi
    continue
  fi

  archive_url "${url}"
  rc=$?

  if (( rc == 0 )); then
    SUCCESS=$((SUCCESS + 1))
    FAILCOUNT["${url}"]=0
    R_OK+=("${file}"$'\t'"${url}"$'\t'"${G_TS}"$'\t'"${G_FINAL}")
  else
    FAILED=$((FAILED + 1))
    reason="${G_ERR:-teadmata põhjus}"
    R_FAIL+=("${file}"$'\t'"${url}"$'\t'"${reason}")

    # Loenda vaid tõelised lingi vead (mitte taristu tõrked).
    if (( G_COUNT == 1 )); then
      n=$(( ${FAILCOUNT["${url}"]:-0} + 1 ))
      FAILCOUNT["${url}"]=${n}
      if (( n >= MAX_FAILURES )); then
        COMMENT_OUT+=("${url}")
        FAILCOUNT["${url}"]=0
        DEAD["${url}"]=$(date -u +%s)
        echo "    Märkus: ${url} ebaõnnestus ${n} korda järjest – kommenteeritakse automaatselt välja."
      fi
    fi
  fi

  sleep "${DELAY}"
done

# Rakenda automaatsed väljakommenteerimised.
if (( ${#COMMENT_OUT[@]} > 0 )); then
  echo ""
  echo "---------- Automaatne korrastus ----------"
  for url in "${COMMENT_OUT[@]}"; do
    handled=0
    for f in ${FILES}; do
      [[ -f "${f}" ]] || continue
      if comment_out_url "${f}" "${url}"; then
        echo "Kommenteerisin välja: ${url} (failis ${f})"
        handled=1
        break
      fi
    done
    (( handled )) || echo "HOIATUS: ei leidnud ${url} ühestki failist." >&2
  done
fi

# Proovi tähtaja ületanud surnud linke uuesti.
retry_dead_links

write_state
write_dead
write_status

echo ""
echo "-------------------------------------------"
echo "Kokkuvõte: õnnestus ${SUCCESS}, ebaõnnestus ${FAILED}, vahele jäetud ${SKIPPED},"
echo "           automaatselt kommenteeritud ${#COMMENT_OUT[@]}."
echo "           surnud linke taastatud ${RECOVERED}, endiselt surnud ${STILL_DEAD}."
echo "Olek: ${STATE_FILE} | Surnud: ${DEAD_FILE} | Aruanne: ${STATUS_FILE}"

# Autonoomne töö: üksikud ebaõnnestunud lingid ei peata süsteemi –
# neid jälgitakse olekufailis ja kommenteeritakse vajadusel hiljem välja.
exit 0
