#!/usr/bin/env bash
# Lance une suite de tests ; chaque « ÉCHEC » devient une annotation GitHub (visible sans ouvrir le journal),
# et, si la suite échoue, ses dernières lignes aussi.
set -u
sortie="$(mktemp)"
bash "$1" 2>&1 | tee "$sortie"
code=${PIPESTATUS[0]}
grep -a "ÉCHEC " "$sortie" | sed "s|^ *|::error title=$(basename "$1")::|"
if [ "$code" -ne 0 ]; then
  echo "::error title=$(basename "$1") (fin de la sortie)::$(tail -n 25 "$sortie" | sed 's/%/%25/g' | awk '{printf "%s%%0A", $0}')"
fi
exit "$code"
