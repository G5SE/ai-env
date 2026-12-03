#!/usr/bin/env bash
# Lance une suite de tests. Si elle échoue, une seule annotation GitHub (visible sans ouvrir le journal) liste
# les vérifications en échec, puis les dernières lignes de la sortie.
set -u
sortie="$(mktemp)"
bash "$1" 2>&1 | tee "$sortie"
code=${PIPESTATUS[0]}
if [ "$code" -ne 0 ]; then
  texte="$( (grep -a -B2 -A3 "ÉCHEC " "$sortie"; echo "--- fin de la sortie ---"; tail -n 15 "$sortie") | cut -c1-400)"
  echo "::error title=$(basename "$1")::$(printf '%s\n' "$texte" | sed 's/%/%25/g' | awk '{printf "%s%%0A", $0}')"
fi
exit "$code"
