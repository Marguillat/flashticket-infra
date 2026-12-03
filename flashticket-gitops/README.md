# flashticket-gitops

Source de vérité du cluster k3d `flashticket`. Argo CD lit ce dépôt et applique chaque dossier de `apps/` par une Application.

| Chemin | Contenu |
|---|---|
| `apps/observability/` | Pile d'observation : Prometheus, Alertmanager, Grafana, Loki, Collecteur OpenTelemetry |
| `apps/orders-probe/` | Sonde synthétique qui appelle create-order (Namespace, Deployment, Service, ServiceMonitor) |
| `argocd/root.yaml` | App of apps : seule ressource appliquée à la main, elle crée les Applications de `argocd/apps/` |
| `argocd/apps/` | Une Application par dossier de `apps/` (synchronisation automatique, prune, selfHeal) |
| `runbooks/` | Runbooks des alertes (`orders-slo.md` pour `OrdersBudgetBurnFast`) |
| `values/` | Valeurs Helm de la pile d'observation |

Adresse lue par Argo CD : `http://gitea.gitea.svc:3000/flashticket/flashticket-gitops.git`

Aucune modification à la main dans le cluster : toute modification passe par un commit ici.

Amorçage : `kubectl apply -f argocd/root.yaml`
