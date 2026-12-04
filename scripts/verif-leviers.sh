#!/usr/bin/env bash
set -uo pipefail

: "${AWS_ENDPOINT_URL:?AWS_ENDPOINT_URL absent : exportez le point d’entrée LocalStack}"
: "${URL:?URL absente : exportez l’URL de la Function URL create-order}"
aws_command="${AWS_CMD:-aws}"
aws=("$aws_command" --endpoint-url "$AWS_ENDPOINT_URL")
label="${1:-apres-leviers}"
prefix="${PREFIX:-flashticket}"
duration="${DUREE:-3m}"

mkdir -p mesures
out="mesures/verif-$label.txt"
exec > >(tee "$out") 2>&1
echo "== Vérification $label : $(date -u +%Y-%m-%dT%H:%M:%SZ)"

echo
echo "== Configuration appliquée"
for function in "$prefix-create-order" "$prefix-process-order"; do
  memory=$("${aws[@]}" lambda get-function-configuration --function-name "$function" \
    --query MemorySize --output text)
  echo "fonction $function : mémoire $memory Mo"
done
"${aws[@]}" logs describe-log-groups --log-group-name-prefix "/aws/lambda/$prefix-" \
  --query 'logGroups[].[logGroupName,retentionInDays]' --output text |
  awk '{ printf "journaux %s : rétention %s\n", $1, ($2=="None" || $2=="" ? "illimitée" : $2 " jours") }'

echo
echo "== Charge k6 de $duration (p95 < 500 ms, erreurs < 0,1 %)"
k6 run --quiet -e URL="$URL" -e DUREE="$duration" loadtest/k6-leviers.js
k6_rc=$?

echo
echo "== Fraîcheur de la file (vidée après la charge, délai maximal 60 s)"
queue_url=$("${aws[@]}" sqs get-queue-url --queue-name "$prefix-orders" \
  --query QueueUrl --output text)
sleep 60
messages=$("${aws[@]}" sqs get-queue-attributes --queue-url "$queue_url" \
  --attribute-names ApproximateNumberOfMessages \
  --query Attributes.ApproximateNumberOfMessages --output text)
if [ "${messages:-1}" = "0" ]; then
  fresh_rc=0
  echo "[OK] file vide après 60 s"
else
  fresh_rc=1
  echo "[KO] $messages message(s) encore en file"
fi

echo
echo "== make smoke"
make smoke
smoke_rc=$?

echo
echo "== Verdict"
if [ "$k6_rc" -eq 0 ]; then echo "[OK] latence et disponibilité"; else echo "[KO] seuil k6 franchi"; fi
if [ "$fresh_rc" -eq 0 ]; then echo "[OK] fraîcheur"; else echo "[KO] fraîcheur"; fi
if [ "$smoke_rc" -eq 0 ]; then echo "[OK] make smoke"; else echo "[KO] make smoke"; fi
echo "Résultat enregistré dans $out"
[ "$k6_rc" -eq 0 ] && [ "$fresh_rc" -eq 0 ] && [ "$smoke_rc" -eq 0 ]
