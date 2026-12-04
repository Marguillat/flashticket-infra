#!/usr/bin/env bash
set -euo pipefail

step="${1:?étape : T0 detection decision ressources donnees verification}"
case "$step" in
  T0|detection|decision|ressources|donnees|verification) ;;
  *) echo "étape inconnue : $step" >&2; exit 2 ;;
esac

file="${CHRONO_FILE:-chronologie.csv}"
if [ ! -f "$file" ]; then
  echo "etape,epoch,heure_utc,commentaire" > "$file"
fi

now=$(date -u +%s)
time_utc=$(date -u +%H:%M:%S)
comment="${2:-}"
comment="${comment//\"/\"\"}"
printf '%s,%s,%s,"%s"\n' "$step" "$now" "$time_utc" "$comment" >> "$file"
echo "$step : $time_utc UTC"
