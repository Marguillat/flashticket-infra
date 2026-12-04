# Plan de reprise après sinistre : FlashTicket

## 1. Objectifs et périmètre

- **RPO orders : 5 minutes maximum.**
- **RTO : 30 minutes maximum**, mesuré de T0 jusqu'au succès de `make smoke`.
- Le plan ci-dessous utilise un export DynamoDB JSON réimportable. En production, préférer DynamoDB PITR pour éviter de rescanner toute la table toutes les cinq minutes.
- L'environnement de l'exercice utilise LocalStack en `eu-west-3`. Ne pas exécuter les commandes de suppression hors de l'incident annoncé par le formateur.

## 2. Composants et protection

| Composant | Donnée critique ? | Protection | Fréquence / RPO | Copie |
|---|---|---|---|---|
| `flashticket-orders` | Oui : commandes et `createdAt` | Export DynamoDB JSON par `scripts/export-orders.sh` ; réimport par lots de 25 | Export toutes les 5 min au plus pour l'exercice | `backups/orders.json` sur le poste du binôme ; exclu de Git |
| `flashticket-idempotency` | Oui : empêche les doubles traitements ; TTL de 24 h | Même export / réimport, avec `ORDERS_TABLE` et `ORDERS_BACKUP_FILE` adaptés | Toutes les 5 min si sa restauration est dans le périmètre | `backups/idempotency.json` sur le poste |
| File `flashticket-orders` et DLQ | Messages en transit | Recréées par Terraform ; la DLQ conserve les messages en échec | Pas de sauvegarde de file ; les commandes déjà persistées sont restaurées depuis l'export | Code Terraform |
| Fonctions Lambda et mapping SQS | Code et configuration | Reconstruits par Terraform à partir du dépôt et des archives des fonctions | À chaque déploiement | Git et fichiers source |
| Kinesis `flashticket-sales` | Événements de vente | Recréé par Terraform ; rétention native du flux | Pas de restauration dans le scénario de suppression de `orders` | Code Terraform |
| VM `ticketpdf` | Configuration et PDF générés | Terraform/Ansible ; sauvegarder les PDF séparément si leur perte est inacceptable | Hors game day principal | Dépôt et sauvegarde VM |

L'export JSON contient des données métier : ne pas le committer, le publier ou l'envoyer à un service externe. Le `.gitignore` exclut `backups/orders.json`.

## 3. Préparation avant le game day

Depuis la racine du dépôt, dans un terminal où les variables AWS/LocalStack sont chargées :

```bash
export AWS_ENDPOINT_URL="${AWS_ENDPOINT_URL:-http://localhost:4566}"
export ORDERS_TABLE=flashticket-orders
export ORDERS_BACKUP_FILE=backups/orders.json
scripts/export-orders.sh
```

Vérifier que `backups/orders.json` existe et contient `Items`. Avant l'exercice, rafraîchir cette copie au plus toutes les 5 minutes. Pour le faire automatiquement sur un poste Linux/WSL avec cron, après avoir remplacé le chemin absolu :

```cron
*/5 * * * * cd /chemin/absolu/flashticket && AWS_ENDPOINT_URL=http://localhost:4566 ORDERS_TABLE=flashticket-orders ORDERS_BACKUP_FILE=backups/orders.json ./scripts/export-orders.sh >> backups/export.log 2>&1
```

Prendre l'export final juste avant T0, puis suspendre le cron à l'annonce du game day. **Ne pas créer de sauvegarde après l'injection de la panne.** En production, activer DynamoDB point-in-time recovery (PITR) et tester régulièrement une restauration ; un export complet périodique devient coûteux à mesure que la table grandit.

Construire les fonctions si les archives n'existent pas, puis vérifier que `terraform -chdir=infra/envs/dev plan` ne comporte pas de changement inattendu. Noter l'URL de create-order :

```bash
terraform -chdir=infra/envs/dev output -raw create_order_url
export URL="<URL obtenue>"
```

## 4. Procédure de reprise

Le scribe note T0 dès l'injection, puis chaque étape. Le formateur annonce l'incident ; aucune suppression n'est faite par le binôme en dehors de cette annonce. Dès l'annonce, le scribe enregistre T0 :

```bash
scripts/chrono.sh T0 "table orders supprimée"
```

1. **Détecter.** Le responsable surveille la sonde/les erreurs de création et confirme avec `curl "$URL"` ou un contrôle de la table. Le scribe note immédiatement :

   ```bash
   scripts/chrono.sh detection "table orders absente ou erreur confirmée"
   ```

2. **Décider.** Le responsable confirme que la panne touche la table de commandes, arrête les changements non indispensables et décide la restauration depuis l'export le plus récent :

   ```bash
   scripts/chrono.sh decision "restauration de l'export DynamoDB"
   ```

3. **Recréer les ressources.** Depuis la racine, appliquer le code Terraform. Relire le plan avant de confirmer l'application :

   ```bash
   (
     cd infra/envs/dev
     terraform plan -out=reprise.tfplan
     terraform apply reprise.tfplan
   )
   scripts/chrono.sh ressources "terraform apply terminé"
   ```

4. **Restaurer les données.** Attendre que la table cible existe, puis réimporter l'export. Le script réessaie les éléments non traités et échoue explicitement s'il en reste :

   ```bash
   aws --endpoint-url "$AWS_ENDPOINT_URL" dynamodb describe-table \
     --table-name "$ORDERS_TABLE"
   python3 scripts/restore-orders.py
   scripts/chrono.sh donnees "export orders réimporté"
   ```

   Pour restaurer aussi l'idempotence, exporter et importer séparément avec `ORDERS_TABLE=flashticket-idempotency` et `ORDERS_BACKUP_FILE=backups/idempotency.json`.

5. **Vérifier.** `make smoke` envoie une commande et attend sa présence dans DynamoDB (délai maximal 60 secondes). La reprise n'est terminée qu'au succès :

   ```bash
   make smoke
   scripts/chrono.sh verification "make smoke vert"
   scripts/rpo.sh
   ```

6. **Consigner.** Vérifier les résultats k6, la profondeur de file, les erreurs, le MTTD, le RTO et le RPO dans `REPORT-j4.md`. Garder les sorties de vérification et le commit des leviers.

## 5. Rôles du binôme

- **Responsable d'incident :** décide de la restauration et communique l'état.
- **Opérateur :** exécute les commandes ci-dessus et annonce les résultats.
- **Scribe :** tient `chronologie.csv`, conserve les sorties et calcule les objectifs avec `scripts/rpo.sh`.

## 6. Critères de fin

- `make smoke` réussit après restauration.
- RTO `≤ 30 min` et RPO `≤ 5 min`, calculés à partir des données restaurées antérieures à T0.
- Les résultats k6 et la fraîcheur de file sont consignés ; les écarts et actions de suivi figurent dans `REPORT-j4.md`.
