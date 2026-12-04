#!/usr/bin/env bash
set -euo pipefail

: "${URL:?Définissez URL avec l’URL de la Function URL create-order}"
aws_command="${AWS_CMD:-aws}"
aws=("$aws_command")
if [ -n "${AWS_ENDPOINT_URL:-}" ]; then
  aws+=(--endpoint-url "$AWS_ENDPOINT_URL")
fi

table="${ORDERS_TABLE:-flashticket-orders}"
key="smoke-$(date -u +%Y%m%dT%H%M%SZ)-$$"
body_file=$(mktemp)
trap 'rm -f "$body_file"' EXIT

status=$(curl --silent --show-error --output "$body_file" --write-out '%{http_code}' \
  --request POST "$URL" \
  --header 'content-type: application/json' \
  --header "Idempotency-Key: $key" \
  --data '{"eventId":"smoke-test","seats":1,"email":"smoke@example.com"}')
if [ "$status" != "202" ]; then
  echo "create-order a répondu HTTP $status :" >&2
  cat "$body_file" >&2
  exit 1
fi

order_id=$(python3 - "$body_file" <<'PY'
import json
import sys
with open(sys.argv[1], encoding="utf-8") as source:
    payload = json.load(source)
order_id = payload.get("orderId")
if not isinstance(order_id, str) or not order_id:
    raise SystemExit("Réponse 202 sans orderId")
print(order_id)
PY
)

for _ in $(seq 1 60); do
  item=$("${aws[@]}" dynamodb get-item --table-name "$table" \
    --key "{\"orderId\":{\"S\":\"$order_id\"}}" --output json)
  if python3 -c 'import json,sys; sys.exit(0 if json.load(sys.stdin).get("Item") else 1)' <<< "$item"; then
    echo "Smoke OK : commande $order_id acceptée et persistée dans $table."
    exit 0
  fi
  sleep 1
done

echo "La commande $order_id n’a pas été persistée dans $table après 60 s." >&2
exit 1
