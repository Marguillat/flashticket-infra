#!/usr/bin/env bash
set -euo pipefail

aws_command="${AWS_CMD:-aws}"
aws=("$aws_command")
if [ -n "${AWS_ENDPOINT_URL:-}" ]; then
  aws+=(--endpoint-url "$AWS_ENDPOINT_URL")
fi

table="${ORDERS_TABLE:-flashticket-orders}"
backup="${ORDERS_BACKUP_FILE:-backups/orders.json}"
mkdir -p "$(dirname "$backup")"
tmp=$(mktemp "${backup}.XXXXXX")
trap 'rm -f "$tmp"' EXIT

"${aws[@]}" dynamodb scan --table-name "$table" --output json > "$tmp"
python3 - "$tmp" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as source:
    payload = json.load(source)
if not isinstance(payload.get("Items"), list):
    raise SystemExit("Le scan DynamoDB ne contient pas de liste Items.")
PY
mv "$tmp" "$backup"
trap - EXIT
echo "Export atomique de $table enregistré dans $backup"
