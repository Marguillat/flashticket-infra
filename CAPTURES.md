# TD3 FlashTicket : captures justificatives

Chaque capture montre la sortie réelle d'une commande ou l'interface au moment du test. Elles sont classées dans l'ordre du TD et rattachées aux critères de la grille.

| Critère | Points | Captures | État |
|---|---|---|---|
| Terraform modulaire | 3 | 01 à 08 | ✅ |
| Reconstruction < 15 min | 3 | 09 à 11 | ✅ 88 s |
| GitOps (Synced, dérive, revert) | 3 | 15 à 32 | ✅ |
| Tableau RED et journaux | 2 | 33 à 35 | ✅ |
| SLO et alerte déclenchée | 3 | 36 à 41 | ✅ |
| Runbook et budget | 1 | 42 (budget : à venir) | 🟡 |

---

## Partie A : Terraform

### Terraform modulaire (3 modules + environnement dev)

Les ressources de `bootstrap.sh` (jour 2) et du jour 1 sont réparties en trois modules : `network`, `messaging` et `functions`. Chaque module reçoit `var.prefix` et n'a aucune valeur en dur. L'environnement `envs/dev` branche les modules entre eux par leurs sorties et configure le fournisseur AWS vers LocalStack.

**01 : arborescence de `infra/`, avec les modules et l'environnement dev**
![01](captures/01-terraform-arborescence-modules.png)

**02 : `envs/dev/main.tf`, les modules branchés par leurs sorties**
![02](captures/02-envs-dev-branchement-modules.png)

**03 : module `messaging`, la file `orders`, sa DLQ et la redrive policy**
![03](captures/03-module-messaging-file-et-dlq.png)

**04 : `terraform init` et `terraform validate` réussis**
![04](captures/04-terraform-init-validate.png)

**05 : `terraform plan` après `apply`, aucun écart (`No changes`)**
![05](captures/05-terraform-plan-aucun-ecart.png)

**06 : état Terraform (23 ressources) et sorties**
![06](captures/06-terraform-state-et-outputs.png)

**07 : LocalStack actif, avec les services utilisés disponibles**
![07](captures/07-localstack-actif.png)

**08 : test de bout en bout, commande acceptée (HTTP 202), écrite en table, idempotence DONE, DLQ vide**
![08](captures/08-test-bout-en-bout-commande.png)

### Reconstruction chronométrée

On détruit toute l'infrastructure, puis on la reconstruit depuis le code. **Durée totale : 88 s**, dont 72 s de `terraform apply`, test de commande compris. L'objectif était de rester sous 15 minutes.

**09 : `terraform destroy`, les 23 ressources détruites**
![09](captures/09-reconstruction-1-destroy.png)

**10 : `terraform apply` chronométré, puis test de commande**
![10](captures/10-reconstruction-2-apply-chronometre.png)

**11 : `terraform plan` après reconstruction, aucun écart**
![11](captures/11-reconstruction-3-plan-apres.png)

### Dérive Terraform (file supprimée à la main)

**12 : suppression manuelle de la file `flashticket-orders` avec `aws sqs delete-queue`**
![12](captures/12-derive-1-suppression-manuelle.png)

**13 : `terraform plan` détecte la dérive (« Objects have changed outside of Terraform ») : 2 à ajouter, 3 à modifier, 1 à détruire (le mapping file → fonction est remplacé)**
![13](captures/13-derive-2-plan-detecte.png)

**13b : sortie complète du `plan`**
![13b](captures/13b-derive-2-plan-complet.png)

**14 : correction par `terraform apply`, nouveau `plan` sans écart, commande de test acceptée**
![14](captures/14-derive-3-correction-apply.png)

---

## Partie B : GitOps avec Argo CD

### Cluster et Argo CD

**15 : `k3d cluster create flashticket --agents 1`, 2 nœuds Ready, DNS vers LocalStack (`make dns`)**
![15](captures/15-k3d-cluster-create.png)

**16 : installation d'Argo CD à partir des manifestes fournis, 7 pods Running**
![16](captures/16-argocd-install.png)

**17 : `kubectl port-forward`, mot de passe lu dans `argocd-initial-admin-secret` (masqué), connexion réussie**
![17](captures/17-argocd-port-forward-et-login.png)

**18 : interface d'Argo CD sur https://localhost:8080**
![18](captures/18-argocd-interface-login.png)

### Dépôt `flashticket-gitops` (Gitea dans le cluster)

**19 : Gitea déployé dans le cluster, Argo CD lit le dépôt depuis l'intérieur (`git ls-remote`)**
![19](captures/19-gitea-dans-le-cluster.png)

**20 : dépôt local, avec le commit, le remote et les fichiers `apps/observability/` et `apps/orders-probe/`**
![20](captures/20-depot-flashticket-gitops.png)

**21 : le dépôt dans l'interface Gitea**
![21](captures/21-gitea-interface-depot.png)

### Une Application par dossier : synchronisation automatique, prune et selfHeal, avec l'app of apps en bonus

**22 : arborescence du dépôt, et chaque Application avec `prune:true selfHeal:true`, Synced et Healthy**
![22](captures/22-argocd-applications-politique-sync.png)

**24 : vue d'ensemble Argo CD, 6 Applications en Synced et Healthy (capture demandée pour le rapport)**
![24](captures/24-argocd-applications-synced-healthy.png)

**25 : app of apps, `root` crée `observability` et `orders-probe`**
![25](captures/25-argocd-app-of-apps-arbre.png)

**26 : `orders-probe` déployée (Namespace, Service, Deployment, pod, ServiceMonitor)**
![26](captures/26-argocd-orders-probe-arbre.png)

**27 : `observability` crée les 3 Applications Helm (kube-prometheus-stack, loki, otel-collector)**
![27](captures/27-argocd-observability-arbre.png)

### Dérive corrigée par selfHeal

`kubectl scale deployment orders-probe --replicas=3` passe la sonde de 1 à 3 replicas à la main. Argo CD détecte l'écart (OutOfSync) et remet la valeur du dépôt Git, 1 replica, **en 8 s**, sans intervention.

**28 : chronologie de la dérive et du retour automatique**
![28](captures/28-gitops-derive-scale-selfheal.png)

### Retour arrière par `git revert`

On pousse une étiquette d'image qui n'existe pas (`orders-probe:td3-inexistante`). Le nouveau pod reste en `ImagePullBackOff` ; l'ancien pod continue de servir pendant ce temps. L'Application passe en **Degraded** au bout de 66 s (`progressDeadlineSeconds: 60`). Un `git revert` du commit fautif rétablit **Synced/Healthy en 7 s**.

**29 : commit de l'image inexistante, `ErrImagePull` puis `ImagePullBackOff`, Argo CD en Synced/Degraded (`ProgressDeadlineExceeded`)**
![29](captures/29-retour-arriere-1-image-inexistante-degraded.png)

**30 : Argo CD affiche l'Application Degraded, avec le pod en `ImagePullBackOff`**
![30](captures/30-retour-arriere-2-argocd-degraded.png)

**31 : `git revert`, push, retour en Synced/Healthy en 7 s, la sonde répond de nouveau 202**
![31](captures/31-retour-arriere-3-git-revert-healthy.png)

**32 : Argo CD après le revert, révision `ded02da` (« Revert … »), Healthy**
![32](captures/32-retour-arriere-4-argocd-healthy-apres-revert.png)

---

## Partie C : observabilité

### Tableau Grafana RED et journaux Loki

On utilise le Grafana déjà installé par kube-prometheus-stack, sans conteneur en plus. Le tableau est un fichier JSON dans le dépôt GitOps (`apps/observability/dashboards/flashticket-red.json`). Kustomize en fait une ConfigMap marquée `grafana_dashboard=1`, que le sidecar de Grafana charge tout seul. Modifier le tableau revient donc à faire un commit.

| Panneau | Requête |
|---|---|
| Débit (R) | `sum(rate(orders_probe_requests_total[5m]))` |
| Taux d'erreur (E) | `sum(rate(orders_probe_requests_total{result="error"}[5m])) / sum(rate(orders_probe_requests_total[5m]))` |
| Latence p95 (D) | `histogram_quantile(0.95, sum by (le) (rate(orders_probe_request_duration_seconds_bucket[5m])))` |
| Disponibilité 30 jours | `sum(increase(orders_probe_requests_total{result="ok"}[30d])) / sum(increase(orders_probe_requests_total[30d]))` |
| Journaux (Loki) | `{namespace="flashticket", app="orders-probe"} \| json` |

Prometheus garde ses données 30 jours sur un volume persistant de 3 Go. Sans ce volume, il perdait tout à chaque redémarrage.

**33 : le tableau RED dans Grafana, avec les 4 indicateurs, les courbes et les journaux Loki**
![33](captures/33-grafana-tableau-red.png)

**34 : le tableau exporté en JSON dans le dépôt GitOps, et la `kustomization.yaml` qui en fait une ConfigMap**
![34](captures/34-grafana-json-dans-depot-gitops.png)

**35 : la ConfigMap déployée par Argo CD et chargée par le sidecar, tableau présent dans Grafana**
![35](captures/35-grafana-configmap-chargee.png)

### SLO et règle d'alerte

SLO : **99,9 %** de requêtes réussies, soit un budget d'erreur de 0,1 %. La règle `orders-slo` se trouve dans `apps/observability/prometheusrule-orders-slo.yaml`, et c'est Argo CD qui la déploie. Elle contient deux enregistrements, `orders:error_ratio:rate5m` et `orders:error_ratio:rate1h`, et l'alerte `OrdersBudgetBurnFast`. Celle-ci se déclenche quand le taux d'erreur dépasse 14,4 × 0,1 % = 1,44 % à la fois sur 1 h et sur 5 min, pendant 2 min. Ses labels sont `severity: page`, `summary` et `runbook_url`.

**36 : la règle dans le dépôt, déployée par Argo CD, chargée et évaluée par Prometheus (santé ok, alerte inactive)**
![36](captures/36-slo-regle-deployee-par-argocd.png)

**37 : arbre Argo CD de `observability`, avec la PrometheusRule `orders-slo` et la ConfigMap du tableau**
![37](captures/37-slo-argocd-regle-deployee.png)

### Alerte déclenchée (incident réel)

À 15:22, `create-order` s'est mis à répondre **502** à chaque appel. Le DNS de LocalStack ne répondait plus lui-même pour `*.localhost.localstack.cloud` et transmettait la question au DNS public, qui renvoie `127.0.0.1`. La fonction cherchait donc SQS sur elle-même et obtenait `ECONNREFUSED 127.0.0.1:4566`.

Chronologie :
- 15:22:47 : premières erreurs 502 ;
- 15:23:21 : alerte en `pending` ;
- 15:30:21 : alerte en `firing` (les trous dans la collecte de Prometheus ont retardé le passage) ;
- 15:45 : correction lancée, avec redémarrage de LocalStack, `terraform apply` (23 ressources) et nouvelle URL poussée dans Git. Le service est rétabli en 214 s ;
- 15:55 : alerte résolue.

**38 : Prometheus avec l'alerte `firing` (erreurs à 100 % sur 5 min et 33 % sur 1 h, seuil 1,44 %), et l'alerte reçue par Alertmanager avec `severity: page`, `summary` et `runbook_url`**
![38](captures/38-alerte-declenchee-prometheus-alertmanager.png)

**39 : l'alerte `OrdersBudgetBurnFast` active dans Alertmanager**
![39](captures/39-alerte-declenchee-alertmanager-ui.png)

**40 : le tableau Grafana pendant l'incident (erreurs à 100 %, disponibilité qui chute, journaux Loki en 502)**
![40](captures/40-alerte-declenchee-grafana-incident.png)

**41 : alerte résolue à 15:55. Erreurs à 0 % sur 5 min (la fenêtre de 1 h se vide plus lentement), plus aucune alerte dans Alertmanager, 6 Applications Synced et Healthy, la sonde de nouveau en 202**
![41](captures/41-alerte-resolue-retour-normal.png)

### Runbook

Le runbook `runbooks/orders-slo.md` se trouve dans le dépôt GitOps, et l'annotation `runbook_url` de l'alerte pointe dessus. Il contient :
- ce que signifie l'alerte ;
- les **symptômes** ;
- les **vérifications** dans l'ordre (sonde, LocalStack, fonction, `terraform plan`, cluster), avec un tableau qui associe chaque message d'erreur à sa cause ;
- les **actions** pour chaque cause (DNS de LocalStack, dérive, URL de la sonde, `git revert`) ;
- **qui prévenir** et à quel moment : astreinte, responsable technique, responsable produit, puis toute l'équipe pour le post-mortem ;
- l'historique des incidents, avec celui du 2026-12-03.

**42 : le runbook affiché dans Gitea, à l'adresse du `runbook_url` de l'alerte**
![42](captures/42-runbook-orders-slo-gitea.png)

---

## Problèmes rencontrés et correctifs

| Problème | Cause | Correctif |
|---|---|---|
| Fausse dérive permanente sur `tags_all` | LocalStack 3.8 ne garde pas les étiquettes du flux Kinesis ni du mapping | `lifecycle { ignore_changes = [tags, tags_all] }` |
| `kube-prometheus-stack` resynchronisé en boucle | Le certificat des webhooks d'admission est régénéré à chaque rendu Helm | Webhooks désactivés dans `values/kube-prometheus-stack.yaml` |
| `ComparisonError … status.terminatingReplicas` | Argo CD 2.12 ne connaît pas ce champ de Kubernetes 1.33 et plus | Annotation `compare-options: ServerSideDiff=true` |
| API du cluster bloquée | Docker Desktop limité à 4 Go / 4 CPU pour toute la pile | Docker passé à 6 Go / 6 CPU |
| Degraded n'apparaissait qu'après 10 min | `progressDeadlineSeconds` vaut 600 s par défaut | Réglé à 60 s dans le Deployment |
| Volume Prometheus non appliqué malgré « Synced » | Effet de bord de `ServerSideDiff` : l'ajout de `storage` n'était pas vu comme un écart | Synchronisation lancée à la main une fois |
| `create-order` en 502 (incident réel, alerte déclenchée) | Le DNS de LocalStack renvoyait `127.0.0.1` pour `*.localhost.localstack.cloud` | Redémarrage de LocalStack, `terraform apply`, nouvelle URL poussée dans Git (214 s) |
