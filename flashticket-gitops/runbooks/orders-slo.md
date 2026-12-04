# Runbook : OrdersBudgetBurnFast (SLO de create-order)

| | |
|---|---|
| **Alerte** | `OrdersBudgetBurnFast`, `severity: page` |
| **Règle** | `apps/observability/prometheusrule-orders-slo.yaml` |
| **Service** | Prise de commande : fonction `flashticket-create-order` → file SQS `flashticket-orders` → fonction `flashticket-process-order` |
| **SLO** | 99,9 % des requêtes de la sonde `orders-probe` réussies sur 30 jours glissants |
| **Budget d'erreur** | 0,1 % des requêtes, soit 43 min 12 s d'indisponibilité totale sur 30 jours |
| **Tableau** | Grafana, « FlashTicket : sonde orders (RED) » : http://localhost:3001/d/flashticket-red |

## Ce que signifie l'alerte

Le taux d'erreur dépasse **1,44 %** (14,4 × le budget de 0,1 %) à la fois sur la dernière heure et sur les 5 dernières minutes, et ce depuis au moins 2 minutes. À ce rythme, 2 % du budget mensuel disparaît en une heure, et la totalité en environ 2 jours. Une panne franche (100 % d'erreurs) épuise le budget en 43 minutes.

**Il faut agir tout de suite, sans attendre le lendemain.**

## 1. Symptômes

- Alertmanager affiche `OrdersBudgetBurnFast` en `firing` (http://localhost:9093).
- Dans le tableau Grafana :
  - le **taux d'erreur** passe au-dessus de la ligne rouge (1,44 %) ;
  - la **disponibilité 30 jours** baisse sous 99,9 % ;
  - les **journaux Loki** affichent des lignes `"result":"error"` avec un `status` 5xx, 4xx ou `0` (délai dépassé).
- Côté clients : les commandes sont refusées ou n'aboutissent pas.

## 2. Vérifications (5 minutes maximum)

Suivre l'ordre : chaque étape élimine une couche.

### 2.1 Quelle erreur la sonde voit-elle ?

```bash
kubectl -n flashticket logs deploy/orders-probe --tail=20
```

| `status` dans le journal | Piste |
|---|---|
| `502` | La fonction `create-order` plante → voir 2.3 |
| `403` ou `404` | Mauvaise URL : la sonde appelle une fonction qui n'existe plus → voir 3.3 |
| `0` avec `context deadline exceeded` | LocalStack lent ou injoignable depuis le cluster → voir 2.2 |
| `202` mais l'alerte reste active | Panne terminée. La fenêtre de 5 min doit se vider : attendre 5 min, l'alerte se résout seule. |

### 2.2 LocalStack fonctionne-t-il ?

```bash
docker ps --filter name=flashticket-localstack          # doit afficher Up ... (healthy)
curl -s localhost:4566/_localstack/health | python3 -m json.tool | grep -E '"(sqs|lambda|dynamodb)"'
```

### 2.3 Pourquoi la fonction échoue-t-elle ?

```bash
docker logs --tail 20 $(docker ps --format '{{.Names}}' | grep create-order)
```

| Message | Cause probable |
|---|---|
| `connect ECONNREFUSED 127.0.0.1:4566` | Le DNS de LocalStack ne fonctionne plus. Pour la fonction, l'adresse de SQS pointe vers elle-même. → 3.1 |
| `QueueDoesNotExist` ou `NonExistentQueue` | La file a été supprimée (dérive) → 3.2 |
| `AccessDenied` | La politique IAM a été modifiée à la main → 3.2 |

Pour confirmer un problème de DNS :
```bash
docker exec $(docker ps --format '{{.Names}}' | grep create-order) \
  node -e "require('dns').lookup('sqs.eu-west-3.localhost.localstack.cloud',(e,a)=>console.log(a))"
# Normal : l'adresse IP du conteneur LocalStack (172.x.x.x). En panne : 127.0.0.1
```

### 2.4 Les ressources existent-elles toujours ?

```bash
cd infra/envs/dev && terraform plan
# « No changes » : l'infrastructure est conforme au code.
# Sinon, le plan liste ce qui manque ou a été modifié à la main.
```

### 2.5 Le cluster est-il sain ?

```bash
kubectl -n argocd get applications              # tout doit être Synced / Healthy
kubectl -n flashticket get pods                 # orders-probe Running, 1/1
```

## 3. Actions

### 3.1 DNS de LocalStack en panne (`ECONNREFUSED 127.0.0.1`)

C'est la cause de l'incident du 2026-12-03 : service rétabli en 214 s.

```bash
docker compose restart                               # depuis la racine du projet
until curl -s localhost:4566/_localstack/health | grep -q '"sqs": "available"'; do sleep 2; done
cd infra/envs/dev && terraform apply -auto-approve   # LocalStack repart vide : recréer les 23 ressources
terraform output -raw create_order_url               # l'URL de la fonction change
```
Ensuite, appliquer 3.3 avec la nouvelle URL.

### 3.2 Ressource supprimée ou modifiée à la main

```bash
cd infra/envs/dev && terraform plan     # lire ce qui manque
terraform apply                         # remettre l'état décrit dans le code
```
Ne jamais recréer une ressource à la main : le code fait foi.

### 3.3 Mettre à jour l'URL appelée par la sonde

L'URL vient de la sortie Terraform `create_order_url`. Elle se change **uniquement par Git**.

```bash
# dans flashticket-gitops/apps/orders-probe/deployment.yaml : TARGET_URL = nouvelle URL
git commit -am "orders-probe : URL de create-order après <cause>"
git push
```
Argo CD déploie la nouvelle version en moins d'une minute. Un `kubectl edit` serait annulé par `selfHeal`.

### 3.4 Une mise en production récente est en cause

Si l'alerte suit de près un commit dans `flashticket-gitops`, annuler ce commit plutôt que de chercher un correctif dans l'urgence :
```bash
git log --oneline -5
git revert <commit>
git push
```

### 3.5 Vérifier le retour à la normale

- Le journal de la sonde affiche de nouveau `"status":202`.
- Dans Grafana, le taux d'erreur sur 5 min revient à 0 %.
- L'alerte passe à `inactive` dans les 5 minutes, le temps que la fenêtre se vide. La fenêtre de 1 h se vide plus lentement, mais ça ne bloque pas la résolution.
- `kubectl -n argocd get applications` : tout est Synced / Healthy.

**Ne pas mettre l'alerte en silence pour la faire taire.** Un silence ne se justifie que pendant une maintenance prévue.

## 4. Qui prévenir

| Quand | Qui | Message |
|---|---|---|
| Dès le passage en `firing` | **Astreinte plateforme** (la personne qui reçoit la page) | Prend l'incident et l'annonce sur le canal d'incident |
| Pas d'amélioration après 15 min, ou cause inconnue | **Responsable technique FlashTicket** | Demande de renfort et décision de mesures plus lourdes |
| Panne de plus de 30 min, ou budget du mois consommé à plus de 50 % | **Responsable produit** | Impact client (commandes refusées), estimation du retour à la normale |
| Après la résolution | **Toute l'équipe** | Post-mortem sous 48 h : chronologie, cause, budget consommé, actions préventives |

Message type pour le canal d'incident :
> 🔴 Incident create-order : `OrdersBudgetBurnFast` depuis HH:MM. Erreurs à XX % (sonde). Cause en cours d'analyse : [piste]. Prochaine mise à jour dans 15 min. Responsable : [nom].

## 5. Après l'incident

- Calculer le budget consommé, à lire dans le panneau « Disponibilité 30 jours » :
  `minutes d'indisponibilité / 43,2 min = part du budget consommée`.
- Si plus de 50 % du budget mensuel est consommé : geler les mises en production non urgentes jusqu'au retour sous ce seuil.
- Consigner l'incident dans le tableau ci-dessous.

## Historique des incidents

| Date | Durée | Cause | Correction | Budget consommé |
|---|---|---|---|---|
| 2026-12-03, 15:22 → 15:48 | ≈ 26 min | DNS de LocalStack : `*.localhost.localstack.cloud` résolu en `127.0.0.1`, `create-order` ne joint plus SQS (502) | Redémarrage de LocalStack, `terraform apply`, nouvelle URL de la sonde poussée dans Git | ≈ 26 / 43,2 min = **≈ 60 %** du budget mensuel |
