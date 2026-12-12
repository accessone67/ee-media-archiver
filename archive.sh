#!/usr/bin/env bash
# =============================================================================
# Wayback Machine'i (Internet Archive) arhiveerimisskript – autonoomne versioon.
#
# 1. Loeb URL-id linkide failidest (vaikimisi master.txt ja community.txt).
# 2. Saadab iga URL-i Wayback Machine'i Save Page Now (SPN2) API-le.
# 3. Kontrollib status-API kaudu, et snapshot on PÄRISELT valmis.
# 4. Peab järge järjestikuste ebaõnnestumiste kohta (state/archive-state.tsv).
# 5. Kui link on ebaõnnestunud MAX_FAILURES korda järjest (vaikimisi 6 ≈ 6 päeva
#    24 h intervalliga), kommenteerib selle nimekirjas automaatselt välja.
# 6. Proovib välja kommenteeritud (surnud) linke DEAD_RETRY_AFTER möödudes
#    juhusliku tõenäosusega uuesti ning taastab need, kui need jälle töötavad.
# 7. Kirjutab iga jooksu järel kogukonna-/ajakirjandussõbraliku STATUS.md aruande
#    ning masinloetavad ekspordifailid exports/ alla (CSV, Atom/RSS, JSON).
# 8. Peab arvet viimase eduka snapshoti kohta (state/archive-last.tsv) ja töötleb
#    URL-e vanim-enne põhimõttel juhusliku nihkega (PRIORITY_LAST_CATEGORIES lõppu).
#    Ööpäevane tsükkel on ankurdatud UTC kalendripäevale: iga leht saab päevas
#    täpselt ühe koopia; jooks jätkab eelmise poolelijäänud tööst ja lõpetab,
#    kui kõik tehtud (kui nimekiri jookseb läbi kauem kui ööpäev, ei jää ükski
#    leht triivi tõttu vahele).
# 9. Peab sündmuste logi (state/archive-events.tsv) ja jooksu ajaloo ringpuhvreid
#    (state/archive-history.tsv, state/archive-monthly.tsv, state/archive-totals.json).
#
# Kataloogistruktuur:
#   repositooriumi juur – ainult inimloetavad põhifailid:
#       STATUS.md, README.md, master.txt, community.txt, archive.sh, dedupe.sh
#   state/  – masinloetavad olekufailid
#   exports/ – kogukonna/ajakirjanduse ekspordifailid (CSV, Atom, JSON)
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
#   - Kaitselüliti katkestab jooksu puhtalt, kui tekib liiga palju järjestikuseid
#     taristuvigu; pehme ajapiirang (MAX_RUNTIME) hoiab jooksu eelarves.
#
# Seadistamine keskkonnamuutujatega (kõik valikulised):
#   LINKS_FILES             – linkide failid tühikuga eraldatult
#                             (vaikimisi: master.txt community.txt)
#   LINKS_FILE              – üks linkide fail (legacy; LINKS_FILES on ülimuslik)
#   DELAY                   – paus sekundites edukate päringute vahel
#                             (vaikimisi: 5 autenditult, 30 anonüümselt)
#   MAX_RETRIES             – korduskatsete arv ühe lingi kohta (vaikimisi: 5)
#   PARALLEL                – samaaegsete SPN2 capture-tööde arv (vaikimisi: 10;
#                             1 = järjestikune käitumine)
#   PRIORITY_LAST_CATEGORIES– kategooriad tühikuga eraldatult, mida töödeldakse
#                             järjekorras viimastena (vaikimisi: Meedia)
#   BACKOFF_BASE            – korduskatse taganemise algus sekundites (vaikimisi: 30)
#   BACKOFF_MAX             – korduskatse viivituse ülempiir sekundites (vaikimisi: 300)
#   CURL_TIMEOUT            – ühe päringu ajalimiit sekundites (vaikimisi: 120)
#   CONNECT_TIMEOUT         – ühenduse loomise ajalimiit (vaikimisi: 30)
#   STATUS_POLL_INTERVAL    – status-kontrolli intervall sekundites (vaikimisi: 10)
#   STATUS_MAX_WAIT         – maks. ooteaeg, kuni snapshot on valmis (vaikimisi: 180)
#   MAX_FAILURES            – mitu kordset ebaõnnestumist enne väljakommenteerimist
#                             (vaikimisi: 6)
#   MAX_RUNTIME             – pehme ajapiirang sekundites (vaikimisi: 20000 ≈ 5 h 33 min)
#   SNAPSHOT_MIN_INTERVAL   – valikuline miinimumpaus sekundites sama lehe kahe
#                             snapshoti vahel (vaikimisi: 0 = väljas). Ööpäevane
#                             tsükkel on ankurdatud UTC kalendripäevale: leht on
#                             täna juba tehtud, kui tema viimane õnnestunud koopia
#                             jääb tänasesse UTC päeva. Nii saab iga leht päevas
#                             täpselt ühe koopia ja ükski leht ei jää vahele, isegi
#                             kui nimekiri jookseb läbi kauem kui ööpäev.
#   FRESH_WINDOW            – mitu sekundit loetakse viimast edukat koopiat
#                             "värskelt salvestatuks" (roheline) aruannetes ja
#                             GitHub Pagesi vaates (vaikimisi: 86400 = 24 h).
#                             Lubab kogu nimekirja päevase tsükli mitme jooksu
#                             peale jagada ilma, et esimese jooksu snapid
#                             muutuksid teise jooksu järel kohe kollaseks.
#   CIRCUIT_BREAKER_LIMIT   – mitu järjestikust taristuviga enne seiskamist (vaikimisi: 10)
#   MAX_DEAD_RETRIES_PER_RUN– mitu surnud linki tohib ühes jooksus proovida (vaikimisi: 15)
#   CAPTURE_ALL             – 1 = saada capture_all=1 (vaikimisi: 0)
#   IF_NOT_ARCHIVED_WITHIN  – valikuline SPN2 parameeter (saadetakse vaid kui täidetud)
#   DRY_RUN                 – 1 = ei tee curl päringuid ega muuda linkide faile
#   DRY_RUN_WRITE           – 1 = kirjuta oleku-/aruandefailid ka DRY_RUN korral
#   REPORT_ONLY             – 1 = taasesita ainult STATUS.md olemasolevatest
#                             andmetest (ilma arhiveerimiseta)
#   RUN_OK_SEED_FILE        – REPORT_ONLY korral seemnefail
#                             (URL<TAB>wayback_ts<TAB>final_url) „värskendatud"
#                             oleku taastamiseks
#   STATE_FILE              – olekufail (vaikimisi: state/archive-state.tsv)
#   DEAD_FILE               – välja kommenteeritud linkide olekufail
#                             (vaikimisi: state/archive-dead.tsv)
#   LAST_FILE               – viimase eduka snapshoti fail (vaikimisi: state/archive-last.tsv)
#   URL_STATS_FILE          – lehe kaupa õnnestumise arvestus (state/archive-url-stats.tsv)
#   HISTORY_FILE            – jooksu ajaloo ringpuhver (state/archive-history.tsv)
#   MONTHLY_FILE            – kuu statistika ringpuhver (state/archive-monthly.tsv)
#   EVENTS_FILE             – sündmuste logi (state/archive-events.tsv)
#   TOTALS_FILE             – eluea loendurid (state/archive-totals.json)
#   DEAD_RETRY_AFTER        – minimaalne vanus sekundites, enne kui surnud linki
#                             tohib uuesti proovida (vaikimisi: 604800 = 7 päeva)
#   DEAD_RETRY_PROB         – tõenäosus protsentides, et vanuse ületanud surnud
#                             linki antud jooksul proovitakse (vaikimisi: 25)
#   STATUS_FILE             – aruanne (vaikimisi: STATUS.md)
#   SCHEDULE_MINUTE_UTC     – ajakava minut (UTC, vaikimisi: 41)
#   SCHEDULE_HOURS_UTC      – ajakava tunnid (UTC, komaga, vaikimisi: 1)
#                             NB! Need kaks peavad kattuma cron-iga failis
#                             .github/workflows/archive-snapshot.yml – siin on
#                             ajakava ainus tõeallikas skripti jaoks
#                             (next_check_epoch, STATUS.md, exports/status.json).
# =============================================================================

set -uo pipefail   # teadlikult ILMA 'set -e'ta – vead käsitletakse allpool

# Assotsiatiivsete massiivide turvalisus: väldi Command Injection laiendamisel.
shopt -s assoc_expand_once 2>/dev/null || true

# -----------------------------------------------------------------------------
# Sõltuvuste kontroll
# -----------------------------------------------------------------------------
for dep in jq curl awk; do
  if ! command -v "${dep}" >/dev/null 2>&1; then
    echo "Viga: vajalik sõltuvus '${dep}' puudub PATH-is." >&2
    exit 1
  fi
done

# -----------------------------------------------------------------------------
# Seaded ja numbriliste keskkonnamuutujate valideerimine
# -----------------------------------------------------------------------------
validate_number() {
  local name="$1" val="$2"
  if [[ -n "${val}" && ! "${val}" =~ ^[0-9]+$ ]]; then
    echo "Viga: keskkonnamuutuja ${name} peab olema mittenegatiivne täisarv (saadi: '${val}')." >&2
    exit 1
  fi
}

# Autentimisrežiim. Kui IA võtmed on seatud, algab autenditult; HTTP 401 korral
# lülitub jooks automaatselt anonüümsele režiimile.
if [[ -n "${IA_ACCESS_KEY:-}" && -n "${IA_SECRET_KEY:-}" ]]; then
  AUTH=1
else
  AUTH=0
fi
AUTH_EXPIRED=0
AUTH_EXPIRED_LOGGED=0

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

# Adaptiivne DELAY: autenditud režiimis kiirem, anonüümses aeglasem.
if (( AUTH == 1 )); then
  DELAY="${DELAY:-5}"
else
  DELAY="${DELAY:-30}"
fi
MAX_RETRIES="${MAX_RETRIES:-5}"
# Samaaegsete capture-tööde arv (paralleelne arhiveerimine). SPN2 lubab
# autenditud kasutajal ~12 samaaegset aktiivset tööd (user-session-limit);
# jätame väikese varu. 1 = vana järjestikune käitumine.
PARALLEL="${PARALLEL:-10}"
BACKOFF_BASE="${BACKOFF_BASE:-30}"
BACKOFF_MAX="${BACKOFF_MAX:-300}"
CURL_TIMEOUT="${CURL_TIMEOUT:-120}"
CONNECT_TIMEOUT="${CONNECT_TIMEOUT:-30}"
STATUS_POLL_INTERVAL="${STATUS_POLL_INTERVAL:-10}"
STATUS_MAX_WAIT="${STATUS_MAX_WAIT:-180}"
MAX_FAILURES="${MAX_FAILURES:-6}"
MAX_RUNTIME="${MAX_RUNTIME:-20000}"
SNAPSHOT_MIN_INTERVAL="${SNAPSHOT_MIN_INTERVAL:-0}"
FRESH_WINDOW="${FRESH_WINDOW:-86400}"
CIRCUIT_BREAKER_LIMIT="${CIRCUIT_BREAKER_LIMIT:-10}"
# Sharding: jaga nimekiri SHARD_TOTAL osaks ja töötle ainult oma osa
# (SHARD_INDEX, 0-põhine). Vaikimisi 1/0 = kogu nimekiri ühes jooksus.
# Näide kahe jooksuga poolitamiseks: 1. jooks SHARD_INDEX=0 SHARD_TOTAL=2,
# 2. jooks SHARD_INDEX=1 SHARD_TOTAL=2. Jagamine on deterministlik (SHA-256
# mod SHARD_TOTAL), nii et sama URL langeb alati samasse shardi.
SHARD_TOTAL="${SHARD_TOTAL:-1}"
SHARD_INDEX="${SHARD_INDEX:-0}"
# Kategooriad, mis arhiveeritakse töötlusjärjekorras VIIMASTENA (tühikutega
# eraldatud pealkirjad; sobib põhikategooria või alarühma pealkirja alamstring).
# Meedia jäetakse tahtlikult lõppu, et avaliku sektori (juriidiliselt olulisemad)
# lehed saaksid esmajärjekorras arhiveeritud. Järjekord kategooria sees jääb
# endiselt vanim-enne + juhuslik nihe.
PRIORITY_LAST_CATEGORIES="${PRIORITY_LAST_CATEGORIES:-Meedia}"

# ---------------------------------------------------------------------------
# STATUS.md esitusjärjekord (riigivinklist lähtuv tähtsus).
# ---------------------------------------------------------------------------
# Põhikategooriad tähtsuse järjekorras. Nimekirjas mainimata kategooriad
# (nt "Kogukonna lisatud lehed") lisatakse automaatselt lõppu.
CATEGORY_ORDER="Eesti avalik veeb"

# Koondgrupid ja alakategooriate järjekord loetakse otse master.txt/community.txt
# pealkirjadest: '# === X ===' = koondgrupp, '# X' = alakategooria (koondgrupi
# sees). STATUS.md kasutab sama struktuuri – eraldi kaardistust ei vaja.

# PPA (Politsei- ja Piirivalveameti) sisestruktuur on nüüd iseseisev kategooria
# master.txt-s (prefektuurid + keskasutus + allüksused ühes puus), seega ei pea
# allüksusi enam teise kategooria alla pesastama.
PPA_PARENT_GROUP=""

MAX_DEAD_RETRIES_PER_RUN="${MAX_DEAD_RETRIES_PER_RUN:-15}"
CAPTURE_ALL="${CAPTURE_ALL:-0}"
IF_NOT_ARCHIVED_WITHIN="${IF_NOT_ARCHIVED_WITHIN:-}"
DRY_RUN="${DRY_RUN:-0}"
DRY_RUN_WRITE="${DRY_RUN_WRITE:-0}"
# Aruanderežiim: taasesitab ainult STATUS.md olemasolevast olekust, ilma
# arhiveerimiseta ega olekufailide muutmiseta. RUN_OK_SEED_FILE külvab
# "värskendatud" oleku (URL<TAB>wayback_ts<TAB>final_url), et aruande
# 🟢/🟡 ikoonid ja "värskendatud / kokku" loendurid kajastaksid viimast
# tegelikku jooksu.
REPORT_ONLY="${REPORT_ONLY:-0}"
RUN_OK_SEED_FILE="${RUN_OK_SEED_FILE:-}"
STATE_FILE="${STATE_FILE:-state/archive-state.tsv}"
DEAD_FILE="${DEAD_FILE:-state/archive-dead.tsv}"
LAST_FILE="${LAST_FILE:-state/archive-last.tsv}"
URL_STATS_FILE="${URL_STATS_FILE:-state/archive-url-stats.tsv}"
HISTORY_FILE="${HISTORY_FILE:-state/archive-history.tsv}"
MONTHLY_FILE="${MONTHLY_FILE:-state/archive-monthly.tsv}"
EVENTS_FILE="${EVENTS_FILE:-state/archive-events.tsv}"
TOTALS_FILE="${TOTALS_FILE:-state/archive-totals.json}"
EXPORT_DIR="${EXPORT_DIR:-exports}"
CSV_FILE="${CSV_FILE:-exports/snapshots.csv}"
XML_FILE="${XML_FILE:-exports/events.xml}"
JSON_FILE="${JSON_FILE:-exports/status.json}"
DEAD_RETRY_AFTER="${DEAD_RETRY_AFTER:-604800}"
DEAD_RETRY_PROB="${DEAD_RETRY_PROB:-25}"
STATUS_FILE="${STATUS_FILE:-STATUS.md}"
# Ajakava tõeallikas. Cron .github/workflows/archive-snapshot.yml PEAB kattuma:
#   minute = SCHEDULE_MINUTE_UTC, hour = SCHEDULE_HOURS_UTC
# Minut EI ole teadlikult 0: GitHub dokumenteerib täistunni alguse GitHub Actionsi
# kõrge koormuse ajana, mil ajastatud jooksud hilinevad või jäävad sootuks
# vahele. Vahelejäänud jooksud taastab .github/workflows/schedule-watchdog.yml.
SCHEDULE_MINUTE_UTC="${SCHEDULE_MINUTE_UTC:-41}"
SCHEDULE_HOURS_UTC="${SCHEDULE_HOURS_UTC:-1,9,17}"
# STATUS.md hoiatusriba märgised – nende vahele kirjutab schedule-watchdog
# töövoog hoiatuse, kui ajastatud jooks jäi vahele. Iga uus jooks kirjutab
# ploki tühjaks (andmed on värsked). Märgised peavad olema identsed failis
# .github/workflows/schedule-watchdog.yml.
STALE_BANNER_START="<!-- ALGUS: ajakava hoiatus (haldab schedule-watchdog) -->"
STALE_BANNER_END="<!-- LÕPP: ajakava hoiatus -->"
USER_AGENT="${USER_AGENT:-eesti-veebiarhiveerija/1.0 (+https://github.com/accessone67/eesti-veebiarhiveerija)}"

for pair in \
  "DELAY:${DELAY}" \
  "MAX_RETRIES:${MAX_RETRIES}" \
  "BACKOFF_BASE:${BACKOFF_BASE}" \
  "BACKOFF_MAX:${BACKOFF_MAX}" \
  "CURL_TIMEOUT:${CURL_TIMEOUT}" \
  "CONNECT_TIMEOUT:${CONNECT_TIMEOUT}" \
  "STATUS_POLL_INTERVAL:${STATUS_POLL_INTERVAL}" \
  "STATUS_MAX_WAIT:${STATUS_MAX_WAIT}" \
  "MAX_FAILURES:${MAX_FAILURES}" \
  "MAX_RUNTIME:${MAX_RUNTIME}" \
  "SNAPSHOT_MIN_INTERVAL:${SNAPSHOT_MIN_INTERVAL}" \
  "FRESH_WINDOW:${FRESH_WINDOW}" \
  "CIRCUIT_BREAKER_LIMIT:${CIRCUIT_BREAKER_LIMIT}" \
  "MAX_DEAD_RETRIES_PER_RUN:${MAX_DEAD_RETRIES_PER_RUN}" \
  "CAPTURE_ALL:${CAPTURE_ALL}" \
  "DRY_RUN:${DRY_RUN}" \
  "DRY_RUN_WRITE:${DRY_RUN_WRITE}" \
  "DEAD_RETRY_AFTER:${DEAD_RETRY_AFTER}" \
  "DEAD_RETRY_PROB:${DEAD_RETRY_PROB}"; do
  name="${pair%%:*}"
  val="${pair#*:}"
  validate_number "${name}" "${val}"
done

START_TS=$(date -u +%s)

# -----------------------------------------------------------------------------
# Kataloogid ja vanade failide ränne state/ alla
# -----------------------------------------------------------------------------
mkdir -p state exports

migrate_state() {
  local old new
  old="archive-state.tsv"; new="state/archive-state.tsv"
  if [[ -f "${old}" && ! -f "${new}" ]]; then mv -f "${old}" "${new}"; fi
  old="archive-dead.tsv"; new="state/archive-dead.tsv"
  if [[ -f "${old}" && ! -f "${new}" ]]; then mv -f "${old}" "${new}"; fi
  old="archive-last.tsv"; new="state/archive-last.tsv"
  if [[ -f "${old}" && ! -f "${new}" ]]; then mv -f "${old}" "${new}"; fi
}
migrate_state

# -----------------------------------------------------------------------------
# Avaliku esitluse URL-id (GitHub / raw / issue vorm)
# -----------------------------------------------------------------------------
REPO="${GITHUB_REPOSITORY:-accessone67/eesti-veebiarhiveerija}"
REF="${GITHUB_REF_NAME:-main}"
if [[ -n "${GITHUB_REPOSITORY:-}" ]]; then
  RAW_EXPORTS="https://raw.githubusercontent.com/${GITHUB_REPOSITORY}/${REF}/exports"
else
  RAW_EXPORTS="./exports"
fi
ISSUE_URL="https://github.com/${REPO}/issues/new?template=lisa-url.yml"

# -----------------------------------------------------------------------------
# Loendurid ja olek
# -----------------------------------------------------------------------------
SUCCESS=0
FAILED=0
SKIPPED=0
RECOVERED=0
STILL_DEAD=0
QUEUED=0
UNPROCESSED=0
NOT_DUE=0
RUN_STATUS="Täielik"
STOP_REQUESTED=0
CIRCUIT_FAILURES=0
SLEEP_PID=""

# G_* – globaalid, mille täidab archive_url / submit_capture / wait_for_status.
G_TS=""
G_FINAL=""
G_ERR=""
G_COUNT=0   # 0 = taristu viga (ära loe), 1 = tõeline lingi viga (loe)
G_JOB_ID="" # SPN2 job_id (submit_capture täidab; tühi = anonüümne otsetulemus)

declare -a RETRY_ONCE=()    # URL-id, mida jooksu lõpus üks kord uuesti proovida
                            # (ajutised tõrked, mis ei ole püsivad ega blokeeringud)

declare -A FAILCOUNT=()     # url -> järjestikuste ebaõnnestumiste arv
declare -A DEAD=()          # url -> unix-aeg, millal link kommenteeriti välja
declare -A LAST_OK=()       # url -> "last_unix_ts<TAB>wayback_ts<TAB>final_url"
declare -A ACTIVE_URLS=()   # url -> fail (aktiivsete linkide mälus-dedup)
declare -A RUN_OK=()        # url -> "wayback_ts<TAB>final_url" (selle jooksu edu)
declare -A URL_CATEGORY=()  # url -> sektsiooni pealkiri (inimloetav kategooria)
declare -A URL_GROUP=()     # url -> alarühma pealkiri (sektsiooni sees)
declare -A URL_COHORT=()    # url -> koondgrupi pealkiri ('# === X ===' sees)
declare -A GROUP_PARENT=()  # alarühm -> ülemarühm (nt PPA allüksus -> "Ametid, ...")
declare -A URL_LABEL=()     # url -> inimloetav nimetus (failis valikuline)
declare -a ORDERED_URLS=()  # URL-id faili ilmumise järjekorras (deterministlik esitus)
declare -A FAIL_SET=()      # url -> inimloetav põhjus (selle jooksu tõrked)
declare -A QUEUE_SET=()     # url -> 1 (järjekorda jäänud)
declare -a R_FAIL=()        # "file<TAB>url<TAB>põhjus"
declare -a R_QUEUED=()      # "file<TAB>url"
declare -a R_RETRIES=()     # "url<TAB>tulemus"
declare -a COMMENT_OUT=()
declare -a EVENTS=()        # "iso_utc<TAB>event<TAB>file<TAB>url<TAB>detail" (uusimad ees)
declare -a HISTORY_ROWS=()  # jooksu ajalugu kronoloogilises järjekorras
declare -A URL_STATS=()     # url -> "attempts<TAB>successes" (eluea õnnestumise arvestus lehe kaupa)
declare -A MONTHLY=()       # YYYY-MM -> "runs<TAB>snapshots<TAB>sum_pct<TAB>sum_dur_sec"

TOTALS_FIRST=""
TOTALS_RUNS=0
TOTALS_SNAPS=0
TOTALS_STREAK=0

# -----------------------------------------------------------------------------
# Ajutised failid (puhastatakse EXIT-l)
# -----------------------------------------------------------------------------
BODY_FILE="$(mktemp)"
HDR_FILE="$(mktemp)"
CURL_AUTH_CFG=""
QUEUE_FILE=""

# Autentimispäise edastamine ühekordselt loodud, 0600-õigustega konfiguratsiooni
# kaudu. Võtmetest eemaldatakse \r\n ning varjestatakse \ ja ".
if (( AUTH == 1 )); then
  CURL_AUTH_CFG="$(mktemp)"
  chmod 600 "${CURL_AUTH_CFG}"
  acc=$(printf '%s' "${IA_ACCESS_KEY}" | tr -d '\r\n')
  sec=$(printf '%s' "${IA_SECRET_KEY}" | tr -d '\r\n')
  acc="${acc//\\/\\\\}"
  acc="${acc//\"/\\\"}"
  sec="${sec//\\/\\\\}"
  sec="${sec//\"/\\\"}"
  printf 'header = "Authorization: LOW %s:%s"\n' "${acc}" "${sec}" > "${CURL_AUTH_CFG}"
fi

cleanup() {
  if [[ -n "${SLEEP_PID:-}" ]]; then
    kill "${SLEEP_PID}" 2>/dev/null || true
  fi
  rm -f "${BODY_FILE:-}" "${HDR_FILE:-}" "${CURL_AUTH_CFG:-}" "${QUEUE_FILE:-}"
}
trap cleanup EXIT

# -----------------------------------------------------------------------------
# Katkestatav uni ja signaali käsitlemine
# -----------------------------------------------------------------------------
smart_sleep() {
  local secs="$1"
  (( secs > 0 )) || return 0
  sleep "${secs}" &
  SLEEP_PID=$!
  wait "${SLEEP_PID}" 2>/dev/null || true
  SLEEP_PID=""
}

on_signal() {
  STOP_REQUESTED=1
  if [[ -n "${SLEEP_PID:-}" ]]; then
    kill "${SLEEP_PID}" 2>/dev/null || true
  fi
}
trap on_signal TERM INT

# -----------------------------------------------------------------------------
# Väikesed abifunktsioonid
# -----------------------------------------------------------------------------
http_code_from_hdr() {
  local c=""
  c=$(awk 'NR==1{print $2}' "${HDR_FILE}" 2>/dev/null)
  [[ "${c}" =~ ^[0-9]+$ ]] || c="000"
  printf '%s' "${c}"
}

clean_err() {
  local s="$1"
  s="${s//$'\r'/ }"
  s="${s//$'\n'/ }"
  s="${s//$'\t'/ }"
  s="${s//|/ }"
  printf '%s' "${s}"
}

clean_label() {
  local s="$1"
  s="${s//$'\r'/ }"
  s="${s//$'\n'/ }"
  s="${s//$'\t'/ }"
  s="${s//|/ }"
  s="${s//  / }"
  printf '%s' "${s}"
}

default_label() {
  local u="$1"
  u="${u#https://}"
  u="${u#http://}"
  u="${u#www.}"
  printf '%s' "${u}"
}

md_url() {
  local s="$1"
  s="${s//(/%28}"
  s="${s//)/%29}"
  printf '%s' "${s}"
}

md_text() {
  local s="$1"
  s="${s//|/\\|}"
  s="${s//$'\t'/ }"
  s="${s//$'\r'/ }"
  s="${s//$'\n'/ }"
  printf '%s' "${s}"
}

html_escape() {
  local s="$1"
  s="${s//&/\&amp;}"
  s="${s//</\&lt;}"
  s="${s//>/\&gt;}"
  s="${s//\"/\&quot;}"
  printf '%s' "${s}"
}

# Klikitav link sulgudes olevale domeenile/teele – avaneb uues aknas.
# Sisend on ilma skeemita domeen/tee (nt "harku.ee/kontaktid"), nagu
# default_label seda annab.
ext_link() {
  local s="$1"
  s="$(html_escape "${s}")"
  printf '<a href="https://%s" target="_blank" rel="noopener noreferrer">%s</a>' "${s}" "${s}"
}

url_encode() {
  jq -rn --arg s "$1" '$s | @uri' 2>/dev/null || printf '%s' "$1"
}

valid_url() {
  local url="$1"
  [[ "${url}" =~ ^https?:// ]] || return 1
  case "${url}" in
    *[[:space:]]*) return 1 ;;
  esac
  case "${url}" in
    *'$'*|*'`'*|*';'*|*'|'*|*'&'*|*'<'*|*'>'*|*'\'*|*'"'*|*"'"*|*'['*|*']'*) return 1 ;;
  esac
  return 0
}

# Veaklassifikatsioon SPN2 .status_ext väärtuste järgi.
# Tagastab: 2 = püsiv lingiviga, 4 = poliitikapiirang (lõpeta kohe), 1 = ajutine.
classify_error() {
  local ext="$1"
  case "${ext}" in
    error:not-found|error:gone|error:invalid-host-resolution|error:invalid-url-syntax|error:bad-request|error:unavailable-for-legal-reasons)
      return 2 ;;
    error:robots-txt|error:blocked-url|error:blocked|error:blocked-client-ip|error:forbidden|error:too-many-daily-captures|error:daily-captures-limit)
      return 4 ;;
    *)
      return 1 ;;
  esac
}

# Inimloetav eestikeelne veakirjeldus SPN2/HTTP veakoodidele.
human_error() {
  local s="$1"
  case "${s}" in
    *error:not-found*|*error:gone*|*error:invalid-url-syntax*|*error:bad-request*)
      echo "Lehte ei eksisteeri enam (404/410)" ;;
    *error:invalid-host-resolution*)
      echo "Domeen ei lahene (DNS)" ;;
    *error:unavailable-for-legal-reasons*|*"Snapshoti HTTP staatus 451"*|*"HTTP 451"*)
      echo "Õiguslik piirang (451)" ;;
    *error:robots-txt*)
      echo "Arhiveerimine piiratud robots.txt reegliga" ;;
    *error:blocked*|*error:forbidden*|*"HTTP 403"*)
      echo "Sihtlehe tulemüür keelab arhiveerija ligipääsu (403)" ;;
    *error:too-many-daily-captures*|*error:daily-captures-limit*|*"HTTP 429"*)
      echo "Wayback Machine'i päringulimiit (429)" ;;
    *)
      echo "Veebiserver ei vastanud õigeaegselt (ajutine tõrge)" ;;
  esac
}

# Inimloetav põhjus jooksva G_ERR põhjal (kasutatakse aruannetes).
human_reason() {
  human_error "${G_ERR:-}"
}

# Uuenda lehe kaupa õnnestumise arvestust (URL_STATS).
#   url_stats_add <url> <successes_juurde>
# success=1 tähendab õnnestunud katset, success=0 ebaõnnestunud katset
# (attempts suureneb mõlemal juhul; järjekorda jäänuid ei loeta katseks).
url_stats_add() {
  local url="$1" ok="$2" attempts successes rec
  rec="${URL_STATS[$url]:-}"
  attempts="${rec%%$'\t'*}"
  successes="${rec#*$'\t'}"
  [[ "${attempts}" =~ ^[0-9]+$ ]] || attempts=0
  [[ "${successes}" =~ ^[0-9]+$ ]] || successes=0
  attempts=$((10#$attempts + 1))
  if (( ok == 1 )); then
    successes=$((10#$successes + 1))
  fi
  URL_STATS["${url}"]="${attempts}"$'\t'"${successes}"
}

# Kas lehe viimane edukas koopia on "värske" (roheline) – st tehtud viimase
# FRESH_WINDOW sekundi jooksul (vaikimisi 86400 = 24 h). Kasutab LAST_OK
# ajatemplit, MITTE ainult käesoleva jooksu RUN_OK-t: nii jäävad kõik päeva
# jooksul tehtud hetktõmmised roheliseks ka siis, kui nimekiri jaguneb mitme
# jooksu vahel, ning iga koopia püsib roheline 24 h.
is_fresh() {
  local u="$1" rec last_unix
  rec="${LAST_OK[$u]:-}"
  [[ -n "${rec}" ]] || return 1
  last_unix="${rec%%$'\t'*}"
  [[ "${last_unix}" =~ ^[0-9]+$ ]] || return 1
  (( $(date -u +%s) - last_unix < FRESH_WINDOW ))
}

# Sündmuse tüübi inimloetav nimetus.
event_human() {
  case "$1" in
    REDIRECT_CHANGED) echo "Ümbersuunamine muutus" ;;
    COMMENTED_OUT) echo "Link peatati (korduvad tõrked)" ;;
    RECOVERED) echo "Link taastus" ;;
    AUTH_EXPIRED) echo "Autentimine aegus (HTTP 401)" ;;
    AUTH_RECOVERED) echo "Autentimine taastus" ;;
    CIRCUIT_BREAKER) echo "Kaitselüliti seiskas jooksu" ;;
    *) echo "$1" ;;
  esac
}

# HTTP 429 käsitlemine: suurenda DELAY-d (+10s, lagi 60s), austa Retry-After
# päist (numbriline väärtus, lagi 300s).
handle_rate_limit() {
  local ra extra=0
  ra=$(awk '/^[Rr]etry-[Aa]fter:/ { line=$0; sub(/^[^:]*:[ \t]*/,"",line); gsub(/[ \t\r]+$/,"",line); if (line ~ /^[0-9]+$/) { print line; exit } }' "${HDR_FILE}")
  if [[ "${ra}" =~ ^[0-9]+$ ]]; then
    extra=$((10#$ra))
    (( extra > 300 )) && extra=300
  fi
  DELAY=$(( DELAY + 10 ))
  (( DELAY > 60 )) && DELAY=60
  RATE_WAIT="${extra}"
  echo "    HTTP 429: DELAY suurendatud -> ${DELAY}s${extra:+ (Retry-After ${extra}s)}"
}

# Korduskatse viivitus koos taganemise ja jitteriga; ülempiir BACKOFF_MAX.
retry_sleep() {
  local attempt="$1" retry_delay jitter wait_seconds
  (( attempt >= MAX_RETRIES )) && return 0
  retry_delay=$(( BACKOFF_BASE * 2 ** (attempt - 1) ))
  (( retry_delay > BACKOFF_MAX )) && retry_delay=BACKOFF_MAX
  jitter=$(( RANDOM % (retry_delay / 5 + 1) - retry_delay / 10 ))
  wait_seconds=$(( retry_delay + jitter ))
  (( wait_seconds < 1 )) && wait_seconds=1
  if (( ${RATE_WAIT:-0} > wait_seconds )); then
    wait_seconds=${RATE_WAIT:-0}
  fi
  RATE_WAIT=0
  echo "    Uus katse ${wait_seconds}s pärast..."
  smart_sleep "${wait_seconds}"
}

# Anonüümse GET vastusest /web/<ts>/<url> välja lugemine (päised enne keha).
find_snapshot_path() {
  local p=""
  p=$(awk '
    /^[Ll]ocation:/ || /^[Cc]ontent-[Ll]ocation:/ {
      line=$0; sub(/^[^:]*:[ \t]*/,"",line); gsub(/[ \t\r]+$/,"",line)
      if (line ~ /\/web\/[0-9]+\/https?:\/\//) { print line; exit }
    }' "${HDR_FILE}")
  if [[ -z "${p}" ]]; then
    p=$(awk '{ if (match($0, /\/web\/[0-9]+\/https?:\/\/[^"<>[:space:]]*/)) { print substr($0, RSTART, RLENGTH); exit } }' "${BODY_FILE}")
  fi
  if [[ -n "${p}" ]]; then
    G_TS=$(printf '%s' "${p}" | sed -E 's#^.*/web/([0-9]+)/.*$#\1#')
    G_FINAL=$(printf '%s' "${p}" | sed -E 's#^.*/web/[0-9]+/(https?://.*)$#\1#')
    return 0
  fi
  G_TS=""
  return 1
}

# -----------------------------------------------------------------------------
# Capture-tööde funktsioonid (paralleelse arhiveerimise jaoks):
#   submit_capture()    – POST /save, tagastab job_id (0) või veakoodi.
#   poll_capture_once() – üks mittelblokeeriv olekukontroll.
#   wait_for_status()   – blokeeriv ootamine ühe job valmimiseni.
#   archive_url()       – sünkroonne submit+wait (taastamiskatseks).
# Tagastuskoodid: 0 = edu, 1 = ajutine taristuviga, 2 = püsiv lingiviga,
#                 3 = endiselt pending, 4 = poliitikapiirang (blokeering).
# -----------------------------------------------------------------------------
submit_capture() {
  local url="$1"
  local attempt curl_rc http_code job_id status status_ext message rc clean_url
  local curl_args

  G_JOB_ID=""
  G_TS=""; G_FINAL="${url}"; G_ERR=""; G_COUNT=0

  if (( DRY_RUN == 1 )); then
    echo "==> DRY_RUN: ${url} (päring vahele jäetud)"
    return 0
  fi

  echo "==> Arhiveerin: ${url}"

  for ((attempt=1; attempt<=MAX_RETRIES; attempt++)); do
    if (( STOP_REQUESTED == 1 )); then
      G_COUNT=0
      G_ERR="Katkestatud signaaliga"
      return 1
    fi
    G_COUNT=0
    curl_rc=0
    http_code=""

    if (( AUTH == 1 )); then
      curl_args=( -sS --connect-timeout "${CONNECT_TIMEOUT}" --max-time "${CURL_TIMEOUT}" \
        -o "${BODY_FILE}" -D "${HDR_FILE}" \
        -H "Accept: application/json" -H "User-Agent: ${USER_AGENT}" \
        -K "${CURL_AUTH_CFG}" \
        -X POST "https://web.archive.org/save" \
        --data-urlencode "url=${url}" \
        -d "skip_first_archive=1" )
      (( CAPTURE_ALL == 1 )) && curl_args+=( -d "capture_all=1" )
      [[ -n "${IF_NOT_ARCHIVED_WITHIN:-}" ]] && curl_args+=( --data-urlencode "if_not_archived_within=${IF_NOT_ARCHIVED_WITHIN}" )
    else
      clean_url="${url%%#*}"
      curl_args=( -sS --connect-timeout "${CONNECT_TIMEOUT}" --max-time "${CURL_TIMEOUT}" \
        -o "${BODY_FILE}" -D "${HDR_FILE}" \
        -H "Accept: text/html,application/xhtml+xml" -H "User-Agent: ${USER_AGENT}" \
        "https://web.archive.org/save/${clean_url}" )
    fi

    curl "${curl_args[@]}"
    curl_rc=$?

    http_code=$(http_code_from_hdr)

    if (( curl_rc != 0 )); then
      G_ERR="curl viga (kood ${curl_rc})"
      G_COUNT=0
      echo "    katse ${attempt}/${MAX_RETRIES} – curl viga ${curl_rc} (taristu)"
      retry_sleep "${attempt}"
      continue
    fi

    echo "    katse ${attempt}/${MAX_RETRIES} – HTTP ${http_code}"

    if (( AUTH == 1 )); then
      case "${http_code}" in
        200)
          if jq empty "${BODY_FILE}" >/dev/null 2>&1; then
            status=$(jq -r '.status // empty' "${BODY_FILE}")
            job_id=$(jq -r '.job_id // empty' "${BODY_FILE}")
            if [[ "${status}" != "error" && -n "${job_id}" ]]; then
              G_JOB_ID="${job_id}"
              echo "    Job esitatud: ${job_id}"
              return 0
            else
              status_ext=$(jq -r '.status_ext // empty' "${BODY_FILE}")
              message=$(jq -r '.message // empty' "${BODY_FILE}")
              G_ERR="SPN2 viga: ${status_ext:-${message:-teadmata}}"
              classify_error "${status_ext}"
              rc=$?
              G_COUNT=0
              if (( rc == 2 )); then
                G_COUNT=1
                return 2
              fi
              if (( rc == 4 )); then
                return 4
              fi
              retry_sleep "${attempt}"
              continue
            fi
          else
            G_ERR="POST /save – vigane JSON vastus"
            G_COUNT=0
          fi
          ;;
        401)
          AUTH=0
          AUTH_EXPIRED=1
          (( DELAY < 30 )) && DELAY=30
          echo "::warning::Internet Archive API võtmed ei tööta (HTTP 401) – jätkan anonüümselt."
          G_ERR="Autentimine ebaõnnestus (HTTP 401)"
          G_COUNT=0
          if (( AUTH_EXPIRED_LOGGED == 0 )); then
            AUTH_EXPIRED_LOGGED=1
            add_event "AUTH_EXPIRED" "-" "-" "Internet Archive API võtmed aegunud (HTTP 401)"
          fi
          retry_sleep "${attempt}"
          continue
          ;;
        3*)
          G_ERR="POST /save – ootamatu ümbersuunamine (HTTP ${http_code})"
          G_COUNT=0
          ;;
        429|5*)
          G_ERR="HTTP ${http_code} (rate-limit/server)"
          G_COUNT=0
          handle_rate_limit
          ;;
        400|404|410|451)
          G_ERR="HTTP ${http_code} (link tõenäoliselt katki)"
          G_COUNT=1
          echo "    Püsiv viga (HTTP ${http_code}) – link loetakse katkiseks."
          return 2
          ;;
        *)
          G_ERR="HTTP ${http_code}"
          G_COUNT=0
          ;;
      esac
      retry_sleep "${attempt}"
      continue
    else
      case "${http_code}" in
        200|201|202|3*)
          if find_snapshot_path; then
            echo "    OK (HTTP ${http_code} – snapshot loodud)."
            return 0
          fi
          G_ERR="Anonüümne GET: snapshoti rada ei leitud (HTTP ${http_code})"
          G_COUNT=0
          ;;
        429|5*)
          G_ERR="HTTP ${http_code} (rate-limit/server)"
          G_COUNT=0
          handle_rate_limit
          ;;
        400|404|410|451)
          G_ERR="HTTP ${http_code} (link tõenäoliselt katki)"
          G_COUNT=1
          echo "    Püsiv viga (HTTP ${http_code}) – link loetakse katkiseks."
          return 2
          ;;
        401|403)
          G_ERR="HTTP ${http_code} (rate-limit või ligipääsukeeld)"
          G_COUNT=0
          ;;
        *)
          G_ERR="HTTP ${http_code}"
          G_COUNT=0
          ;;
      esac
      retry_sleep "${attempt}"
      continue
    fi
  done

  [[ -z "${G_ERR}" ]] && G_ERR="Ei õnnestunud pärast ${MAX_RETRIES} katset"
  echo "    Ebaõnnestus pärast ${MAX_RETRIES} katset."
  return 1
}

# -----------------------------------------------------------------------------
# Üks mittelblokeeriv olekukontroll. Tagastab: 0 = edu, 1 = ajutine viga,
# 2 = püsiv lingiviga, 3 = veel ootel (või taristuviga – jätka ootamist),
# 4 = poliitikapiirang.
# -----------------------------------------------------------------------------
poll_capture_once() {
  local job_id="$1" url="$2"
  local status ts orig status_ext message http_status curl_rc http_code rc
  local curl_args

  curl_args=( -sS --connect-timeout "${CONNECT_TIMEOUT}" --max-time "${CURL_TIMEOUT}" \
    -o "${BODY_FILE}" -D "${HDR_FILE}" \
    -H "Accept: application/json" -H "User-Agent: ${USER_AGENT}" \
    "https://web.archive.org/save/status/${job_id}" )
  if (( AUTH == 1 )); then
    curl_args+=( -K "${CURL_AUTH_CFG}" )
  fi
  curl "${curl_args[@]}"
  curl_rc=$?
  http_code=$(http_code_from_hdr)

  # Taristuvead pollimisel – loe "veel ootel", mitte lõppolek.
  if (( curl_rc != 0 )); then
    return 3
  fi
  if [[ "${http_code}" == "429" || "${http_code}" =~ ^5[0-9][0-9]$ ]]; then
    handle_rate_limit
    return 3
  fi
  if ! jq empty "${BODY_FILE}" >/dev/null 2>&1; then
    return 3
  fi

  status=$(jq -r '.status // empty' "${BODY_FILE}")

  if [[ "${status}" == "success" ]]; then
    http_status=$(jq -r '.http_status // empty' "${BODY_FILE}")
    case "${http_status}" in
      400|404|410|451)
        G_ERR="Snapshoti HTTP staatus ${http_status} (link katki)"
        G_COUNT=1
        return 2 ;;
    esac
    ts=$(jq -r '.timestamp // empty' "${BODY_FILE}")
    orig=$(jq -r '.original_url // empty' "${BODY_FILE}")
    G_TS="${ts:-}"
    G_FINAL="${orig:-${url}}"
    echo "    OK. Snapshot valmis: ${G_TS:-?} (lõplik URL: ${G_FINAL})"
    return 0
  fi

  if [[ "${status}" == "error" ]]; then
    status_ext=$(jq -r '.status_ext // empty' "${BODY_FILE}")
    message=$(jq -r '.message // empty' "${BODY_FILE}")
    G_ERR="Snapshoti viga: ${status_ext:-${message:-teadmata}}"
    echo "    Snapshoti viga: ${status_ext:-${message:-teadmata}}"
    classify_error "${status_ext}"
    rc=$?
    G_COUNT=0
    if (( rc == 2 )); then
      G_COUNT=1
      return 2
    fi
    if (( rc == 4 )); then
      return 4
    fi
    return 1
  fi

  # status == "pending" -> veel ootel
  return 3
}

# -----------------------------------------------------------------------------
# Blokeeriv ootamine ühe job valmimiseni (kasutatakse taastamiskatses).
# -----------------------------------------------------------------------------
wait_for_status() {
  local job_id="$1" url="$2"
  local poll_start rc

  poll_start=$SECONDS
  while true; do
    if (( STOP_REQUESTED == 1 )); then
      G_ERR="Katkestatud signaaliga"
      G_COUNT=0
      return 1
    fi
    if (( SECONDS >= MAX_RUNTIME )); then
      G_ERR="Ajapiirang (${MAX_RUNTIME}s) saavutatud"
      G_COUNT=0
      return 3
    fi
    if (( SECONDS - poll_start >= STATUS_MAX_WAIT )); then
      G_ERR="Olek endiselt 'pending' (${STATUS_MAX_WAIT}s)"
      G_COUNT=0
      return 3
    fi

    poll_capture_once "${job_id}" "${url}"
    rc=$?
    case "${rc}" in
      0|1|2|4) return "${rc}" ;;
      3) smart_sleep "${STATUS_POLL_INTERVAL}" ;;
    esac
  done
}

# -----------------------------------------------------------------------------
# Sünkroonne submit+wait ühe URL-i kohta (taastamiskatseks).
# -----------------------------------------------------------------------------
archive_url() {
  local url="$1" rc

  submit_capture "${url}"
  rc=$?
  if (( rc != 0 )); then
    return "${rc}"
  fi
  if [[ -z "${G_JOB_ID}" ]]; then
    # Anonüümne otsetulemus (või DRY_RUN) – edu juba käes.
    return 0
  fi
  wait_for_status "${G_JOB_ID}" "${url}"
}

# -----------------------------------------------------------------------------
# Kirjutab ühe URL-i arhiveerimistulemuse jooksu olekusse.
# Tagastuskoodid: 0 = edu, 1 = ajutine taristuviga, 2 = püsiv lingiviga,
#                 3 = endiselt pending (järjekorda), 4 = poliitikapiirang.
# Ajutised tõrked (1) ja järjekorda jäänud (3) kogutakse RETRY_ONCE hulka –
# neid proovitakse jooksu lõpus üks kord uuesti. Püsivaid linkivigu (2) ega
# blokeeringuid (4) EI proovita uuesti.
# -----------------------------------------------------------------------------
record_result() {
  local url="$1" file="$2" rc="$3"
  local prev_final new_final reason n

  case "${rc}" in
    0)
      SUCCESS=$((SUCCESS + 1))
      CIRCUIT_FAILURES=0
      # Tuvasta ümbersuunamise muutus võrreldes eelmise jooksuga.
      prev_final=""
      if [[ -n "${LAST_OK[$url]:-}" ]]; then
        prev_final=$(printf '%s' "${LAST_OK[$url]}" | awk -F$'\t' '{print $3}')
      fi
      new_final="${G_FINAL:-${url}}"
      if [[ -n "${prev_final}" && "${prev_final}" != "${new_final}" ]]; then
        add_event "REDIRECT_CHANGED" "${file}" "${url}" "${prev_final} -> ${new_final}"
      fi
      unset "FAILCOUNT[$url]"
      RUN_OK["${url}"]="${G_TS:-}"$'\t'"${G_FINAL:-${url}}"
      LAST_OK["${url}"]="$(date -u +%s)"$'\t'"${G_TS:-}"$'\t'"${G_FINAL:-${url}}"
      url_stats_add "${url}" 1
      unset "FAIL_SET[$url]" "QUEUE_SET[$url]"
      ;;
    3)
      QUEUED=$((QUEUED + 1))
      CIRCUIT_FAILURES=0
      QUEUE_SET["${url}"]=1
      R_QUEUED+=("${file}"$'\t'"${url}")
      RETRY_ONCE+=("${url}")
      ;;
    4)
      # Poliitikapiirang (robots.txt / blocked-url) – EI loeta katkiseks lingiks
      # ega proovita uuesti, aga loetakse ebaõnnestumiseks.
      FAILED=$((FAILED + 1))
      CIRCUIT_FAILURES=0
      reason=$(human_reason)
      FAIL_SET["${url}"]="${reason}"
      url_stats_add "${url}" 0
      R_FAIL+=("${file}"$'\t'"${url}"$'\t'"${reason}")
      ;;
    2)
      FAILED=$((FAILED + 1))
      CIRCUIT_FAILURES=0
      reason=$(human_reason)
      FAIL_SET["${url}"]="${reason}"
      url_stats_add "${url}" 0
      R_FAIL+=("${file}"$'\t'"${url}"$'\t'"${reason}")
      n="${FAILCOUNT[$url]:-0}"
      n=$((10#$n + 1))
      FAILCOUNT["${url}"]=$n
      if (( n >= MAX_FAILURES )); then
        COMMENT_OUT+=("${url}")
        FAILCOUNT["${url}"]=0
        DEAD["${url}"]=$(date -u +%s)
        echo "    Märkus: ${url} ebaõnnestus ${n} korda järjest – kommenteeritakse automaatselt välja."
      fi
      ;;
    *)
      # rc == 1 – ajutine taristuviga (G_COUNT=0) või kaitseks püsiv (G_COUNT=1).
      FAILED=$((FAILED + 1))
      reason=$(human_reason)
      FAIL_SET["${url}"]="${reason}"
      url_stats_add "${url}" 0
      R_FAIL+=("${file}"$'\t'"${url}"$'\t'"${reason}")
      if (( G_COUNT == 1 )); then
        CIRCUIT_FAILURES=0
        n="${FAILCOUNT[$url]:-0}"
        n=$((10#$n + 1))
        FAILCOUNT["${url}"]=$n
        if (( n >= MAX_FAILURES )); then
          COMMENT_OUT+=("${url}")
          FAILCOUNT["${url}"]=0
          DEAD["${url}"]=$(date -u +%s)
          echo "    Märkus: ${url} ebaõnnestus ${n} korda järjest – kommenteeritakse automaatselt välja."
        fi
      else
        CIRCUIT_FAILURES=$((CIRCUIT_FAILURES + 1))
        RETRY_ONCE+=("${url}")
      fi
      ;;
  esac
}

# -----------------------------------------------------------------------------
# Sündmuste logi (ringpuhver max 20, uusimad eespool).
# -----------------------------------------------------------------------------
add_event() {
  local ev="$1" f="$2" u="$3" d="$4" iso e
  [[ -z "${f}" ]] && f="-"
  [[ -z "${u}" ]] && u="-"
  [[ -z "${d}" ]] && d="-"
  iso=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
  e="${iso}"$'\t'"${ev}"$'\t'"${f}"$'\t'"${u}"$'\t'"${d}"
  EVENTS=( "${e}" "${EVENTS[@]}" )
  if (( ${#EVENTS[@]} > 20 )); then
    EVENTS=( "${EVENTS[@]:0:20}" )
  fi
}

# Kas uusim AUTH_* sündmus on AUTH_EXPIRED (st. taastumist pole veel logitud).
auth_state_has_expired() {
  local i e ev
  for i in "${!EVENTS[@]}"; do
    e="${EVENTS[$i]}"
    ev="${e#*$'\t'}"
    ev="${ev%%$'\t'*}"
    case "${ev}" in
      AUTH_EXPIRED) return 0 ;;
      AUTH_RECOVERED) return 1 ;;
    esac
  done
  return 1
}

# -----------------------------------------------------------------------------
# Kommentaari töötlus (awk, URL ENVIRON kaudu, atomaarne ülekirjutus).
# Võrdleb ainult rea URL-i osa (enne '[[:space:]]+#') ja säilitab
# valikulise ' # Nimetus' kommentaari täpselt muutumatuna.
# -----------------------------------------------------------------------------
comment_out_url() {
  local file="$1" url="$2" tmp rc
  tmp="$(mktemp "$(dirname "${file}")/.cmt.XXXXXX")"
  TARGET_URL="${url}" awk '
    BEGIN { u = ENVIRON["TARGET_URL"]; changed = 0 }
    function urlpart(s,    p) {
      if (match(s, /[[:space:]]+#/)) { return substr(s, 1, RSTART-1) }
      return s
    }
    {
      line = $0
      t = line
      gsub(/^[ \t]+|[ \t\r]+$/, "", t)
      if (t != "" && substr(t,1,1) != "#") {
        if (urlpart(t) == u) { print "# " t; changed = 1 }
        else { print line }
      } else {
        print line
      }
    }
    END { exit (changed ? 0 : 1) }
  ' "${file}" > "${tmp}"
  rc=$?
  if (( rc == 0 )); then
    mv "${tmp}" "${file}"
    return 0
  fi
  rm -f "${tmp}"
  return 1
}

uncomment_url() {
  local file="$1" url="$2" tmp rc
  tmp="$(mktemp "$(dirname "${file}")/.unc.XXXXXX")"
  TARGET_URL="${url}" awk '
    BEGIN { u = ENVIRON["TARGET_URL"]; n = 0; active = 0 }
    function urlpart(s,    p) {
      if (match(s, /[[:space:]]+#/)) { return substr(s, 1, RSTART-1) }
      return s
    }
    {
      line[n] = $0
      t = $0
      gsub(/^[ \t]+|[ \t\r]+$/, "", t)
      trim[n] = t
      if (t != "" && substr(t,1,1) != "#" && urlpart(t) == u) { active = 1 }
      n++
    }
    END {
      changed = 0
      for (i = 0; i < n; i++) {
        t = trim[i]
        if (!active && changed == 0 && t != "" && substr(t,1,1) == "#") {
          tt = t
          sub(/^#[ \t]*/, "", tt)
          if (urlpart(tt) == u) { print tt; changed = 1; continue }
        }
        print line[i]
      }
      exit (changed ? 0 : 1)
    }
  ' "${file}" > "${tmp}"
  rc=$?
  if (( rc == 0 )); then
    mv "${tmp}" "${file}"
    return 0
  fi
  rm -f "${tmp}"
  return 1
}

# -----------------------------------------------------------------------------
# Linkide kogumine (valideerimine + mälus-dedup + kategooriad + nimetused).
# Toetab valikulist inimloetavat nimetust kujul:
#   https://www.riigikohus.ee/et/kontaktid # Riigikohus
# (eraldaja: vähemalt üks tühik/TAB enne '#', et eristada URL-i #fragmendist).
# -----------------------------------------------------------------------------
collect_urls() {
  local file="$1" line url label n=0
  local section="" group="" cohort="" base fallback t
  local ppa_span=0 ppa_occurrence=0

  base="${file##*/}"
  fallback="${base}"
  if [[ "${base}" == "community.txt" ]]; then
    fallback="Kogukonna lisatud lehed"
  fi

  while IFS= read -r line; do
    line="${line%$'\r'}"   # CRLF-turvalisus (Windows'i reavahetused)
    t=$(printf '%s' "${line}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')

    [[ -z "${t}" ]] && continue

    if [[ "${t}" == \#* ]]; then
      # välja kommenteeritud link (# http...) – ignoreeri
      if [[ "${t}" =~ ^#[[:space:]]*https?:// ]]; then
        continue
      fi
      # sektsiooni pealkiri kujul '# ===== Pealkiri ====='
      if [[ "${t}" =~ ^#[[:space:]]*={5} ]]; then
        section="${t}"
        section="${section#\#}"
        section="${section//=/ }"
        section=$(printf '%s' "${section}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
        [[ -n "${section}" ]] || section=""
        group=""
        cohort=""
        # Uus sektsioon lõpetab võimaliku PPA vahemiku.
        ppa_span=0
        ppa_occurrence=0
      # koondgrupi pealkiri kujul '# === Pealkiri ==='
      elif [[ "${t}" =~ ^#[[:space:]]*={3} ]]; then
        cohort="${t}"
        cohort="${cohort#\#}"
        cohort="${cohort//=/ }"
        cohort=$(printf '%s' "${cohort}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
        group=""
      else
        # alarühma pealkiri kujul '# Pealkiri' – kehtib vaid sektsiooni sees
        if [[ -n "${section}" ]]; then
          group="${t#\#}"
          group=$(printf '%s' "${group}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
          # PPA duplikaatpealkirja tuvastus: master.txt-s esineb
          # "Ametid, inspektsioonid ja jõustruktuurid" kaks korda. Esimese ja
          # teise vahele jäävad alarühmad on PPA sisestruktuur – seo need
          # GROUP_PARENT kaudu ülempealkirja külge, et kategooria jääks üheks
          # tervikuks (ei poolitataks eraldi alakategooriateks).
          if [[ -n "${PPA_PARENT_GROUP}" && "${group}" == "${PPA_PARENT_GROUP}" ]]; then
            ppa_occurrence=$((ppa_occurrence + 1))
            if (( ppa_occurrence == 1 )); then
              ppa_span=1
            else
              ppa_span=0
            fi
          elif (( ppa_span == 1 )); then
            GROUP_PARENT["${group}"]="${PPA_PARENT_GROUP}"
          fi
        fi
      fi
      continue
    fi

    # Aktiivne URL – eralda URL-i osa ja valikuline nimetus.
    url="${t}"
    label=""
    if [[ "${t}" =~ ^(https?://[^[:space:]]+)[[:space:]]+#[[:space:]]*(.*)$ ]]; then
      url="${BASH_REMATCH[1]}"
      label="${BASH_REMATCH[2]}"
    fi

    if ! valid_url "${url}"; then
      echo "    JÄETAKSE VAHELE (vigane URL): ${url}" >&2
      SKIPPED=$((SKIPPED + 1))
      continue
    fi

    if [[ -n "${ACTIVE_URLS[$url]:-}" ]]; then
      echo "    (duplikaat jäetud vahele: ${url})" >&2
      continue
    fi

    ACTIVE_URLS["${url}"]="${file}"
    ORDERED_URLS+=("${url}")

    # Kategooria: jooksev sektsioon või faili nimetus.
    if [[ -n "${section}" ]]; then
      URL_CATEGORY["${url}"]="${section}"
    else
      URL_CATEGORY["${url}"]="${fallback}"
    fi

    # Alarühm: jooksev '#' pealkiri sektsiooni sees (võib jääda tühjaks).
    URL_GROUP["${url}"]="${group}"

    # Koondgrupp: jooksev '# === Pealkiri ===' pealkiri (võib jääda tühjaks).
    URL_COHORT["${url}"]="${cohort}"

    # Nimetus: valikuline '# Nimetus' või puhas domeen/tee.
    if [[ -n "${label}" ]]; then
      label=$(clean_label "${label}")
    fi
    if [[ -z "${label}" ]]; then
      label=$(default_label "${url}")
    fi
    URL_LABEL["${url}"]="${label}"

    n=$((n + 1))
  done < "${file}"
  echo "    ${file}: ${n} aktiivset URL-i"
}

# -----------------------------------------------------------------------------
# Töötlusjärjekord: vanim-enne + juhuslik nihe; PRIORITY_LAST_CATEGORIES lõppu.
# -----------------------------------------------------------------------------
build_queue() {
  local url file rec last_unix jitter sort_key tier qf c _sh now today_utc last_day
  local -a PRIORITY_LAST_ARR=()
  now=$(date -u +%s)
  today_utc=$(date -u -d "@${now}" +%Y-%m-%d 2>/dev/null || true)
  qf="$(mktemp "${TMPDIR:-/tmp}/archive-queue.XXXXXX")"
  QUEUE_FILE="${qf}"
  read -ra PRIORITY_LAST_ARR <<< "${PRIORITY_LAST_CATEGORIES:-}"
  for url in "${!ACTIVE_URLS[@]}"; do
    # Sharding: kui SHARD_TOTAL > 1, töötle ainult oma shardi URL-id.
    # Hash on deterministlik (SHA-256 esimesed 8 hex numbrit mod SHARD_TOTAL),
    # nii et sama URL langeb alati samasse shardi ja shardid on disjunktsed.
    if (( SHARD_TOTAL > 1 )); then
      _sh=$(printf '%s' "${url}" | sha256sum | cut -c1-8)
      _sh=$((16#${_sh} % SHARD_TOTAL))
      (( _sh == SHARD_INDEX )) || continue
    fi
    file="${ACTIVE_URLS[$url]}"
    rec="${LAST_OK[$url]:-}"
    last_unix=0
    if [[ -n "${rec}" ]]; then
      last_unix="${rec%%$'\t'*}"
      [[ "${last_unix}" =~ ^[0-9]+$ ]] || last_unix=0
    fi
    # Ööpäevane tsükkel on ankurdatud UTC kalendripäevale (MITTE libisevale
    # 24 h aknale). Libisev aken triivib: kui nimekiri jookseb läbi kauem kui
    # ööpäev, muutuks tsükli alguses tehtud leht uuesti "vanaks" enne, kui
    # jõutakse tsükli lõppu, ja osa lehti võiks seetõttu üldse tegemata jääda.
    # Kalendripäeva ankur garanteerib, et iga leht on täna tehtud siis, kui
    # tema viimane koopia jääb tänasesse UTC päeva.
    if (( last_unix > 0 )); then
      last_day=$(date -u -d "@${last_unix}" +%Y-%m-%d 2>/dev/null || true)
      if [[ -n "${today_utc}" && -n "${last_day}" && "${last_day}" == "${today_utc}" ]]; then
        NOT_DUE=$((NOT_DUE + 1))
        continue
      fi
      # Valikuline miinimumpaus: isegi uuel päeval ei tehta väga värsket lehte
      # kohe uuesti (nt 01:41 jooks pärast 23:59 eilset koopiat).
      if (( SNAPSHOT_MIN_INTERVAL > 0 )) && (( now - last_unix < SNAPSHOT_MIN_INTERVAL )); then
        NOT_DUE=$((NOT_DUE + 1))
        continue
      fi
    fi
    jitter=$(( RANDOM % 14400 ))
    sort_key=$(( last_unix + jitter ))
    # Prioriteeditase: 0 = tavaline (esimene), 1 = PRIORITY_LAST (viimane).
    tier=0
    for c in "${PRIORITY_LAST_ARR[@]}"; do
      if [[ "${URL_CATEGORY[$url]:-}" == *"${c}"* ||
            "${URL_GROUP[$url]:-}" == *"${c}"* ]]; then
        tier=1
        break
      fi
    done
    printf '%s\t%s\t%s\t%s\n' "${tier}" "${sort_key}" "${file}" "${url}" >> "${qf}"
  done
  mapfile -t ENTRIES < <(LC_ALL=C sort -t$'\t' -k1,1n -k2,2n -s "${qf}" | cut -f3-)
}

# -----------------------------------------------------------------------------
# Olekufailide kirjutamine (atomaarne + deterministlik sortimine)
# -----------------------------------------------------------------------------
write_state() {
  local key n tmp
  tmp="$(mktemp "$(dirname "${STATE_FILE}")/.state.XXXXXX")"
  {
    echo "# URL<TAB>järjestikuste ebaõnnestumiste arv (ainult aktiivsed loendurid)."
    echo "# Faili haldab arhiveerimisskript automaatselt."
  } > "${tmp}"
  {
    for key in "${!FAILCOUNT[@]}"; do
      n="${FAILCOUNT[$key]:-0}"
      (( n > 0 )) || continue
      printf '%s\t%s\n' "${key}" "${n}"
    done
  } | LC_ALL=C sort -t$'\t' -k1,1 >> "${tmp}"
  mv "${tmp}" "${STATE_FILE}"
}

write_dead() {
  local key tmp
  tmp="$(mktemp "$(dirname "${DEAD_FILE}")/.dead.XXXXXX")"
  {
    echo "# URL<TAB>unix-aeg (millal link kommenteeriti välja)."
    echo "# Faili haldab arhiveerimisskript automaatselt."
  } > "${tmp}"
  {
    for key in "${!DEAD[@]}"; do
      printf '%s\t%s\n' "${key}" "${DEAD[$key]}"
    done
  } | LC_ALL=C sort -t$'\t' -k1,1 >> "${tmp}"
  mv "${tmp}" "${DEAD_FILE}"
}

write_last() {
  local key tmp
  tmp="$(mktemp "$(dirname "${LAST_FILE}")/.last.XXXXXX")"
  {
    echo "# URL<TAB>last_unix_ts<TAB>wayback_ts<TAB>final_url"
    echo "# Faili haldab arhiveerimisskript automaatselt."
  } > "${tmp}"
  {
    for key in "${!LAST_OK[@]}"; do
      printf '%s\t%s\n' "${key}" "${LAST_OK[$key]}"
    done
  } | LC_ALL=C sort -t$'\t' -k1,1 >> "${tmp}"
  mv "${tmp}" "${LAST_FILE}"
}

write_url_stats() {
  local key rec attempts successes tmp
  tmp="$(mktemp "$(dirname "${URL_STATS_FILE}")/.urlstats.XXXXXX")"
  {
    echo "# URL<TAB>attempts<TAB>successes"
    echo "# attempts = katseid (õnnestunud + ebaõnnestunud lõpp-tulemusega jooksud;"
    echo "#            järjekorda jäänud ei loeta katseks)."
    echo "# Õnnestumise % = successes / attempts * 100."
    echo "# Arvestust peetakse alates esimesest jooksust, mis selle funktsiooniga"
    echo "# käivitus; varasemat lehe kaupa ajalugu ei rekonstrueerita."
    echo "# Faili haldab arhiveerimisskript automaatselt."
  } > "${tmp}"
  {
    for key in "${!URL_STATS[@]}"; do
      rec="${URL_STATS[$key]}"
      attempts="${rec%%$'\t'*}"
      successes="${rec#*$'\t'}"
      [[ "${attempts}" =~ ^[0-9]+$ ]] || attempts=0
      [[ "${successes}" =~ ^[0-9]+$ ]] || successes=0
      printf '%s\t%s\t%s\n' "${key}" "${attempts}" "${successes}"
    done
  } | LC_ALL=C sort -t$'\t' -k1,1 >> "${tmp}"
  mv "${tmp}" "${URL_STATS_FILE}"
}

write_events() {
  local tmp
  tmp="$(mktemp "$(dirname "${EVENTS_FILE}")/.ev.XXXXXX")"
  {
    echo "# iso_utc<TAB>event<TAB>file<TAB>url<TAB>detail (uusimad eespool)."
    for e in "${EVENTS[@]}"; do
      printf '%s\n' "${e}"
    done
  } > "${tmp}"
  mv "${tmp}" "${EVENTS_FILE}"
}

write_history() {
  local tmp
  tmp="$(mktemp "$(dirname "${HISTORY_FILE}")/.hist.XXXXXX")"
  {
    echo "# iso_utc<TAB>status<TAB>dur_sec<TAB>success<TAB>total<TAB>pct<TAB>auth"
    for h in "${HISTORY_ROWS[@]}"; do
      printf '%s\n' "${h}"
    done
  } > "${tmp}"
  mv "${tmp}" "${HISTORY_FILE}"
}

write_monthly() {
  local tmp key
  tmp="$(mktemp "$(dirname "${MONTHLY_FILE}")/.mon.XXXXXX")"
  {
    echo "# YYYY-MM<TAB>runs<TAB>snapshots<TAB>sum_pct<TAB>sum_dur_sec"
    for key in $(printf '%s\n' "${!MONTHLY[@]}" | LC_ALL=C sort | tail -n 12); do
      printf '%s\t%s\n' "${key}" "${MONTHLY[$key]}"
    done
  } > "${tmp}"
  mv "${tmp}" "${MONTHLY_FILE}"
}

write_totals() {
  local tmp
  tmp="$(mktemp "$(dirname "${TOTALS_FILE}")/.tot.XXXXXX")"
  jq -n \
    --arg first "${TOTALS_FIRST}" \
    --argjson runs "${TOTALS_RUNS}" \
    --argjson snaps "${TOTALS_SNAPS}" \
    --argjson streak "${TOTALS_STREAK}" \
    '{first_run_utc:$first, total_runs:$runs, total_snapshots:$snaps, healthy_streak:$streak}' > "${tmp}"
  mv "${tmp}" "${TOTALS_FILE}"
}

# -----------------------------------------------------------------------------
# URL-i olemasolu kontroll (sh. kommenteeritud / '# Nimetus' kujud).
# -----------------------------------------------------------------------------
url_is_present() {
  local url="$1" f
  for f in "${FILES_ARR[@]}"; do
    [[ -f "${f}" ]] || continue
    if TARGET_URL="${url}" awk '
      BEGIN { u = ENVIRON["TARGET_URL"]; found = 0 }
      function urlpart(s,    p) {
        if (match(s, /[[:space:]]+#/)) { return substr(s, 1, RSTART-1) }
        return s
      }
      {
        t = $0
        gsub(/^[ \t]+|[ \t\r]+$/, "", t)
        if (t == "") { next }
        if (substr(t,1,1) != "#") {
          if (urlpart(t) == u) { found = 1 }
        } else {
          tt = t
          sub(/^#[ \t]*/, "", tt)
          if (urlpart(tt) == u) { found = 1 }
        }
      }
      END { exit (found ? 0 : 1) }
    ' "${f}"; then
      return 0
    fi
  done
  return 1
}

# -----------------------------------------------------------------------------
# Aja vormindamine (Eesti kohalik aeg + UTC)
# -----------------------------------------------------------------------------
ee_time() {
  local ts="${1:-}" out
  if [[ -n "${ts}" && "${ts}" =~ ^[0-9]+$ ]]; then
    out=$(TZ=Europe/Tallinn date -d "@${ts}" +"%d.%m.%Y %H:%M %Z" 2>/dev/null)
  else
    out=$(TZ=Europe/Tallinn date +"%d.%m.%Y %H:%M %Z" 2>/dev/null)
  fi
  printf '%s' "${out}"
}

utc_iso() {
  local ts="${1:-}" out
  if [[ -n "${ts}" && "${ts}" =~ ^[0-9]+$ ]]; then
    out=$(date -u -d "@${ts}" +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null)
  else
    out=$(date -u +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null)
  fi
  printf '%s' "${out}"
}

# Ajakava inimloetaval kujul, nt "01:41 UTC".
# Tuletatud SCHEDULE_MINUTE_UTC / SCHEDULE_HOURS_UTC väärtustest, et aruanne,
# exports/status.json ja next_check ei läheks cron-iga lahku.
schedule_hours_text() {
  local h out="" sep=" ja "
  local -a hours
  IFS=',' read -ra hours <<< "${SCHEDULE_HOURS_UTC}"
  for h in "${hours[@]}"; do
    h="${h//[^0-9]/}"
    [[ -n "${h}" ]] || continue
    out+="${out:+${sep}}$(printf '%02d' "$((10#${h}))"):$(printf '%02d' "$((10#${SCHEDULE_MINUTE_UTC}))")"
  done
  [[ -n "${out}" ]] || out="$(printf '%02d:%02d' 0 "${SCHEDULE_MINUTE_UTC}")"
  printf '%s UTC' "${out}"
}

# Sama ajakava Eesti aja järgi, nt "03:41 EET" (suvel EEST).
schedule_hours_text_eet() {
  local h ts out="" sep=" ja " zone=""
  local -a hours
  IFS=',' read -ra hours <<< "${SCHEDULE_HOURS_UTC}"
  for h in "${hours[@]}"; do
    h="${h//[^0-9]/}"
    [[ -n "${h}" ]] || continue
    ts=$(date -u -d "$(date -u +%Y-%m-%d) $(printf '%02d' "$((10#${h}))"):$(printf '%02d' "$((10#${SCHEDULE_MINUTE_UTC}))"):00" +%s 2>/dev/null || true)
    [[ "${ts}" =~ ^[0-9]+$ ]] || continue
    out+="${out:+${sep}}$(TZ=Europe/Tallinn date -d "@${ts}" +%H:%M)"
    zone=$(TZ=Europe/Tallinn date -d "@${ts}" +%Z)
  done
  printf '%s %s' "${out}" "${zone:-EET}"
}

# Järgmine ajastatud kontroll (SCHEDULE_HOURS_UTC:SCHEDULE_MINUTE_UTC) unix-ajana.
next_check_epoch() {
  local now
  now=$(date -u +%s)
  local ts d h hh mm
  mm=$(printf '%02d' "$((10#${SCHEDULE_MINUTE_UTC}))")
  local -a hours
  IFS=',' read -ra hours <<< "${SCHEDULE_HOURS_UTC}"
  for d in 0 1 2 3; do
    for h in "${hours[@]}"; do
      h="${h//[^0-9]/}"
      [[ -n "${h}" ]] || continue
      hh=$(printf '%02d' "$((10#${h}))")
      ts=$(date -u -d "$(date -u -d "+${d} days" +%Y-%m-%d) ${hh}:${mm}:00" +%s 2>/dev/null || true)
      [[ "${ts}" =~ ^[0-9]+$ ]] || continue
      if (( ts > now + 60 )); then
        echo "${ts}"
        return 0
      fi
    done
  done
  echo $(( now + 43200 ))
}

# Tekstiline progressiriba (n / max): täidetud '█', tühi '░'.
progress_bar() {
  local n="$1" max="$2" i out=""
  for ((i=0; i<max; i++)); do
    if (( i < n )); then out+="█"; else out+="░"; fi
  done
  printf '%s' "${out}"
}

# RFC 4180 CSV väli: varjesta jutumärgid (" -> "") ja komad/rea-vahetused.
csv_field() {
  local f="$1"
  if [[ "${f}" == *'"'* || "${f}" == *','* || "${f}" == *$'\r'* || "${f}" == *$'\n'* ]]; then
    f="${f//\"/\"\"}"
    f="\"${f}\""
  fi
  printf '%s' "${f}"
}

csv_row() {
  local out="" f
  for f in "$@"; do
    if [[ -n "${out}" ]]; then out+=","; fi
    out+="$(csv_field "${f}")"
  done
  printf '%s\n' "${out}"
}

xml_escape() {
  local s="$1"
  s="${s//&/\&amp;}"
  s="${s//</\&lt;}"
  s="${s//>/\&gt;}"
  s="${s//\"/\&quot;}"
  s="${s//\'/\&apos;}"
  printf '%s' "${s}"
}

# -----------------------------------------------------------------------------
# Ekspordifailid ajakirjandusele ja kogukonnale
# -----------------------------------------------------------------------------
write_csv() {
  local tmp rows u file cat sub name final wayback unix redirect olek ee ut
  local ava changes history rec rest
  local srec attempts successes pct ok_fraktsioon
  tmp="$(mktemp "$(dirname "${CSV_FILE}")/.csv.XXXXXX")"
  rows="$(mktemp "$(dirname "${CSV_FILE}")/.csvrows.XXXXXX")"

  printf '\xEF\xBB\xBF' > "${tmp}"
  csv_row "nimekiri" "kategooria" "alarühm" "nimetus" "url" "final_url" "umbersuunamine" "olek" "ajatempel_eesti" "ajatempel_utc" "ava_koopia_url" "vordle_muudatusi_url" "ajalugu_url" "onnestumine_protsent" "onnestumine" >> "${tmp}"

  : > "${rows}"
  for u in "${!ACTIVE_URLS[@]}"; do
    file="${ACTIVE_URLS[$u]}"
    cat="${URL_CATEGORY[$u]:-}"
    [[ -z "${cat}" ]] && cat="Muu"
    sub="${URL_GROUP[$u]:-}"
    name="${URL_LABEL[$u]:-$(default_label "${u}")}"

    wayback=""; final="${u}"; unix=""; olek="Ootel"
    if [[ -n "${LAST_OK[$u]:-}" ]]; then
      rec="${LAST_OK[$u]}"
      unix="${rec%%$'\t'*}"
      rest="${rec#*$'\t'}"
      wayback="${rest%%$'\t'*}"
      final="${rest#*$'\t'}"
      [[ -z "${final}" ]] && final="${u}"
      if is_fresh "${u}"; then
        olek="Värskelt salvestatud"
      else
        olek="Eelmine koopia"
      fi
    elif [[ -n "${QUEUE_SET[$u]:-}" ]]; then
      olek="Järjekorras"
    elif [[ -n "${FAIL_SET[$u]:-}" ]]; then
      olek="Ajutine tõrge"
    fi

    redirect="ei"
    [[ "${final}" != "${u}" ]] && redirect="jah"

    ee=""; ut=""
    if [[ -n "${unix}" && "${unix}" =~ ^[0-9]+$ ]]; then
      ee=$(ee_time "${unix}")
      ut=$(utc_iso "${unix}")
    fi

    ava=""
    if [[ -n "${wayback}" ]]; then
      ava="https://web.archive.org/web/${wayback}/${final}"
    fi
    changes="https://web.archive.org/web/changes/${u}"
    history="https://web.archive.org/web/*/${u}"

    # Õnnestumise arvestus lehe kaupa.
    pct=""; ok_fraktsioon=""
    srec="${URL_STATS[$u]:-}"
    if [[ -n "${srec}" ]]; then
      attempts="${srec%%$'\t'*}"; successes="${srec#*$'\t'}"
      [[ "${attempts}" =~ ^[0-9]+$ ]] || attempts=0
      [[ "${successes}" =~ ^[0-9]+$ ]] || successes=0
      if (( attempts > 0 )); then
        pct=$(( successes * 100 / attempts ))
        ok_fraktsioon="${pct}% (${successes}/${attempts})"
      fi
    fi

    csv_row "${file}" "${cat}" "${sub}" "${name}" "${u}" "${final}" "${redirect}" "${olek}" "${ee}" "${ut}" "${ava}" "${changes}" "${history}" "${pct}" "${ok_fraktsioon}" >> "${rows}"
  done

  LC_ALL=C sort "${rows}" >> "${tmp}"
  rm -f "${rows}"
  mv "${tmp}" "${CSV_FILE}"
}

write_xml() {
  local tmp i e iso ev f u d
  tmp="$(mktemp "$(dirname "${XML_FILE}")/.xml.XXXXXX")"
  {
    printf '<?xml version="1.0" encoding="utf-8"?>\n'
    printf '<feed xmlns="http://www.w3.org/2005/Atom">\n'
    printf '  <title>%s</title>\n' "$(xml_escape "Eesti veebiarhiiv – sündmused ja muudatused")"
    printf '  <id>%s</id>\n' "$(xml_escape "${RAW_EXPORTS}/events.xml")"
    printf '  <updated>%s</updated>\n' "$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
    printf '  <link rel="self" href="%s"/>\n' "$(xml_escape "${RAW_EXPORTS}/events.xml")"
    for i in "${!EVENTS[@]}"; do
      e="${EVENTS[$i]}"
      IFS=$'\t' read -r iso ev f u d <<< "${e}"
      printf '  <entry>\n'
      printf '    <title>%s</title>\n' "$(xml_escape "$(event_human "${ev}")")"
      printf '    <id>%s</id>\n' "$(xml_escape "${RAW_EXPORTS}/events.xml#${iso}-${ev}-${i}")"
      printf '    <updated>%s</updated>\n' "$(xml_escape "${iso}")"
      if [[ -n "${u}" && "${u}" != "-" ]]; then
        printf '    <link href="%s"/>\n' "$(xml_escape "https://web.archive.org/web/*/${u}")"
      else
        printf '    <link href="%s"/>\n' "$(xml_escape "${RAW_EXPORTS}/events.xml")"
      fi
      printf '    <content type="html">&lt;p&gt;%s&lt;/p&gt;&lt;p&gt;%s&lt;/p&gt;</content>\n' \
        "$(xml_escape "${d}")" "$(xml_escape "Nimekiri: ${f} · URL: ${u}")"
      printf '  </entry>\n'
    done
    printf '</feed>\n'
  } > "${tmp}"
  mv "${tmp}" "${XML_FILE}"
}

write_json() {
  local tmp
  tmp="$(mktemp "$(dirname "${JSON_FILE}")/.json.XXXXXX")"
  jq -n \
    --arg repo "${REPO}" \
    --arg status "${RUN_STATUS}" \
    --arg last_utc "${ISO_NOW}" \
    --arg last_eet "$(ee_time)" \
    --arg next_eet "$(ee_time "$(next_check_epoch)")" \
    --argjson dur_sec "${DUR_SEC}" \
    --argjson success "${SUCCESS}" \
    --argjson failed "${FAILED}" \
    --argjson queued "${QUEUED}" \
    --argjson total_active "${TOTAL_ACTIVE}" \
    --argjson pct "${PCT}" \
    --argjson auth "${AUTH}" \
    --arg first_run_utc "${TOTALS_FIRST}" \
    --argjson total_runs "${TOTALS_RUNS}" \
    --argjson total_snapshots "${TOTALS_SNAPS}" \
    --argjson healthy_streak "${TOTALS_STREAK}" \
    '{
      repository:$repo,
      generated_at_utc:$last_utc,
      generated_at_eest:$last_eet,
      next_check_eest:$next_eet,
      run_status:$status,
      last_run:{duration_seconds:$dur_sec, success:$success, failed:$failed, queued:$queued, processed:($success+$failed+$queued), success_percent:$pct, authenticated:($auth==1)},
      totals:{first_run_utc:$first_run_utc, total_runs:$total_runs, total_snapshots:$total_snapshots, healthy_streak:$healthy_streak},
      watched_urls:$total_active
    }' > "${tmp}"
  mv "${tmp}" "${JSON_FILE}"
}

# -----------------------------------------------------------------------------
# Ühe arhiivirea renderdamine STATUS.md "Kogu arhiiv" tabelisse.
# -----------------------------------------------------------------------------
render_link_row() {
  local u="$1" icon name short final wayback unix fresh redirect time_disp links rec rest
  local srec attempts successes pct pct_disp name_cell
  icon="–"; name="${URL_LABEL[$u]:-$(default_label "$u")}"; short=$(default_label "$u")
  # Klikitav nimetus: inimloetav nimi paksus kirjas; kui seda pole, siis puhas
  # domeen/tee ilma rõhutuseta. Link viib alati algsele aadressile.
  if [[ "${name}" == "${short}" ]]; then
    name_cell="[$(md_text "${short}")]($(md_url "$u"))"
  else
    name_cell="[**$(md_text "${name}")**]($(md_url "$u"))"
  fi
  final="$u"; wayback=""; unix=""; fresh=0
  if [[ -n "${LAST_OK[$u]:-}" ]]; then
    rec="${LAST_OK[$u]}"; unix="${rec%%$'\t'*}"; rest="${rec#*$'\t'}"; wayback="${rest%%$'\t'*}"; final="${rest#*$'\t'}"; [[ -z "$final" ]] && final="$u"
    if is_fresh "${u}"; then
      fresh=1; icon="🟢"
    else
      icon="🟡"
    fi
  elif [[ -n "${QUEUE_SET[$u]:-}" ]]; then
    icon="⏳"
  elif [[ -n "${FAIL_SET[$u]:-}" ]]; then
    icon="🔴"
  fi
  redirect=""
  [[ "${final}" != "${u}" ]] && redirect=" ↪️"
  time_disp=""
  if [[ -n "${unix}" && "${unix}" =~ ^[0-9]+$ ]]; then
    time_disp=$(ee_time "${unix}")
    [[ "$fresh" == 1 ]] || time_disp="${time_disp} _(eelmine)_"
  fi
  # Õnnestumise % lehe kaupa (eluea arvestus URL_STATS-ist).
  pct_disp="–"
  srec="${URL_STATS[$u]:-}"
  if [[ -n "${srec}" ]]; then
    attempts="${srec%%$'\t'*}"; successes="${srec#*$'\t'}"
    [[ "${attempts}" =~ ^[0-9]+$ ]] || attempts=0
    [[ "${successes}" =~ ^[0-9]+$ ]] || successes=0
    if (( attempts > 0 )); then
      pct=$(( successes * 100 / attempts ))
      pct_disp="**${pct}%** _(${successes}/${attempts})_"
    fi
  fi
  links=""
  if [[ -n "${wayback}" ]]; then
    links="[Ava koopia](https://web.archive.org/web/${wayback}/$(md_url "${final}"))"
  fi
  [[ -n "$links" ]] && links+=" · "
  links+="[Võrdle muudatusi](https://web.archive.org/web/changes/$(md_url "${u}")) · [Ajalugu](https://web.archive.org/web/*/$(md_url "${u}"))"
  echo "| ${icon} | ${name_cell}${redirect} | ${time_disp:-–} | ${pct_disp} | ${links} |"
}

# -----------------------------------------------------------------------------
# STATUS.md aruanne – kogukonna- ja ajakirjandussõbralik, 11-osaline struktuur
# -----------------------------------------------------------------------------
write_status() {
  local tmp auth_label next_eet last_eet
  local badge1 badge2 badge3 badge4 color_status color_pct
  local now_unix rel30 rel30_s rel30_t
  local alert_kind alert_text
  local u name short final wayback unix fresh icon time_disp redirect links rec rest
  local cat total fresh_cnt
  local empty_group_seen
  local g grp grp_total grp_fresh ug child coh
  local -a CAT_LIST url_list render_urls xlabels bars
  local -a _cat_order _present_cat_list _present_group_list GROUP_ORDER grp_subcats children_sorted
  declare -A SEEN_LABEL CAT_SEEN SEEN_ORDER PRESENT_CAT PRESENT_GROUP
  declare -A SUBCAT_COHORT _cohort_seen
  local i e iso ev f d t_ts t_eet
  local dead_ts retry_unix retry_eet
  local key runs snaps sum_pct sum_dur avg_pct
  local h sc tot pct
  local label

  auth_label="EI (anonüümne)"; (( AUTH == 1 )) && auth_label="JAH (autenditud)"
  next_eet=$(ee_time "$(next_check_epoch)")
  last_eet=$(ee_time)
  now_unix=$(date -u +%s)

  tmp="$(mktemp "$(dirname "${STATUS_FILE}")/.status.XXXXXX")"

  {
    # ---------- 1. Päis ja märgised ----------
    echo "# Eesti avaliku veebi arhiiv — seis ja muudatused"
    echo ""
    echo "See leht näitab Eesti avaliku veebi automaatse arhiveerimise hetkeseisu. Iga lehekülje koopia salvestatakse Internet Archive'i Wayback Machine'i ja jääb kõigile tasuta, muutumatul kujul kättesaadavaks."
    echo ""

    case "${RUN_STATUS}" in
      Täielik) color_status="green" ;;
      Osaline*) color_status="yellow" ;;
      Aruanne*) color_status="blue" ;;
      *) color_status="red" ;;
    esac
    color_pct="green"; (( PCT < 100 )) && color_pct="yellow"
    badge1="https://img.shields.io/badge/$(url_encode "arhiivi seis")-$(url_encode "${RUN_STATUS}")-${color_status}"
    badge2="https://img.shields.io/badge/$(url_encode "uuendatud EET/EEST")-$(url_encode "${last_eet}")-blue"
    badge3="https://img.shields.io/badge/$(url_encode "arhiveeritud ok / kokku (%)")-$(url_encode "${SUCCESS}/${PROCESSED} (${PCT}%)")-${color_pct}"
    badge4="https://img.shields.io/badge/$(url_encode "järgmine kontroll EET/EEST")-$(url_encode "${next_eet}")-lightgrey"
    echo "![arhiivi seis](${badge1}) ![uuendatud EET/EEST](${badge2}) ![arhiveeritud ok/kokku](${badge3}) ![järgmine kontroll EET/EEST](${badge4})"
    echo ""

    # ---------- 1b. Ajakava hoiatusriba ----------
    # Vaikimisi tühi plokk: märgised on alati olemas, sisu kirjutab vajadusel
    # schedule-watchdog töövoog (vahelejäänud ajastatud jooks).
    echo "${STALE_BANNER_START}"
    echo "${STALE_BANNER_END}"
    echo ""

    # ---------- 2. Kiirtööriistade tabel ----------
    echo "## Kiirtööriistad"
    echo ""
    echo "| Tööriist | Link |"
    echo "|---|---|"
    echo "| 📊 Exceli tabel (kõik lehed) | [Laadi alla snapshots.csv](${RAW_EXPORTS}/snapshots.csv) |"
    echo "| 👥 Isikkooseisu muudatused | [Vaata ISIKKOOSEIS-MUUDATUSED.md](./ISIKKOOSEIS-MUUDATUSED.md) |"
    echo "| 🔔 Isikkooseisu RSS | [Telli roster-muudatused.xml](${RAW_EXPORTS}/roster-muudatused.xml) |"
    echo "| 🔔 RSS/Atom teavitused | [Telli events.xml](${RAW_EXPORTS}/events.xml) |"
    echo "| ➕ Uue lehe soovitamine | [Täida veebivorm](${ISSUE_URL}) |"
    echo "| 📖 Käsiraamat ajakirjanikele ja kogukonnale | [Ava Wiki](https://github.com/${REPO}/wiki) |"
    echo ""

    # ---------- 3. TIP kast + sisukord + GFM hoiatus ----------
    echo "> [!TIP]"
    echo "> Otsi sellest lehest kiirelt: vajuta **Ctrl + F** (Windows) või **Cmd + F** (Mac) ja kirjuta asutuse nimi või aadress."
    echo ""
    echo "## Sisukord"
    echo ""
    echo "1. [Viimased olulised muudatused](#viimased-olulised-muudatused)"
    echo "2. [Hetkel kättesaamatud või aegunud lehed](#hetkel-kättesaamatud-või-aegunud-lehed)"
    echo "3. [Arhiivi ülevaade](#arhiivi-ülevaade)"
    echo "4. [Kogu arhiiv valdkondade kaupa](#kogu-arhiiv-valdkondade-kaupa)"
    echo "5. [Lisavaated uurimistööks](#lisavaated-uurimistööks)"
    echo "6. [Kuidas arhiivi kasutada ja artiklis viidata](#kuidas-arhiivi-kasutada-ja-artiklis-viidata)"
    echo "7. [⚙️ Tehniline info ja arendajatele](#tehniline-info-ja-arendajatele)"
    echo ""

    if (( REPORT_ONLY == 1 )); then
      alert_kind="NOTE"
      alert_text="Aruanne on taasesitatud olemasolevatest andmetest – veebilehti ei arhiveeritud uuesti."
    elif (( AUTH_EXPIRED == 1 )) || [[ "${RUN_STATUS}" == *"kaitselüliti"* ]]; then
      alert_kind="CAUTION"
      alert_text="Arhiveerimine vajab tähelepanu: autentimine aegus (HTTP 401) või kaitselüliti seiskas jooksu. Andmed uuenevad kohe, kui tingimused paranevad."
    elif (( FAILED > 0 )) || (( ${#DEAD[@]} > 0 )) || [[ "${RUN_STATUS}" != "Täielik" ]]; then
      alert_kind="WARNING"
      alert_text="Mõni leht ei vastanud või jooks katkes enne lõppu. Kehtivad varasemad koopiad on endiselt allpool näha."
    else
      alert_kind="NOTE"
      alert_text="Kõik jälgitavad lehed arhiveeriti edukalt – tõrkeid ei tuvastatud."
    fi
    echo "> [!${alert_kind}]"
    echo "> ${alert_text}"
    echo ""

    # ---------- 4. Viimased olulised muudatused ----------
    echo "## Viimased olulised muudatused"
    echo ""
    if (( ${#EVENTS[@]} > 0 )); then
      echo "| Aeg (Eesti) | Sündmus | Detail | Lingid |"
      echo "|---|---|---|---|"
      for e in "${EVENTS[@]}"; do
        IFS=$'\t' read -r iso ev f u d <<< "${e}"
        t_ts=$(date -u -d "${iso}" +%s 2>/dev/null || true)
        t_eet=$(ee_time "${t_ts}")
        detail="${d}"
        if [[ -n "${u}" && "${u}" != "-" ]]; then
          name="${URL_LABEL[$u]:-$(default_label "$u")}"
          detail="**$(md_text "${name}")** — $(md_text "${d}")"
        fi
        links="–"
        if [[ -n "${u}" && "${u}" != "-" ]]; then
          links="[Võrdle muudatusi](https://web.archive.org/web/changes/$(md_url "${u}")) · [Ava koopia](https://web.archive.org/web/$(md_url "${u}")) · [Kogu ajalugu](https://web.archive.org/web/*/$(md_url "${u}"))"
        fi
        echo "| ${t_eet} | $(event_human "${ev}") | ${detail} | ${links} |"
      done
    else
      echo "_Sündmusi veel pole – need ilmuvad siia, kui mõni link muutub, peatub või taastub._"
    fi
    echo ""

    # ---------- 5. Hetkel kättesaamatud või aegunud lehed ----------
    echo "## Hetkel kättesaamatud või aegunud lehed"
    echo ""

    if (( ${#FAIL_SET[@]} > 0 )); then
      echo "### 🔴 Viimasel kontrollil ei vastanud"
      echo ""
      echo "| Leht | Põhjus | Eelmine koopia |"
      echo "|---|---|---|"
      for u in $(printf '%s\n' "${!FAIL_SET[@]}" | LC_ALL=C sort); do
        name="${URL_LABEL[$u]:-$(default_label "$u")}"
        reason="${FAIL_SET[$u]}"
        prev="–"
        if [[ -n "${LAST_OK[$u]:-}" ]]; then
          rec="${LAST_OK[$u]}"; rest="${rec#*$'\t'}"; wb="${rest%%$'\t'*}"; fin="${rest#*$'\t'}"; [[ -z "$fin" ]] && fin="$u"
          if [[ -n "$wb" ]]; then prev="[Ava eelmine koopia](https://web.archive.org/web/${wb}/$(md_url "$fin"))"; fi
        fi
        echo "| **$(md_text "$name")** ($(ext_link "$(default_label "$u")")) | $(md_text "$reason") | ${prev} |"
      done
      echo ""
    fi

    # 🕒 üle 3 päeva ilma uue koopiata
    echo "### 🕒 Üle 3 päeva ilma uue koopiata"
    echo ""
    echo "| Leht | Viimane koopia (Eesti) | Lingid |"
    echo "|---|---|---|"
    stale=0
    for u in "${!ACTIVE_URLS[@]}"; do
      [[ -n "${FAIL_SET[$u]:-}" ]] && continue
      rec="${LAST_OK[$u]:-}"; [[ -z "$rec" ]] && continue
      unix="${rec%%$'\t'*}"; [[ "$unix" =~ ^[0-9]+$ ]] || continue
      (( now_unix - unix > 259200 )) || continue
      name="${URL_LABEL[$u]:-$(default_label "$u")}"
      echo "| **$(md_text "$name")** ($(ext_link "$(default_label "$u")")) | $(ee_time "$unix") | [Ajalugu](https://web.archive.org/web/*/$(md_url "$u")) |"
      stale=$((stale+1))
    done
    if (( stale == 0 )); then
      echo "| – | – | – |"
    fi
    echo ""

    # 🟠 korduvalt ebaõnnestunud
    echo "### 🟠 Korduvalt ebaõnnestunud (enne automaatset pausi)"
    echo ""
    echo "| Leht | Ebaõnnestumisi | Progress |"
    echo "|---|---|---|"
    fcnt=0
    for u in $(printf '%s\n' "${!FAILCOUNT[@]}" | LC_ALL=C sort); do
      n="${FAILCOUNT[$u]:-0}"; (( n >= 1 )) || continue
      name="${URL_LABEL[$u]:-$(default_label "$u")}"
      bar=$(progress_bar "$n" "$MAX_FAILURES")
      echo "| **$(md_text "$name")** ($(ext_link "$(default_label "$u")")) | ${n} / ${MAX_FAILURES} | \`${bar}\` |"
      fcnt=$((fcnt+1))
    done
    if (( fcnt == 0 )); then
      echo "| – | – | – |"
    fi
    echo ""

    # ---------- 6. Arhiivi ülevaade ----------
    rel30_s=0; rel30_t=0; rel30=100
    for h in "${HISTORY_ROWS[@]}"; do
      IFS=$'\t' read -r _ _ _ sc tot _ _ <<< "${h}"
      [[ "$sc" =~ ^[0-9]+$ ]] || continue
      [[ "$tot" =~ ^[0-9]+$ ]] || continue
      rel30_s=$((rel30_s + sc))
      rel30_t=$((rel30_t + tot))
    done
    (( rel30_t > 0 )) && rel30=$(( rel30_s * 100 / rel30_t ))

    echo "## Arhiivi ülevaade"
    echo ""
    echo "| Jälgitavad lehed | Värskelt salvestatud | Ajutiselt tõrkunud | Ootel/surnud | Koopiaid eluea jooksul | 30 päeva töökindlus |"
    echo "|---|---|---|---|---|---|"
    echo "| ${TOTAL_ACTIVE} | ${SUCCESS} | ${FAILED} | ${#DEAD[@]} | ${TOTALS_SNAPS} | ${rel30}% |"
    echo ""
    echo "_Juba värske (selle jooksu jaoks vahele jäetud): ${NOT_DUE} · veel ootel järgmistesse jooksudesse: ${UNPROCESSED}._"
    echo ""

    # Mermaid xychart-beta – ainult siis, kui ajalugu on vähemalt 2 jooksu.
    if (( ${#HISTORY_ROWS[@]} >= 2 )); then
      xlabels=(); bars=(); SEEN_LABEL=()
      for h in "${HISTORY_ROWS[@]}"; do
        IFS=$'\t' read -r iso _ _ _ _ pct _ <<< "${h}"
        base=$(TZ=Europe/Tallinn date -d "${iso}" +"%d.%m %Hh" 2>/dev/null)
        [[ -z "$base" ]] && continue
        cnt="${SEEN_LABEL[$base]:-0}"
        if (( cnt > 0 )); then
          label="${base}·$((cnt+1))"
        else
          label="${base}"
        fi
        SEEN_LABEL["$base"]=$((cnt+1))
        xlabels+=("$label")
        [[ "$pct" =~ ^[0-9]+$ ]] || pct=0
        bars+=("$pct")
      done
      if (( ${#xlabels[@]} > 14 )); then
        xlabels=( "${xlabels[@]:${#xlabels[@]}-14}" )
        bars=( "${bars[@]:${#bars[@]}-14}" )
      fi
      if (( ${#xlabels[@]} >= 2 )); then
        xstr=""; bstr=""
        for ((j=0; j<${#xlabels[@]}; j++)); do
          [[ -n "$xstr" ]] && xstr+=", "
          xstr+="${xlabels[$j]}"
        done
        for ((j=0; j<${#bars[@]}; j++)); do
          [[ -n "$bstr" ]] && bstr+=", "
          bstr+="${bars[$j]}"
        done
        echo '```mermaid'
        echo 'xychart-beta'
        echo '    title "Õnnestumise % viimased kontrollid"'
        echo "    x-axis [$xstr]"
        echo '    y-axis "Õnnestumine %" 0 --> 100'
        echo "    bar [$bstr]"
        echo '```'
        echo ""
      fi
    else
      echo "_Trendigraafik ilmub pärast 2. kontrolli – seni koguneb arhiivi ajalugu._"
      echo ""
    fi
  } > "${tmp}"

  # ---------- 7. Kogu arhiiv valdkondade kaupa ----------
  {
    echo "## Kogu arhiiv valdkondade kaupa"
    echo ""
    echo "Iga lehe kohta on kolm linki: **Ava koopia** (täpne salvestatud versioon), **Võrdle muudatusi** (näitab, kuidas leht ajas muutus) ja **Ajalugu** (kõik salvestatud hetked). Veerg **Õnnestumine** näitab lehe ajaloolist õnnestumise määra: mitu protsenti selle lehe arhiveerimiskatsetest on õnnestunud (sulgudes õnnestunud/katsed)."
    echo ""
  } >> "${tmp}"

  # Deterministlik esitus: URL-id faili ilmumise järjekorras; lisaks taastatud
  # linke, mis jooksus DEAD-ist tagasi kanti (neid pole ORDERED_URLS-is).
  render_urls=("${ORDERED_URLS[@]}")
  for u in "${ORDERED_URLS[@]}"; do SEEN_ORDER["$u"]=1; done
  for u in "${!ACTIVE_URLS[@]}"; do
    [[ -n "${SEEN_ORDER[$u]:-}" ]] && continue
    render_urls+=("$u")
  done

  # Põhikategooriad: CATEGORY_ORDER tähtsuse järjekorras ees, ülejäänud
  # (nt "Kogukonna lisatud lehed") ilmumisjärjekorras lõppu.
  CAT_LIST=()
  CAT_SEEN=()
  PRESENT_CAT=()
  _present_cat_list=()
  for u in "${render_urls[@]}"; do
    cat="${URL_CATEGORY[$u]:-Muu}"
    [[ -n "${PRESENT_CAT[$cat]:-}" ]] && continue
    PRESENT_CAT["$cat"]=1
    _present_cat_list+=("$cat")
  done
  readarray -t _cat_order <<< "${CATEGORY_ORDER}"
  for cat in "${_cat_order[@]}"; do
    [[ -n "${cat}" ]] || continue
    [[ -n "${PRESENT_CAT[$cat]:-}" ]] || continue
    CAT_LIST+=("$cat")
    CAT_SEEN["$cat"]=1
  done
  for cat in "${_present_cat_list[@]}"; do
    [[ -n "${CAT_SEEN[$cat]:-}" ]] && continue
    CAT_LIST+=("$cat")
  done

  for cat in "${CAT_LIST[@]}"; do
    url_list=(); total=0; fresh_cnt=0
    PRESENT_GROUP=()
    SUBCAT_COHORT=()
    _present_group_list=()
    empty_group_seen=0
    for u in "${render_urls[@]}"; do
      [[ "${URL_CATEGORY[$u]:-Muu}" == "$cat" ]] || continue
      url_list+=("$u")
      total=$((total+1))
      is_fresh "${u}" && fresh_cnt=$((fresh_cnt+1))
      g="${URL_GROUP[$u]:-}"
      if [[ -z "$g" ]]; then
        # URL-il puudub alarühm – see kuulub otse kategooriasse.
        if (( empty_group_seen == 0 )); then
          empty_group_seen=1
          _present_group_list+=("")
        fi
      elif [[ -z "${PRESENT_GROUP[$g]:-}" ]]; then
        PRESENT_GROUP["$g"]=1
        _present_group_list+=("$g")
        SUBCAT_COHORT["$g"]="${URL_COHORT[$u]:-}"
      fi
    done

    # --- Koondgrupi kaart: SUBCAT_COHORT[alakategooria]=koondgrupp ---
    # Koondgrupp tuleb master.txt '# === X ===' pealkirjast (URL_COHORT).
    # Alakategooria, millel koondgruppi pole, paigutatakse "Muud allikad".
    GROUP_ORDER=(); _cohort_seen=()
    for g in "${_present_group_list[@]}"; do
      [[ -n "$g" ]] || continue
      coh="${SUBCAT_COHORT[$g]:-}"
      [[ -z "$coh" ]] && coh="Muud allikad"
      SUBCAT_COHORT["$g"]="${coh}"
      if [[ -z "${_cohort_seen[$coh]:-}" ]]; then
        _cohort_seen["$coh"]=1
        GROUP_ORDER+=("$coh")
      fi
    done
    # Tühi grupp (ilma alarühmata URL-id) läheb samuti "Muud allikad".
    if (( empty_group_seen == 1 )) && [[ -z "${_cohort_seen[Muud allikad]:-}" ]]; then
      GROUP_ORDER+=("Muud allikad")
    fi

    {
      echo "<details><summary><b>$(md_text "${cat}")</b> — 🟢 ${fresh_cnt} / ${total} värskendatud</summary>"
      echo ""
      echo "<dl>"
      echo "<dd>"
      echo ""
    } >> "${tmp}"

    for grp in "${GROUP_ORDER[@]}"; do
      # Kogu grupi alakategooriad (faili ilmumisjärjekorras).
      grp_subcats=()
      for g in "${_present_group_list[@]}"; do
        if [[ -z "$g" ]]; then
          [[ "${grp}" == "Muud allikad" ]] && grp_subcats+=("")
          continue
        fi
        # PPA allüksused pesastatakse ülemarühma alla – ei ole iseseisvad.
        [[ -n "${GROUP_PARENT[$g]:-}" ]] && continue
        [[ "${SUBCAT_COHORT[$g]:-Muud allikad}" == "${grp}" ]] || continue
        grp_subcats+=("$g")
      done

      # Ära kuva tühje koondgruppe.
      (( ${#grp_subcats[@]} > 0 )) || continue

      # Loendurid grupi kohta.
      grp_total=0; grp_fresh=0
      for u in "${url_list[@]}"; do
        ug="${URL_GROUP[$u]:-}"
        if [[ -z "$ug" ]]; then
          [[ "${grp}" == "Muud allikad" ]] || continue
        else
          [[ "${SUBCAT_COHORT[$ug]:-Muud allikad}" == "${grp}" ]] || continue
        fi
        grp_total=$((grp_total+1))
        is_fresh "${u}" && grp_fresh=$((grp_fresh+1))
      done

      {
        echo "<details><summary><b>$(md_text "${grp}")</b> — 🟢 ${grp_fresh} / ${grp_total} värskendatud</summary>"
        echo ""
      } >> "${tmp}"

      for g in "${grp_subcats[@]}"; do
        if [[ -n "$g" ]]; then
          echo "#### $(md_text "$g")" >> "${tmp}"
          echo "" >> "${tmp}"
        fi
        echo "| Olek | Nimetus | Ajatempel (Eesti) | Õnnestumine | Lingid |" >> "${tmp}"
        echo "|---|---|---|---|---|" >> "${tmp}"
        for u in "${url_list[@]}"; do
          [[ "${URL_GROUP[$u]:-}" == "$g" ]] || continue
          render_link_row "$u" >> "${tmp}"
        done
        echo "" >> "${tmp}"

        # PPA allüksused pesastatult selle alakategooria alla (##### tasemel).
        # Järjekord tähestikuline (LC_ALL=C), et kordunud nimedega allüksused
        # (Operatiivbüroo, Piirivalvebüroo, Teabebüroo jt) oleksid prefektuuride
        # kaupa üheselt sorteeritavad.
        if [[ -n "$g" ]]; then
          children_sorted=()
          for child in "${_present_group_list[@]}"; do
            [[ -n "${child}" ]] || continue
            [[ "${GROUP_PARENT[$child]:-}" == "$g" ]] || continue
            children_sorted+=("${child}")
          done
          if (( ${#children_sorted[@]} > 1 )); then
            mapfile -t children_sorted < <(printf '%s\n' "${children_sorted[@]}" | LC_ALL=C sort)
          fi
          for child in "${children_sorted[@]}"; do
            echo "##### $(md_text "$child")" >> "${tmp}"
            echo "" >> "${tmp}"
            echo "| Olek | Nimetus | Ajatempel (Eesti) | Õnnestumine | Lingid |" >> "${tmp}"
            echo "|---|---|---|---|---|" >> "${tmp}"
            for u in "${url_list[@]}"; do
              [[ "${URL_GROUP[$u]:-}" == "$child" ]] || continue
              render_link_row "$u" >> "${tmp}"
            done
            echo "" >> "${tmp}"
          done
        fi
      done

      {
        echo "</details>"
        echo ""
      } >> "${tmp}"
    done

    {
      echo "</dd>"
      echo "</dl>"
      echo ""
      echo "</details>"
      echo ""
    } >> "${tmp}"
  done

  # ---------- 8. Lisavaated uurimistööks ----------
  {
    echo "## Lisavaated uurimistööks"
    echo ""
    echo "<details><summary><b>↪️ Ümbersuunatud ja kolinud aadressid</b></summary>"
    echo ""
    echo "| Leht | Algne aadress | Lõplik aadress |"
    echo "|---|---|---|"
  } >> "${tmp}"
  redir=0
  for u in $(printf '%s\n' "${!ACTIVE_URLS[@]}" | LC_ALL=C sort); do
    final="$u"
    if [[ -n "${RUN_OK[$u]:-}" ]]; then
      final="${RUN_OK[$u]#*$'\t'}"; [[ -z "$final" ]] && final="$u"
    elif [[ -n "${LAST_OK[$u]:-}" ]]; then
      rec="${LAST_OK[$u]}"; rest="${rec#*$'\t'}"; rest="${rest#*$'\t'}"; final="${rest}"; [[ -z "$final" ]] && final="$u"
    fi
    [[ "${final}" != "${u}" ]] || continue
    name="${URL_LABEL[$u]:-$(default_label "$u")}"
    echo "| **$(md_text "$name")** | $(md_text "$u") | $(md_text "$final") |" >> "${tmp}"
    redir=$((redir+1))
  done
  if (( redir == 0 )); then echo "| – | – | – |" >> "${tmp}"; fi
  {
    echo ""
    echo "</details>"
    echo ""
    echo "<details><summary><b>⏸️ Ajutiselt peatatud (mitte-töötavad) lehed</b></summary>"
    echo ""
    echo "| Leht | Taaskontrolli kuupäev (Eesti) | Ajalugu |"
    echo "|---|---|---|"
  } >> "${tmp}"
  paused=0
  for u in $(printf '%s\n' "${!DEAD[@]}" | LC_ALL=C sort); do
    dead_ts="${DEAD[$u]}"
    retry_unix=$((dead_ts + DEAD_RETRY_AFTER))
    retry_eet=$(ee_time "$retry_unix")
    name="${URL_LABEL[$u]:-$(default_label "$u")}"
    echo "| **$(md_text "$name")** ($(ext_link "$(default_label "$u")")) | ${retry_eet} | [Ajalugu](https://web.archive.org/web/*/$(md_url "$u")) |" >> "${tmp}"
    paused=$((paused+1))
  done
  if (( paused == 0 )); then echo "| – | – | – |" >> "${tmp}"; fi
  {
    echo ""
    echo "</details>"
    echo ""
  } >> "${tmp}"

  # ---------- 9. Kuidas arhiivi kasutada ja artiklis viidata ----------
  {
    echo "## Kuidas arhiivi kasutada ja artiklis viidata"
    echo ""
    echo "<details><summary><b>Juhend ajakirjanikele ja uurijatele</b></summary>"
    echo ""
    echo "- **Võrdle muudatusi:** ava lehe juurest link *Võrdle muudatusi*, et näha, millal ja kuidas lehe sisu muutus – kasulik kustutatud teadete või kontaktandmete tuvastamiseks."
    echo "- **Laadi alla Excel:** ava *Kiirtööriistade* tabelis 📊 link, et saada kõik jälgitavad lehed ja nende viimased koopiad ühes tabelis (Excel avab faili UTF-8 kodeeringus)."
    echo "- **Viita korrektselt:** viita alati konkreetsele salvestatud koopiale koos ajatempliga, nt:"
    echo ""
    # shellcheck disable=SC1111  # tahtlikud eesti jutumärgid genereeritud aruandes
    echo "  > „Leht nii, nagu see oli 07.12.2026 kell 06:38 EET: https://web.archive.org/web/20261207063800/https://www.riigikohus.ee/et/kontaktid (Internet Archive, kontrollitud 07.12.2026).“"
    echo ""
    echo "- **Soovita uus leht:** täida *Kiirtööriistade* tabelis ➕ veebivorm – tehnilisi oskusi ega Gitit pole vaja."
    echo "- **Põhjalik käsiraamat:** ava [Wiki käsiraamat](https://github.com/${REPO}/wiki) samm-sammuliste töövoogude, valmis viitemallide ja metoodika kirjelduse jaoks."
    echo "- **Tõendusmaterjal:** Wayback Machine'i ajatembeldatud koopia on muutumatu ja sobib teabenõuetele, artiklitele ja uurimustööle lisamiseks."
    echo ""
    echo "</details>"
    echo ""
  } >> "${tmp}"

  # ---------- 10. Tehniline info ja arendajatele ----------
  {
    echo "## ⚙️ Tehniline info ja arendajatele"
    echo ""
    echo "<details><summary><b>Jooksu üksikasjad ja seadistus</b></summary>"
    echo ""
    echo "| Olek | Väärtus |"
    echo "|---|---|"
    echo "| Jooksu olek | ${RUN_STATUS} |"
    echo "| Kestus | ${DUR_SEC}s (${DUR_SEC} / ${MAX_RUNTIME}s ehk ~$(( DUR_SEC * 100 / MAX_RUNTIME ))% 5 h eelarvest) |"
    if (( PROCESSED > 0 )); then
      echo "| Keskmine kiirus | ~$(( DUR_SEC / PROCESSED ))s lehe kohta |"
    fi
    echo "| Hinnanguline mahutavus | ~$(( MAX_RUNTIME / (DELAY + 10) )) URL-i jooksu kohta (DELAY ${DELAY}s + ~10s/leht) |"
    echo "| Autentimine | ${auth_label} |"
    if [[ -n "${GITHUB_RUN_ID:-}" ]]; then
      echo "| Jooksu logi | [Vaata GitHub Actions'i logi](https://github.com/${REPO}/actions/runs/${GITHUB_RUN_ID}) |"
    fi
    if [[ -n "${GITHUB_SHA:-}" ]]; then
      echo "| Versioon | [\`${GITHUB_SHA:0:7}\`](https://github.com/${REPO}/commit/${GITHUB_SHA}) |"
    fi
    echo "| Masinloetav seis | [exports/status.json](${RAW_EXPORTS}/status.json) |"
    echo "| Linkide failid | ${FILES} |"
    echo "| Ajakava | $(schedule_hours_text), Eestis $(schedule_hours_text_eet) |"
    echo "| Töötlemisjärjekord | vanim-enne + juhuslik nihe; viimased: ${PRIORITY_LAST_CATEGORIES} |"
    echo "| Viivitus (DELAY) | ${DELAY}s |"
    echo "| Ajaeelarve (MAX_RUNTIME) | ${MAX_RUNTIME}s |"
    echo "| Kaitselüliti | ${CIRCUIT_BREAKER_LIMIT} järjestikust taristuviga |"
    echo "| Väljakommenteerimise piir | ${MAX_FAILURES} kordset ebaõnnestumist |"
    echo "| Taastamiskatse | ≥ ${DEAD_RETRY_AFTER}s vanus, ${DEAD_RETRY_PROB}% tõenäosus jooksus |"
    echo ""
    echo "**Kuu statistika (viimased 12 kuud):**"
    echo ""
    echo "| Kuu | Jookse | Snapshotte | Keskmine õnnestumine % | Kestus kokku (s) |"
    echo "|---|---|---|---|---|"
  } >> "${tmp}"
  mcount=0
  for key in $(printf '%s\n' "${!MONTHLY[@]}" | LC_ALL=C sort | tail -n 12); do
    IFS=$'\t' read -r runs snaps sum_pct sum_dur <<< "${MONTHLY[$key]}"
    [[ "$runs" =~ ^[0-9]+$ ]] || runs=0
    [[ "$snaps" =~ ^[0-9]+$ ]] || snaps=0
    [[ "$sum_pct" =~ ^[0-9]+$ ]] || sum_pct=0
    [[ "$sum_dur" =~ ^[0-9]+$ ]] || sum_dur=0
    avg_pct=0; (( runs > 0 )) && avg_pct=$(( sum_pct / runs ))
    echo "| ${key} | ${runs} | ${snaps} | ${avg_pct}% | ${sum_dur} |" >> "${tmp}"
    mcount=$((mcount+1))
  done
  if (( mcount == 0 )); then echo "| – | – | – | – | – |" >> "${tmp}"; fi
  {
    echo ""
    echo "</details>"
    echo ""
  } >> "${tmp}"

  # ---------- 11. Jaluse legend ----------
  {
    echo "<sub>🟢 värskelt salvestatud · 🟡 eelmine kehtiv koopia · ⏳ järjekorras · 🔴 ajutine tõrge · ↪️ leht on ümber suunatud · Õnnestumine = õnnestunud arhiveerimiskatsed / katsed (%). Kõik koopiad on tasuta ja avalikult kättesaadavad Internet Archive'i Wayback Machine'is.</sub>"
    echo ""
    echo "---"
    echo "_Aruanne genereeritakse automaatselt iga jooksu järel (GitHub Actions, $(schedule_hours_text) ehk $(schedule_hours_text_eet)). Viimane jooks: ${last_eet} (${ISO_NOW} UTC)._"
  } >> "${tmp}"

  mv "${tmp}" "${STATUS_FILE}"
}

# -----------------------------------------------------------------------------
# Surnud linkide taastamiskatse
# -----------------------------------------------------------------------------
retry_dead_links() {
  local now url ts tried=0 skipped=0 rc f handled reason
  (( ${#DEAD[@]} > 0 )) || return 0
  now=$(date -u +%s)

  echo ""
  echo "---------- Surnud linkide taastamiskatse ----------"

  for url in "${!DEAD[@]}"; do
    if (( STOP_REQUESTED == 1 )); then
      RUN_STATUS="Katkestatud – signaal"
      break
    fi
    if (( SECONDS >= MAX_RUNTIME )); then
      RUN_STATUS="Osaline – ajapiirang"
      break
    fi
    if (( CIRCUIT_FAILURES >= CIRCUIT_BREAKER_LIMIT )); then
      RUN_STATUS="Katkestatud – kaitselüliti"
      add_event "CIRCUIT_BREAKER" "-" "-" "kaitselüliti seiskas taastamiskatse (${CIRCUIT_FAILURES} järjestikust taristuviga)"
      break
    fi

    # URL on juba aktiivne (käsitsi taastatud) -> eemalda DEAD-ist.
    if [[ -n "${ACTIVE_URLS[$url]:-}" ]]; then
      echo "    ${url}: juba aktiivne – eemaldan DEAD-ist."
      unset "DEAD[$url]"
      continue
    fi

    # URL-i ei leidu enam üheski failis (ka kommentaarina mitte) -> eemalda.
    if ! url_is_present "${url}"; then
      echo "    ${url}: ei leidu enam üheski failis – eemaldan DEAD-ist."
      unset "DEAD[$url]"
      continue
    fi

    ts="${DEAD[$url]:-0}"
    (( now - ts >= DEAD_RETRY_AFTER )) || continue

    # Juhuslik värav – hetk, millal linki uuesti proovitakse, pole ette teada.
    if (( RANDOM % 100 >= DEAD_RETRY_PROB )); then
      skipped=$((skipped + 1))
      continue
    fi

    if (( tried >= MAX_DEAD_RETRIES_PER_RUN )); then
      echo "    (MAX_DEAD_RETRIES_PER_RUN=${MAX_DEAD_RETRIES_PER_RUN} täis – ülejäänud jäetakse vahele.)"
      break
    fi
    tried=$((tried + 1))

    echo "Proovin uuesti: ${url}"
    archive_url "${url}"
    rc=$?

    if (( rc == 0 )); then
      # Taasta link failis AINULT siis, kui arhiveerimine õnnestus.
      handled=0
      for f in "${FILES_ARR[@]}"; do
        [[ -f "${f}" ]] || continue
        if uncomment_url "${f}" "${url}"; then
          echo "    TAAS: link töötab taas – taastatud failis ${f}."
          handled=1
          break
        fi
      done
      if (( handled == 1 )); then
        RECOVERED=$((RECOVERED + 1))
        unset "FAILCOUNT[$url]"
        LAST_OK["${url}"]="$(date -u +%s)"$'\t'"${G_TS:-}"$'\t'"${G_FINAL:-${url}}"
        unset "DEAD[$url]"
        # Taastatud link on nüüd taas aktiivne – kanna aktiivsete hulka, et
        # lõpp-puhastus ei kustutaks selle LAST_OK kirjet.
        ACTIVE_URLS["${url}"]="${f}"
        R_RETRIES+=("${url}"$'\t'"taastatud")
        add_event "RECOVERED" "${f}" "${url}" "link töötab taas – taastatud automaatselt"
      else
        DEAD["${url}"]=$((now))
        R_RETRIES+=("${url}"$'\t'"taastatud, kuid failis ei leitud kommentaari")
      fi
    else
      reason=$(clean_err "${G_ERR:-teadmata põhjus}")
      echo "    Link endiselt ei tööta (${reason})."
      if (( G_COUNT == 0 )); then
        echo "    Taristuviga – ajatemplit ei nihutata."
      else
        DEAD["${url}"]=$((now))
        STILL_DEAD=$((STILL_DEAD + 1))
      fi
      R_RETRIES+=("${url}"$'\t'"ei tööta: ${reason}")
    fi

    smart_sleep "${DELAY}"
  done

  echo "Taastatud: ${RECOVERED} | endiselt surnud: ${STILL_DEAD} | juhuslikult vahele jäetud: ${skipped} | proovitud: ${tried}"
}

# -----------------------------------------------------------------------------
# Põhiprotsess
# -----------------------------------------------------------------------------
FOUND_ANY=0
echo "Linkide failid: ${FILES}"
echo "Seaded: DELAY=${DELAY}s, MAX_RETRIES=${MAX_RETRIES}, BACKOFF_BASE=${BACKOFF_BASE}s, BACKOFF_MAX=${BACKOFF_MAX}s"
echo "        CURL_TIMEOUT=${CURL_TIMEOUT}s, STATUS_POLL_INTERVAL=${STATUS_POLL_INTERVAL}s, STATUS_MAX_WAIT=${STATUS_MAX_WAIT}s"
echo "        MAX_FAILURES=${MAX_FAILURES}, MAX_RUNTIME=${MAX_RUNTIME}s, CIRCUIT_BREAKER_LIMIT=${CIRCUIT_BREAKER_LIMIT}"
if (( AUTH == 1 )); then
  echo "Autentimine: JAH"
else
  echo "Autentimine: EI (anonüümne – võib tabada rate-limit'i)"
fi
if (( DRY_RUN == 1 )); then
  echo "DRY_RUN: JAH (curl ja failimuudatused keelatud)"
fi
echo "-------------------------------------------"

# Laadi eelmiste jooksude olek (URL -> järjestikuste ebaõnnestumiste arv).
if [[ -f "${STATE_FILE}" ]]; then
  while IFS=$'\t' read -r u n; do
    u="${u%$'\r'}"
    n="${n%$'\r'}"
    [[ -z "${u}" || "${u}" == \#* ]] && continue
    [[ "${n}" =~ ^[0-9]+$ ]] || n=1
    FAILCOUNT["${u}"]=$((10#$n))
  done < "${STATE_FILE}"
fi

# Laadi välja kommenteeritud (surnud) linkide olek.
if [[ -f "${DEAD_FILE}" ]]; then
  while IFS=$'\t' read -r u ts; do
    u="${u%$'\r'}"
    ts="${ts%$'\r'}"
    [[ -z "${u}" || "${u}" == \#* ]] && continue
    [[ "${ts}" =~ ^[0-9]+$ ]] || ts=$(date -u +%s)
    DEAD["${u}"]=$((10#$ts))
  done < "${DEAD_FILE}"
fi

# Laadi viimase eduka snapshoti olek (state/archive-last.tsv).
# NB! Kasutatakse tervet rida + parameetrilaiendust (mitte IFS=$'\t' read), et
# tühjad wayback_ts / final_url väljad säiliksid.
if [[ -f "${LAST_FILE}" ]]; then
  while IFS= read -r line; do
    line="${line%$'\r'}"
    [[ -z "${line}" || "${line}" == \#* ]] && continue
    u="${line%%$'\t'*}"
    [[ -z "${u}" ]] && continue
    rest="${line#*$'\t'}"
    unix="${rest%%$'\t'*}"
    rest2="${rest#*$'\t'}"
    wayback="${rest2%%$'\t'*}"
    final="${rest2#*$'\t'}"
    [[ "${unix}" =~ ^[0-9]+$ ]] || unix=0
    LAST_OK["${u}"]="${unix}"$'\t'"${wayback}"$'\t'"${final}"
  done < "${LAST_FILE}"
fi

# Laadi lehe kaupa õnnestumise arvestus (state/archive-url-stats.tsv).
if [[ -f "${URL_STATS_FILE}" ]]; then
  while IFS=$'\t' read -r u attempts successes; do
    u="${u%$'\r'}"
    attempts="${attempts%$'\r'}"; successes="${successes%$'\r'}"
    [[ -z "${u}" || "${u}" == \#* ]] && continue
    [[ "${attempts}" =~ ^[0-9]+$ ]] || attempts=0
    [[ "${successes}" =~ ^[0-9]+$ ]] || successes=0
    URL_STATS["${u}"]=$((10#$attempts))$'\t'$((10#$successes))
  done < "${URL_STATS_FILE}"
fi

# Laadi sündmuste logi (uusimad eespool).
if [[ -f "${EVENTS_FILE}" ]]; then
  while IFS= read -r line; do
    line="${line%$'\r'}"
    [[ -z "${line}" || "${line}" == \#* ]] && continue
    EVENTS+=("${line}")
  done < "${EVENTS_FILE}"
fi

# Laadi jooksu ajalugu (kronoloogiline).
if [[ -f "${HISTORY_FILE}" ]]; then
  while IFS= read -r line; do
    line="${line%$'\r'}"
    [[ -z "${line}" || "${line}" == \#* ]] && continue
    HISTORY_ROWS+=("${line}")
  done < "${HISTORY_FILE}"
fi

# Laadi kuu statistika.
if [[ -f "${MONTHLY_FILE}" ]]; then
  while IFS=$'\t' read -r k v; do
    k="${k%$'\r'}"; v="${v%$'\r'}"
    [[ -z "${k}" || "${k}" == \#* ]] && continue
    MONTHLY["${k}"]="${v}"
  done < "${MONTHLY_FILE}"
fi

# Laadi eluea loendurid.
if [[ -f "${TOTALS_FILE}" ]]; then
  TOTALS_FIRST=$(jq -r '.first_run_utc // empty' "${TOTALS_FILE}" 2>/dev/null || true)
  TOTALS_RUNS=$(jq -r '.total_runs // 0' "${TOTALS_FILE}" 2>/dev/null || true)
  TOTALS_SNAPS=$(jq -r '.total_snapshots // 0' "${TOTALS_FILE}" 2>/dev/null || true)
  TOTALS_STREAK=$(jq -r '.healthy_streak // 0' "${TOTALS_FILE}" 2>/dev/null || true)
fi
[[ "${TOTALS_RUNS}" =~ ^[0-9]+$ ]] || TOTALS_RUNS=0
[[ "${TOTALS_SNAPS}" =~ ^[0-9]+$ ]] || TOTALS_SNAPS=0
[[ "${TOTALS_STREAK}" =~ ^[0-9]+$ ]] || TOTALS_STREAK=0

# Kogu URL-id (valideerib ja deduplikeerib mälus; loeb kategooriad + nimetused).
echo "Loeb nimekirjad..."
for f in "${FILES_ARR[@]}"; do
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

build_queue
TOTAL_URLS=${#ENTRIES[@]}
TOTAL_ACTIVE=${#ACTIVE_URLS[@]}
echo "Kokku ${TOTAL_URLS} URL-i ootel (${NOT_DUE} juba värske; vanim-enne järjekorras; viimased: ${PRIORITY_LAST_CATEGORIES})."
echo "-------------------------------------------"

# Aruanderežiim (REPORT_ONLY=1): taasesita aruanne olemasolevast olekust ilma
# võrgupäringuteta. RUN_OK külvatakse seemnefailist, et "värskendatud" loendurid
# ja 🟢/🟡 ikoonid kajastaksid viimast tegelikku jooksu. Põhitsükkel ja selle
# kõrvaltoimed (automaatne väljakommenteerimine, surnud linkide taastamine,
# oleku koristus) jäetakse vahele.
if (( REPORT_ONLY == 1 )); then
  if [[ -n "${RUN_OK_SEED_FILE:-}" && -f "${RUN_OK_SEED_FILE}" ]]; then
    while IFS=$'\t' read -r _rsu _rsts _rsfin; do
      _rsu="${_rsu%$'\r'}"; _rsts="${_rsts%$'\r'}"; _rsfin="${_rsfin%$'\r'}"
      [[ -z "${_rsu}" || "${_rsu}" == \#* ]] && continue
      RUN_OK["${_rsu}"]="${_rsts}"$'\t'"${_rsfin}"
    done < "${RUN_OK_SEED_FILE}"
    SUCCESS=${#RUN_OK[@]}
  fi
  RUN_STATUS="Aruanne (REPORT_ONLY)"
fi

if (( REPORT_ONLY == 0 )); then
RUN_STATUS="Täielik"
next_idx=0
last_submit=0
i=0

# Paralleelne arhiveerimine: libisev aken lendu jäänud SPN2 töödega.
# Esita uus URL iga DELAY järel (rate-limit austatud), hoia korraga kuni
# PARALLEL tööd lennus ning polli neid mittelblokeerivalt, kuni valmivad.
declare -a POOL_ID=() POOL_URL=() POOL_FILE=() POOL_DEADLINE=()

while :; do
  if (( STOP_REQUESTED == 1 )); then
    RUN_STATUS="Katkestatud – signaal"
    break
  fi
  if (( SECONDS >= MAX_RUNTIME )); then
    RUN_STATUS="Osaline – ajapiirang"
    break
  fi
  if (( CIRCUIT_FAILURES >= CIRCUIT_BREAKER_LIMIT )); then
    RUN_STATUS="Katkestatud – kaitselüliti"
    add_event "CIRCUIT_BREAKER" "-" "-" "kaitselüliti seiskas jooksu (${CIRCUIT_FAILURES} järjestikust taristuviga)"
    break
  fi

  # --- Esitamisfaas: täida aken (DELAY esituste vahel) ---
  while (( ${#POOL_ID[@]} < PARALLEL )) && (( next_idx < TOTAL_URLS )); do
    if (( last_submit > 0 && SECONDS - last_submit < DELAY )); then
      break
    fi
    entry="${ENTRIES[$next_idx]}"
    file="${entry%%$'\t'*}"
    url="${entry#*$'\t'}"
    next_idx=$((next_idx + 1))
    last_submit=$SECONDS

    submit_capture "${url}"
    rc=$?

    if (( rc == 0 )) && [[ -n "${G_JOB_ID}" ]]; then
      POOL_ID+=("${G_JOB_ID}")
      POOL_URL+=("${url}")
      POOL_FILE+=("${file}")
      POOL_DEADLINE+=("$(( SECONDS + STATUS_MAX_WAIT ))")
    else
      record_result "${url}" "${file}" "${rc}"
    fi

    if (( DRY_RUN == 0 )); then
      smart_sleep "${DELAY}"
    fi
  done

  # --- Pollimisfaas: üks mittelblokeeriv ring üle lendu jäänud tööde ---
  if (( ${#POOL_ID[@]} > 0 )); then
    _new_id=(); _new_url=(); _new_file=(); _new_deadline=()
    for idx in "${!POOL_ID[@]}"; do
      jid="${POOL_ID[$idx]}"
      url="${POOL_URL[$idx]}"
      file="${POOL_FILE[$idx]}"
      deadline="${POOL_DEADLINE[$idx]}"

      poll_capture_once "${jid}" "${url}"
      rc=$?

      if (( rc == 3 )); then
        if (( SECONDS >= deadline )); then
          G_ERR="Olek endiselt 'pending' (${STATUS_MAX_WAIT}s)"
          G_COUNT=0
          record_result "${url}" "${file}" 3
        else
          _new_id+=("${jid}")
          _new_url+=("${url}")
          _new_file+=("${file}")
          _new_deadline+=("${deadline}")
        fi
      else
        record_result "${url}" "${file}" "${rc}"
      fi
    done
    POOL_ID=("${_new_id[@]}")
    POOL_URL=("${_new_url[@]}")
    POOL_FILE=("${_new_file[@]}")
    POOL_DEADLINE=("${_new_deadline[@]}")
  fi

  # --- Lõpp? ---
  if (( next_idx >= TOTAL_URLS && ${#POOL_ID[@]} == 0 )); then
    break
  fi

  # Väike paus, et mitte busy-loopida.
  smart_sleep 2
done

i=$next_idx
UNPROCESSED=$(( TOTAL_URLS - i ))

# Taastamiskatse: proovi üks kord uuesti URL-e, mis ebaõnnestusid AJUTISEL
# põhjusel (taristuviga, rate-limit, pending-timeout) – aga MITTE püsivate
# linkivigade ega blokeeringute (robots/blocked-url) tõttu.
if (( ${#RETRY_ONCE[@]} > 0 )); then
  echo ""
  echo "---------- Taastamiskatse (ajutised tõrked) ----------"
  for url in "${RETRY_ONCE[@]}"; do
    if (( STOP_REQUESTED == 1 )) || (( SECONDS >= MAX_RUNTIME )); then
      break
    fi
    [[ -n "${ACTIVE_URLS[$url]:-}" ]] || continue
    file="${ACTIVE_URLS[$url]}"
    unset "FAIL_SET[$url]" "QUEUE_SET[$url]"
    echo "==> Taastamine: ${url}"
    archive_url "${url}"
    rc=$?
    record_result "${url}" "${file}" "${rc}"
    if (( DRY_RUN == 0 )); then
      smart_sleep "${DELAY}"
    fi
  done
fi

# Rakenda automaatsed väljakommenteerimised (kõik failid, ilma break-ita).
if (( ${#COMMENT_OUT[@]} > 0 )); then
  echo ""
  echo "---------- Automaatne korrastus ----------"
  for url in "${COMMENT_OUT[@]}"; do
    if (( DRY_RUN == 1 )); then
      echo "DRY_RUN: kommenteeriksin välja ${url} (vahele jäetud)."
      continue
    fi
    handled=0
    for f in "${FILES_ARR[@]}"; do
      [[ -f "${f}" ]] || continue
      if comment_out_url "${f}" "${url}"; then
        echo "Kommenteerisin välja: ${url} (failis ${f})"
        handled=1
        add_event "COMMENTED_OUT" "${f}" "${url}" "korduv tõrge – link peatati automaatselt (${MAX_FAILURES}×)"
      fi
    done
    (( handled )) || echo "HOIATUS: ei leidnud ${url} ühestki failist." >&2
    # Link on nüüd peatatud – eemalda aktiivsete hulgast, et surnud linkide
    # taastamiskatse ei tõlgendaks seda valesti "juba aktiivsena".
    unset "ACTIVE_URLS[$url]"
  done
fi

# Proovi tähtaja ületanud surnud linke uuesti.
if (( DRY_RUN == 1 )); then
  echo "DRY_RUN: surnud linkide taastamiskatse vahele jäetud."
else
  retry_dead_links
fi

# Puhasta FAILCOUNT / LAST_OK kirjetest, mida enam ACTIVE_URLS-is pole.
for key in "${!FAILCOUNT[@]}"; do
  [[ -n "${ACTIVE_URLS[$key]:-}" ]] || unset "FAILCOUNT[$key]"
done
for key in "${!LAST_OK[@]}"; do
  # Säilita viimase eduka koopia kirje ka peatatud (DEAD) linkidele, et
  # STATUS.md saaks näidata nende viimast teadaolevat koopiat.
  if [[ -z "${ACTIVE_URLS[$key]:-}" && -z "${DEAD[$key]:-}" ]]; then
    unset "LAST_OK[$key]"
  fi
done
for key in "${!URL_STATS[@]}"; do
  # Õnnestumise arvestust hoitakse samamoodi ka peatatud (DEAD) linkidel.
  if [[ -z "${ACTIVE_URLS[$key]:-}" && -z "${DEAD[$key]:-}" ]]; then
    unset "URL_STATS[$key]"
  fi
done
fi   # REPORT_ONLY == 0

# -----------------------------------------------------------------------------
# Jooksu lõpp-mõõdikud, ajalugu, kuud, eluea loendurid ja autentimise taastumine
# -----------------------------------------------------------------------------
END_TS=$(date -u +%s)
DUR_SEC=$(( END_TS - START_TS ))
if (( REPORT_ONLY == 1 )); then
  # Aruanderežiimis on "kokku" kogu jälgitav hulk (mitte selle jooksu katsed).
  PROCESSED=${TOTAL_URLS:-$(( SUCCESS + FAILED + QUEUED ))}
else
  PROCESSED=$(( SUCCESS + FAILED + QUEUED ))
fi
PCT=0
if (( PROCESSED > 0 )); then
  PCT=$(( SUCCESS * 100 / PROCESSED ))
else
  # Midagi polnud töödelda (kõik täna juba värsked) – tõrkeid ka ei olnud,
  # seega on töökindlus 100%, mitte "0/0".
  PCT=100
fi
ISO_NOW=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

if (( REPORT_ONLY == 0 )); then
# AUTH_RECOVERED: autentimine töötab ja eelmine AUTH-sündmus oli AUTH_EXPIRED.
if (( AUTH == 1 && SUCCESS > 0 )); then
  if auth_state_has_expired; then
    add_event "AUTH_RECOVERED" "-" "-" "autentimine toimib taas"
  fi
fi

# Jooksu ajalugu (ringpuhver 30).
HISTORY_ROWS+=( "${ISO_NOW}"$'\t'"${RUN_STATUS}"$'\t'"${DUR_SEC}"$'\t'"${SUCCESS}"$'\t'"${PROCESSED}"$'\t'"${PCT}"$'\t'"${AUTH}" )
if (( ${#HISTORY_ROWS[@]} > 30 )); then
  HISTORY_ROWS=( "${HISTORY_ROWS[@]:${#HISTORY_ROWS[@]}-30}" )
fi

# Kuu statistika (ringpuhver 12 kuud).
month_key=$(date -u +"%Y-%m")
m_runs=0; m_snaps=0; m_pct=0; m_dur=0
if [[ -n "${MONTHLY[$month_key]:-}" ]]; then
  IFS=$'\t' read -r m_runs m_snaps m_pct m_dur <<< "${MONTHLY[$month_key]}"
  [[ "$m_runs" =~ ^[0-9]+$ ]] || m_runs=0
  [[ "$m_snaps" =~ ^[0-9]+$ ]] || m_snaps=0
  [[ "$m_pct" =~ ^[0-9]+$ ]] || m_pct=0
  [[ "$m_dur" =~ ^[0-9]+$ ]] || m_dur=0
fi
m_runs=$((m_runs + 1))
m_snaps=$((m_snaps + SUCCESS))
m_pct=$((m_pct + PCT))
m_dur=$((m_dur + DUR_SEC))
MONTHLY["${month_key}"]="${m_runs}"$'\t'"${m_snaps}"$'\t'"${m_pct}"$'\t'"${m_dur}"

# Eluea loendurid.
if [[ -z "${TOTALS_FIRST}" ]]; then
  TOTALS_FIRST="${ISO_NOW}"
fi
TOTALS_RUNS=$((TOTALS_RUNS + 1))
TOTALS_SNAPS=$((TOTALS_SNAPS + SUCCESS))
# Tervislik jooks = ei tõrkeid ega järjekorda jäänuid; töö puudumine
# (kõik täna juba värsked) loeb samuti tervislikuks, mitte veaks.
if (( FAILED == 0 && QUEUED == 0 )); then
  TOTALS_STREAK=$((TOTALS_STREAK + 1))
else
  TOTALS_STREAK=0
fi
fi   # REPORT_ONLY == 0

# Salvesta olekufailid ja aruanne.
if (( REPORT_ONLY == 1 )); then
  write_status
elif (( DRY_RUN == 1 && DRY_RUN_WRITE == 0 )); then
  echo "DRY_RUN: oleku-/aruandefailide kirjutamine vahele jäetud (DRY_RUN_WRITE=0)."
else
  write_state
  write_dead
  write_last
  write_url_stats
  write_events
  write_history
  write_monthly
  write_totals
  write_csv
  write_xml
  write_json
  write_status
fi

# Teavita IA võtmete olekust (töövoog loeb GITHUB_ENV-st).
if [[ -n "${GITHUB_ENV:-}" ]]; then
  if (( AUTH_EXPIRED == 1 )); then
    echo "IA_AUTH_EXPIRED=1" >> "${GITHUB_ENV}"
  elif (( AUTH == 1 && SUCCESS > 0 )); then
    echo "IA_AUTH_OK=1" >> "${GITHUB_ENV}"
  fi
fi

# Jooksu kokkuvõte GitHub Actions'i step-summary'sse.
if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  {
    echo "## Arhiveerimise kokkuvõte"
    echo ""
    echo "- Olek: ${RUN_STATUS}"
    echo "- Õnnestus: ${SUCCESS} · Ebaõnnestus: ${FAILED} · Järjekorras: ${QUEUED}"
    echo "- Taastatud: ${RECOVERED} · Endiselt surnud: ${STILL_DEAD} · Töötlemata: ${UNPROCESSED}"
    echo "- Juba värske (ei arhiveerita uuesti): ${NOT_DUE}"
    echo "- Vahele jäetud (vigane rida): ${SKIPPED}"
  } >> "${GITHUB_STEP_SUMMARY}"
fi

echo ""
echo "-------------------------------------------"
echo "Kokkuvõte: õnnestus ${SUCCESS}, ebaõnnestus ${FAILED}, järjekorras ${QUEUED},"
echo "           vahele jäetud ${SKIPPED}, töötlemata ${UNPROCESSED},"
echo "           juba värske ${NOT_DUE}."
echo "           automaatselt kommenteeritud ${#COMMENT_OUT[@]}."
echo "           surnud linke taastatud ${RECOVERED}, endiselt surnud ${STILL_DEAD}."
echo "Olek: ${RUN_STATUS}"
echo "Failid: ${STATE_FILE} | ${DEAD_FILE} | ${LAST_FILE} | ${STATUS_FILE}"
echo "Ekspordid: ${CSV_FILE} | ${XML_FILE} | ${JSON_FILE}"

# Tervisekontroll: jooks läheb punaseks AINULT siis, kui kogu aktiivne nimekiri
# vajas täna arhiveerimist ja ükski snapshot ei õnnestunud ega jäänud järjekorda
# – see viitab süsteemsele veale (nt Wayback täiesti maas). Kui aga ainult väike
# osa (eelmiste jooksude jäägid) ebaõnnestus ajutiselt, EI tohi kogu jooks
# punaseks minna: need lehed proovitakse järgmises jooksus uuesti ja STATUS.md
# kajastab tõrget niikuinii. (Jälgime seda, sest punane jooks pärsib ka
# schedule-watchdog'i taastamist ~6 tunniks.)
if (( TOTAL_URLS > 0 && SUCCESS == 0 && QUEUED == 0 && TOTAL_URLS == TOTAL_ACTIVE )); then
  echo "::error::Arhiveerimine ebaõnnestus täielikult: ${TOTAL_URLS} URL-i, 0 õnnestumist (olek: ${RUN_STATUS})." >&2
  exit 1
fi

exit 0
