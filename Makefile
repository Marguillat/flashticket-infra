# Raccourcis du TD3.
CLUSTER ?= flashticket

image:   ## construit la sonde et l'importe dans k3d
	docker build -t orders-probe:td3 orders-probe
	k3d image import orders-probe:td3 -c $(CLUSTER)

cluster: ## crée le cluster k3d
	k3d cluster create $(CLUSTER) --agents 1
	$(MAKE) dns

dns:     ## pods -> LocalStack : *.localhost.localstack.cloud résout vers host.k3d.internal
	kubectl apply -f k3d/coredns-localstack.yaml
	kubectl -n kube-system rollout restart deploy/coredns
	kubectl -n kube-system rollout status deploy/coredns --timeout=120s

argocd:  ## installe Argo CD (manifestes officiels)
	kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
	kubectl apply -n argocd --server-side -f argocd/install.yaml
	kubectl -n argocd rollout status deploy/argocd-server --timeout=300s
	@echo "Mot de passe admin : kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"

gitea:   ## serveur Git dans le cluster (dépôt flashticket-gitops)
	kubectl apply -f k3d/gitea.yaml
	kubectl -n gitea rollout status deploy/gitea --timeout=300s

smoke:   ## vérifie une commande de bout en bout après reconstruction ou restauration
	./scripts/smoke.sh

.PHONY: image cluster dns argocd gitea smoke
