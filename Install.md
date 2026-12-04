Sur un autre poste, tout se refait depuis le dépôt, en une trentaine de minutes la première fois (surtout des téléchargements d'images). Ce qui ne voyage pas avec le dépôt est recréé au passage : l'état de LocalStack, le cluster, et le dépôt Gitea lui-même.

0. Prérequis sur le poste
   Docker Desktop, réglé à 6 Go de RAM et 6 CPU au minimum (Réglages > Resources). Avec 4 Go, le cluster se bloque.
   Outils : git, k3d, kubectl, terraform (≥ 1.5), Node 20 avec npm (pour construire create-order) et zip.
   Environ 15 Go de disque libre.
   Sous Windows, il faut passer par WSL2 : suivre poste/README.md. Vérification de l'outillage : bash poste/check-poste.sh --td 3
1. Récupérer le dépôt

git clone -b td-3 https://github.com/Marguillat/flashticket-infra.git
cd flashticket-infra 2. Construire les deux fonctions
Les zips ne sont pas dans Git, il faut les construire :

(cd functions/create-order && npm ci && npm run package)
(cd functions/process-order && zip -q -j ../process-order.zip handler.py) 3. LocalStack et Terraform

docker compose up -d
until curl -s localhost:4566/\_localstack/health | grep -q '"sqs": "available"'; do sleep 2; done

cd infra/envs/dev
terraform init
terraform apply -auto-approve # 23 ressources, environ 1 à 2 min
terraform output -raw create_order_url # NOTER cette URL
cd ../../.. 4. Cluster, Argo CD, Gitea et image de la sonde

make cluster # cluster k3d et DNS vers LocalStack
make argocd # Argo CD
make gitea # serveur Git dans le cluster
make image # construit la sonde et l'importe dans k3d 5. Créer le dépôt GitOps dans Gitea
Dans la branche, flashticket-gitops/ est un simple dossier : il faut en refaire un dépôt Git et le pousser dans Gitea.

a. Créer un compte Gitea. Choisis toi-même le mot de passe :

GITEA_PW='choisis-un-mot-de-passe'
kubectl -n gitea exec deploy/gitea -- gitea admin user create --admin \
 --username flashticket --password "$GITEA_PW" --email flashticket@example.local --must-change-password=false
b. Ouvrir l'accès à Gitea. Lance cette commande dans un terminal à part et laisse-le ouvert :

kubectl -n gitea port-forward svc/gitea 3000:3000
c. Créer le dépôt (vide) dans Gitea :

curl -u "flashticket:$GITEA_PW" -H 'content-type: application/json' \
 -d '{"name":"flashticket-gitops","private":false,"default_branch":"main"}' \
 http://localhost:3000/api/v1/user/repos
d. Mettre la nouvelle URL de la fonction, notée à l'étape 3. Ouvre flashticket-gitops/apps/orders-probe/deployment.yaml et remplace la valeur de TARGET_URL par cette URL.

e. Pousser le dossier dans Gitea :

cd flashticket-gitops
git init -b main && git add -A && git commit -m "flashticket-gitops"
git push "http://flashticket:$GITEA_PW@localhost:3000/flashticket/flashticket-gitops.git" main
f. Amorcer Argo CD. C'est la seule ressource appliquée à la main, l'app of apps crée tout le reste :

kubectl apply -f argocd/root.yaml
cd ..
Après 3 à 5 minutes, kubectl -n argocd get applications doit afficher les 6 Applications en Synced / Healthy.

6. Accéder aux interfaces
   Une commande port-forward par interface, chacune dans son propre terminal :

Outil Commande Adresse Identifiants
Argo CD kubectl -n argocd port-forward svc/argocd-server 8080:443 https://localhost:8080 admin / mot de passe donné par la commande ci-dessous
Grafana kubectl -n monitoring port-forward svc/kube-prometheus-stack-grafana 3001:80 http://localhost:3001/d/flashticket-red admin / flashticket-td3
Gitea (déjà lancé à l'étape 5) http://localhost:3000 flashticket / ton mot de passe
Alertmanager kubectl -n monitoring port-forward svc/kube-prometheus-stack-alertmanager 9093:9093 http://localhost:9093 aucun
Mot de passe Argo CD :

kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
Pièges connus
Après un redémarrage de Docker ou de LocalStack, LocalStack repart vide. Il faut :
relancer terraform apply ;
reporter la nouvelle URL dans deployment.yaml ;
faire git commit puis git push dans flashticket-gitops.
Si la sonde répond 502 avec ECONNREFUSED 127.0.0.1, c'est le DNS de LocalStack : suivre la section 3.1 du runbook flashticket-gitops/runbooks/orders-slo.md.
Si Prometheus n'a pas son volume (kubectl -n monitoring get pvc ne renvoie rien), lancer une fois « Sync » sur kube-prometheus-stack dans Argo CD.
Si tu veux, je peux mettre ce guide dans le dépôt, par exemple dans un INSTALL-td3.md sur la branche td-3.
