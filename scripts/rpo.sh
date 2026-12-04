#!/usr/bin/env bash
set -euo pipefail

aws_command="${AWS_CMD:-aws}"
aws=("$aws_command")
if [ -n "${AWS_ENDPOINT_URL:-}" ]; then
  aws+=(--endpoint-url "$AWS_ENDPOINT_URL")
fi

file="${CHRONO_FILE:-chronologie.csv}"
table="${ORDERS_TABLE:-flashticket-orders}"
if [ ! -f "$file" ]; then
  echo "Chronologie absente : $file" >&2
  exit 2
fi

get_epoch() {
  awk -F, -v step="$1" '$1 == step { print $2 }' "$file" | tail -n 1
}

t0=$(get_epoch T0)
detection=$(get_epoch detection)
verification=$(get_epoch verification)
if [ -z "$t0" ]; then
  echo "T0 absent de $file" >&2
  exit 2
fi

if [ -n "$detection" ]; then
  mttd=$((detection - t0))
  printf 'MTTD : %s s\n' "$mttd"
else
  echo "MTTD : à relever (détection absente)"
fi

if [ -n "$verification" ]; then
  rto=$((verification - t0))
  printf 'RTO : %s s (%s min) — %s\n' "$rto" "$((rto / 60))" "$([ "$rto" -le 1800 ] && echo conforme || echo hors objectif)"
else
  echo "RTO : à relever (vérification absente)"
fi

result=$(
  "${aws[@]}" dynamodb scan --table-name "$table" \
    --projection-expression createdAt --output json |
    python3 -c '
import datetime as dt
import json
import sys

t0 = int(sys.argv[1])
items = json.load(sys.stdin).get("Items", [])
def epoch(value):
    return int(dt.datetime.fromisoformat(value.replace("Z", "+00:00")).timestamp())
present = [
    item["createdAt"]["S"]
    for item in items
    if item.get("createdAt", {}).get("S") and epoch(item["createdAt"]["S"]) <= t0
]
if present:
    last = max(present, key=epoch)
    print(last, epoch(last))
' "$t0"
)

if [ -z "$result" ]; then
  echo "RPO : aucune commande antérieure à T0 restaurée (perte totale des commandes antérieures)"
else
  read -r last_created last_epoch <<< "$result"
  rpo=$((t0 - last_epoch))
  printf 'Dernière commande antérieure à T0 présente : %s\n' "$last_created"
  printf 'RPO : %s s — %s\n' "$rpo" "$([ "$rpo" -le 300 ] && echo conforme || echo hors objectif)"
fi
