#!/usr/bin/env python3
import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path


def main():
    backup = Path(os.environ.get("ORDERS_BACKUP_FILE", "backups/orders.json"))
    table = os.environ.get("ORDERS_TABLE", "flashticket-orders")
    aws = [os.environ.get("AWS_CMD", "aws")]
    endpoint = os.environ.get("AWS_ENDPOINT_URL")
    if endpoint:
        aws.extend(["--endpoint-url", endpoint])

    with backup.open(encoding="utf-8") as source:
        payload = json.load(source)
    items = payload.get("Items")
    if not isinstance(items, list):
        raise SystemExit(f"{backup} ne contient pas de liste DynamoDB Items.")

    total = len(items)
    print(f"Restauration de {total} éléments dans {table}")
    for offset in range(0, total, 25):
        pending = [{"PutRequest": {"Item": item}} for item in items[offset : offset + 25]]
        for attempt in range(8):
            with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", suffix=".json") as request:
                json.dump({table: pending}, request)
                request.flush()
                result = subprocess.run(
                    aws
                    + [
                        "dynamodb",
                        "batch-write-item",
                        "--request-items",
                        f"file://{request.name}",
                        "--output",
                        "json",
                    ],
                    check=True,
                    capture_output=True,
                    text=True,
                )
            response = json.loads(result.stdout)
            pending = response.get("UnprocessedItems", {}).get(table, [])
            if not pending:
                break
            if attempt == 7:
                raise RuntimeError(f"{len(pending)} éléments restent non traités après 8 tentatives.")
            time.sleep(min(2**attempt, 10))
        done = min(offset + 25, total)
        print(f"Éléments réimportés : {done}/{total}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, json.JSONDecodeError, subprocess.CalledProcessError, RuntimeError) as error:
        print(f"Échec de la restauration : {error}", file=sys.stderr)
        raise SystemExit(1) from error
