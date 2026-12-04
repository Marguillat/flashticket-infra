# REPORT jour 4 — Optimiser, survivre à la panne, restituer

> Les valeurs de coût ci-dessous sont des estimations hors taxes, crédits et gratuités. Les lignes marquées « à relever » nécessitent le tarif régional exact ou une mesure dans l'environnement du binôme. Aucun résultat de game day ou de k6 n'est inventé : compléter les cellules après exécution.

## 1. Hypothèses et tarifs relevés — partie A

- Région de calcul : AWS Europe (Paris), `eu-west-3`.
- Mois type : 50 000 commandes, 5 000 invocations `process-order`, un pic de 10 minutes à 5 000 commandes/min, trafic faible le reste du mois.
- Modèle Lambda : tarif catalogue brut, sans appliquer le free tier. Durées facturées moyennes issues des 100 essais par configuration de `data/mesures-fonctions.csv`.
- Prix vérifiés le **2026-12-04** ; les URL officielles et tarifs vérifiés sont consignés dans `data/cost-model.csv`. Les SKU de machines, les prix SQS/CloudWatch et les coûts d'egress restent à relever dans le calculateur AWS pour `eu-west-3` avant de publier un total.

### Comparaison mensuelle partielle

| Poste                                                           |          Toujours allumée | FlashTicket avant | FlashTicket après estimé | Hypothèse / levier                                                                                                  |
| --------------------------------------------------------------- | ------------------------: | ----------------: | -----------------------: | ------------------------------------------------------------------------------------------------------------------- |
| Calcul et requêtes Lambda                                       |                         — |         0,07479 € |                0,06288 € | Mémoire effective Terraform 128 → 512 Mo ; tarifs bruts, durées mesurées                                            |
| DynamoDB (150 k écritures, 50 k lectures, 1 Go-mois)            |                         — |         0,36200 € |                0,36200 € | Prix catalogue vérifiés ; pas de changement de capacité ni de rétention                                             |
| Kinesis (720 heures-shard, 50 k unités PUT)                     |                         — |        12,96085 € |               12,96085 € | 1 shard reste actif ; Kinesis provisionné ne s'éteint pas avec le trafic                                            |
| SQS, journaux ingérés, sortie réseau                            |                 À relever |         À relever |                À relever | Prix régionaux / free tier à confirmer dans AWS Pricing Calculator                                                  |
| Serveurs applicatifs, répartiteur, base relationnelle, stockage |                 À relever |                 — |                        — | Le CSV ne spécifie pas les SKU ; choisir des modèles équivalents 4 vCPU/8 Go, RDS et stockage, puis noter le relevé |
| `ticketpdf` et environnement de dev                             | Même hypothèse à chiffrer |         À relever |                À relever | 2 vCPU/4 Go, 720 h ; dev : 720 h avant puis planification à définir                                                 |
| **Total comparable**                                            |           **À compléter** |   **À compléter** |          **À compléter** | Ne pas extrapoler à partir des seuls postes déjà tarifés                                                            |

Le calcul Lambda du relevé :

| Fonction      | Mémoire | Durée facturée moyenne | Go-s/mois | Coût brut estimé/mois |
| ------------- | ------: | ---------------------: | --------: | --------------------: |
| create-order  |  128 Mo |              508,05 ms | 3 175,313 |             0,06210 € |
| create-order  |  512 Mo |              104,83 ms | 2 620,750 |             0,05298 € |
| process-order |  128 Mo |            1 138,67 ms |   711,669 |             0,01269 € |
| process-order |  512 Mo |              216,89 ms |   542,225 |             0,00991 € |

La configuration Terraform initiale omettait `memory_size` (valeur AWS par défaut : 128 Mo). Les données montrent que 512 Mo coûtent moins cher sur le mois type que 128 Mo et réduisent nettement la durée moyenne des deux fonctions. Les valeurs 512 Mo sont maintenant explicites dans Terraform.

## 2. Empreinte carbone / SCI

Formule du sujet : `SCI = ((E × I) + M) / R`, avec `R = nombre de commandes traitées`.

- Source d'intensité retenue pour le réseau français : **RTE, Bilan électrique 2025**, publié le 2026-02-25, intensité de cycle de vie de 29,0 gCO₂e/kWh : https://www.rte-france.com/actualites/bilan-electrique-2025-conditions-sont-reunies-permettre-france-accelerer-electrification
- `E` et `M` ne peuvent pas être déduits des durées Lambda seules : il faut une mesure énergétique (ou une méthode d'estimation explicitée) et une allocation des émissions incorporées du matériel. Ne pas assimiler coût financier ou Go-s à des kWh.
- SCI par commande : **à calculer après avoir documenté E et M**. Indiquer le périmètre (production seule ou cycle de vie), le nombre exact de commandes dans `R`, la méthode et la date.

## 3. Game day — partie B

Plan opératoire : [`dr/PLAN.md`](dr/PLAN.md). Préparation de l'export avant T0 : `scripts/export-orders.sh`. Le scribe consigne les instants avec `scripts/chrono.sh`; `scripts/rpo.sh` calcule MTTD, RTO et RPO à partir de la table restaurée.

`chronologie.csv` et les sorties de commandes ne sont pas encore produites : le game day doit être joué avec le formateur.

| Mesure                                          |  Objectif |    Mesuré |
| ----------------------------------------------- | --------: | --------: |
| MTTD                                            | À réduire | À mesurer |
| RTO (T0 → `make smoke` vert)                    |  ≤ 30 min | À mesurer |
| RPO (`T0 - dernière commande pré-T0 restaurée`) |   ≤ 5 min | À mesurer |

### Trois améliorations à évaluer après l'exercice

1. Activer DynamoDB PITR en production et tester une restauration à blanc ; conserver l'export local comme preuve/exercice, pas comme seule sauvegarde à l'échelle.
2. Déclencher une alerte sur l'indisponibilité de la table et documenter le responsable d'astreinte pour réduire le MTTD.
3. Automatiser puis chronométrer la reconstruction et le smoke test ; éviter les étapes manuelles non répétables.

## 4. Leviers appliqués — partie C

| Levier               | Ressource Terraform                                   |                                           Avant | Après appliqué | Commit                    |
| -------------------- | ----------------------------------------------------- | ----------------------------------------------: | -------------: | ------------------------- |
| Right-sizing mémoire | `aws_lambda_function.create_order` et `process_order` |                         Défaut implicite 128 Mo |         512 Mo | À renseigner après commit |
| Rétention CloudWatch | `aws_cloudwatch_log_group` des deux fonctions         | Pas de rétention gérée (conservation indéfinie) |        7 jours | À renseigner après commit |

Le contrôle `scripts/verif-leviers.sh avant` puis `scripts/verif-leviers.sh apres-leviers` doit être exécuté avec `URL` et `AWS_ENDPOINT_URL` configurés. Les fichiers `mesures/verif-avant.txt` et `mesures/verif-apres-leviers.txt` seront générés par ces exécutions.

| SLO du jour 3               | Avant leviers | Après leviers |
| --------------------------- | ------------- | ------------- |
| Latence p95 < 500 ms        | À mesurer     | À mesurer     |
| Erreurs < 0,1 %             | À mesurer     | À mesurer     |
| File vidée en moins de 60 s | À mesurer     | À mesurer     |
| `make smoke`                | À exécuter    | À exécuter    |

## 5. Coûts après application

Sur les seules fonctions, l'estimation brute passe de **0,07479 € à 0,06288 €/mois**, soit environ **15,9 %** de moins, pour le volume du mois type. Le modèle ne déduit pas le free tier ; un coût AWS réellement facturé peut être inférieur.

La rétention des journaux passe de non gérée à 7 jours. Avec 5 Go ingérés uniformément par mois et une rétention de 90 jours supposée avant, le stockage moyen estimé passe d'environ 15 à 1,17 Go-mois ; le coût d'ingestion ne baisse pas. Chiffrer les euros avec le tarif CloudWatch régional relevé le jour de la remise.

| Poste                               |              Avant |       Après appliqué | Estimation partie A | Écart expliqué                                                         |
| ----------------------------------- | -----------------: | -------------------: | ------------------: | ---------------------------------------------------------------------- |
| Lambda create-order + process-order |          0,07479 € |            0,06288 € |  0,06288 € à 512 Mo | Durées issues du CSV de mesures ; prix hors free tier                  |
| Stockage journaux                   | 15 Go-mois estimés | 1,17 Go-mois estimés |        1,17 Go-mois | Hypothèse de 5 Go/mois ingérés uniformément et rétention avant de 90 j |
| Autres postes                       |         À chiffrer |           À chiffrer |          À chiffrer | Relever les prix manquants et comparer le même volume                  |

## 6. Arbitrages

- Choix retenu : 512 Mo pour les deux fonctions, meilleur coût brut observé parmi les tailles mesurées et durée moyenne nettement plus courte que 128 Mo.
- Journaux : 7 jours réduit le stockage, mais ne réduit ni le volume ingéré ni la durée utile pour une enquête tardive ; exporter les événements requis par les obligations d'audit avant toute réduction supplémentaire.
- Flux Kinesis : garder le shard provisionné simplifie le traitement du pic, mais coûte même à trafic nul. L'échelle à zéro n'est pas appliquée car elle impose un changement de mode et un nouveau test des SLO.
- TTL sur `orders` non retenu : la suppression automatique de commandes peut nuire aux audits et litiges.
