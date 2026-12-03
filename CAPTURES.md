# TD3 FlashTicket : captures justificatives

Chaque capture montre la sortie réelle d'une commande ou l'interface au moment du test. Elles sont classées dans l'ordre du TD et rattachées aux critères de la grille.

| Critère | Points | Captures | État |
|---|---|---|---|
| Terraform modulaire | 3 | 01 à 08 | ✅ |
| Reconstruction < 15 min | 3 | 09 à 11 | ✅ 88 s |
| GitOps (Synced, dérive, revert) | 3 | 15 à 32 | ✅ |
| Tableau RED et journaux | 2 | à venir | ⬜ |
| SLO et alerte déclenchée | 3 | à venir | ⬜ |
| Runbook et budget | 1 | à venir | ⬜ |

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

## Problèmes rencontrés et correctifs

| Problème | Cause | Correctif |
|---|---|---|
| Fausse dérive permanente sur `tags_all` | LocalStack 3.8 ne garde pas les étiquettes du flux Kinesis ni du mapping | `lifecycle { ignore_changes = [tags, tags_all] }` |
| `kube-prometheus-stack` resynchronisé en boucle | Le certificat des webhooks d'admission est régénéré à chaque rendu Helm | Webhooks désactivés dans `values/kube-prometheus-stack.yaml` |
| `ComparisonError … status.terminatingReplicas` | Argo CD 2.12 ne connaît pas ce champ de Kubernetes 1.33 et plus | Annotation `compare-options: ServerSideDiff=true` |
| API du cluster bloquée | Docker Desktop limité à 4 Go / 4 CPU pour toute la pile | Docker passé à 6 Go / 6 CPU |
| Degraded n'apparaissait qu'après 10 min | `progressDeadlineSeconds` vaut 600 s par défaut | Réglé à 60 s dans le Deployment |
