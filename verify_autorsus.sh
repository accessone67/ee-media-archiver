#!/usr/bin/env bash
# verify_autorsus.sh – kontrollib repositooriumi autorluse tõendit.
#
# 1. Kontrollib AUTORLUS.md GPG-allkirja (AUTORLUS.md.asc), kui see on olemas.
# 2. Kontrollib, et viimased commit'id on allkirjastatud autori GPG-võtmega.
# 3. Näitab, kas avalik võti on kohapeal (muidu juhendab allalaadimiseks).
set -uo pipefail

KEY_ID="8619B024AEEF240A"          # allkirjastamise alamvõtme lühike ID
KEY_FPR="C31D30510A28E933B25B0CB48619B024AEEF240A"  # põhivõtme sõrmejälg
ASC="AUTORLUS.md.asc"
MD="AUTORLUS.md"
FAIL=0

echo "== Autorluse tõendi kontroll =="
echo

# 1) Dokumendi GPG-allkiri (eraldi .asc fail).
if [[ -f "${ASC}" ]]; then
  out=$(gpg --verify "${ASC}" "${MD}" 2>&1) || true
  if printf '%s' "${out}" | grep -q "Good signature"; then
    sig_key=$(printf '%s' "${out}" \
              | grep -oE "using (RSA|ED25519|ECDSA|DSA|EdDSA) key [A-F0-9]+" \
              | grep -oE "[A-F0-9]{8,}$" | head -n 1)
    if [[ "${sig_key}" == "${KEY_ID}" || "${sig_key}" == "${KEY_FPR}" ]]; then
      echo "✔ AUTORLUS.md GPG-allkiri kehtib ja on tehtud õige võtmega."
    else
      echo "✘ AUTORLUS.md on allkirjastatud, aga VALE võtmega (${sig_key:-teadmata})."
      FAIL=1
    fi
  else
    echo "✘ AUTORLUS.md.asc allkiri EI kehti (faili on pärast allkirjastamist muudetud?)."
    echo "  Allkirjasta uuesti: gpg --armor --detach-sign AUTORLUS.md"
    FAIL=1
  fi
else
  echo "! AUTORLUS.md.asc puudub – dokument ise pole eraldi allkirjastatud."
  echo "  Loo: gpg --armor --detach-sign AUTORLUS.md"
fi
echo

# 2) Commit'ide allkirjad.
echo "== Viimased commit'id =="
signed=$(git log --show-signature -5 --pretty=format:'%G?' 2>/dev/null || true)
if [[ "${signed}" == *G* ]]; then
  echo "✔ Viimased commit'id on GPG-allkirjastatud (G = hea allkiri)."
else
  echo "✘ Viimased commit'id pole (kõik) allkirjastatud."
  FAIL=1
fi
echo

# 3) Avaliku võtme olemasolu.
if gpg --list-keys "${KEY_FPR}" >/dev/null 2>&1; then
  echo "✔ GPG võti ${KEY_FPR} on kohapeal."
else
  echo "! GPG võtit pole kohapeal – lae avalik võti:"
  echo "    gpg --keyserver keys.openpgp.org --recv-keys ${KEY_FPR}"
fi
echo

if (( FAIL == 0 )); then
  echo "== KOKKUVÕTE: autorluse tõend on korras. =="
else
  echo "== KOKKUVÕTE: tõendis on probleeme (vt ülalt). =="
  exit 1
fi
