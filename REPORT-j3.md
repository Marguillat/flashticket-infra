# REPORT jour 3 : reproductible, déployé par Git, mesuré

Fil rouge FlashTicket. Toutes les captures sont dans [`captures/`](captures/), et [`CAPTURES.md`](CAPTURES.md) les détaille une par une.

## 1. Reconstruction depuis le code

L'infrastructure du jour 2 est entièrement décrite en Terraform dans `infra/` : modules `network`, `messaging` et `functions`, et environnement `envs/dev` qui pointe vers LocalStack. On a tout détruit, puis tout reconstruit.

| Étape | Durée |
|---|---|
| `terraform destroy` (23 ressources) | voir capture 09 |
| `terraform apply` (23 ressources) | **72 s** |
| Reconstruction complète, commande de test acceptée (HTTP 202) | **88 s** |
| Objectif | < 15 min |

Le `terraform plan` qui suit la reconstruction n'affiche aucun écart. Captures 09, 10 et 11.

## 2. GitOps avec Argo CD

Le dépôt `flashticket-gitops` est hébergé par un Gitea dans le cluster. Une app of apps (`argocd/root.yaml`) crée une Application par dossier, `observability` et `orders-probe`. Chacune est en synchronisation automatique avec `prune` et `selfHeal`.

- **Synced et Healthy** : les 6 Applications (capture 24).
- **Dérive** : `kubectl scale deployment orders-probe --replicas=3` est annulé par `selfHeal` en **8 s** (capture 28).
- **Retour arrière** : une image inexistante passe l'Application en Degraded (66 s). Un `git revert` la remet en Synced/Healthy en **7 s** (captures 29 à 32).

![Argo CD : Synced et Healthy](captures/24-argocd-applications-synced-healthy.png)

## 3. SLO et alerte

- **SLO** : 99,9 % des requêtes de la sonde `orders-probe` réussies, sur 30 jours glissants.
- **Alerte** : `OrdersBudgetBurnFast`. Elle se déclenche quand le taux d'erreur dépasse 14,4 × 0,1 % = **1,44 %** à la fois sur 1 h et sur 5 min, pendant 2 min. Labels : `severity: page`, `summary` et `runbook_url` vers `runbooks/orders-slo.md`.

L'alerte s'est déclenchée sur un **incident réel**. À 15:22, le DNS de LocalStack s'est mis à renvoyer `127.0.0.1` pour l'adresse de SQS, et `create-order` répondait 502. Le service a été rétabli à 15:48 (redémarrage de LocalStack, `terraform apply`, nouvelle URL poussée dans Git). Captures 38 à 41.

![Alerte déclenchée](captures/38-alerte-declenchee-prometheus-alertmanager.png)

## 4. Budget d'erreur

### Question : une panne de 10 minutes consomme quelle part du budget mensuel d'un SLO à 99,9 % ?

**Réponse : 23,1 % du budget mensuel.**

### Calcul détaillé

**Étape 1 : durée de la période**

$$30 \text{ jours} \times 24 \text{ h} \times 60 \text{ min} = 43\,200 \text{ min}$$

**Étape 2 : budget d'erreur**

Le SLO autorise 100 % − 99,9 % = **0,1 %** d'échec :

$$\text{budget} = 0{,}001 \times 43\,200 \text{ min} = 43{,}2 \text{ min}$$

**Étape 3 : part consommée par la panne**

Une panne totale (100 % d'erreurs) consomme le budget minute pour minute :

$$\frac{10 \text{ min}}{43{,}2 \text{ min}} = 0{,}2315 \approx \mathbf{23{,}1\ \%}$$

**Étape 4 : ce qui reste**

$$43{,}2 - 10 = 33{,}2 \text{ min, soit } 76{,}9\ \% \text{ du budget}$$

### Vérification en nombre de requêtes

La sonde envoie une requête toutes les 5 s, soit 12 requêtes par minute.

| Grandeur | Calcul | Résultat |
|---|---|---|
| Requêtes sur 30 jours | 12 × 43 200 | 518 400 |
| Échecs autorisés (0,1 %) | 0,001 × 518 400 | 518,4 |
| Échecs pendant 10 min de panne | 12 × 10 | 120 |
| Part du budget | 120 / 518,4 | **23,1 %** |

On obtient le même résultat : avec un débit constant, le budget en minutes et le budget en requêtes sont équivalents.

### Ce que ce chiffre veut dire

- **Taux de consommation pendant la panne** : 100 % d'erreurs / 0,1 % autorisé = **1 000 fois** le rythme prévu. À ce rythme, le budget du mois entier part en 43 min.
- **Marge** : il suffit de **4 pannes de 10 minutes** (4 × 23,1 % = 92,6 %) pour presque épuiser le budget du mois. La cinquième le dépasse.
- **Délai de détection** : avec 100 % d'erreurs, la condition sur 5 min est vraie tout de suite. La condition sur 1 h dépasse 1,44 % au bout de 0,0144 × 60 ≈ **52 s**. On ajoute le `for: 2m` et l'intervalle d'évaluation de 30 s : l'alerte se déclenche environ **3 min** après le début de la panne. À ce moment, 3 / 43,2 ≈ **7 %** du budget est déjà consommé.

### Application à l'incident réel du 2026-12-03

| | Valeur |
|---|---|
| Début des erreurs | 15:22:47 |
| Retour à la normale | ≈ 15:48 |
| Durée | ≈ 26 min, avec 100 % d'erreurs |
| Part du budget consommée | 26 / 43,2 ≈ **60 %** |
| Budget restant pour le mois | ≈ 17 min |

Le runbook prévoit qu'au-delà de 50 % de budget consommé, on gèle les mises en production non urgentes jusqu'au retour sous ce seuil.

### Limite constatée

La sonde envoie peu de requêtes (12 par minute). Sur 5 min, **une seule erreur représente 1 / 60 = 1,7 %**, déjà au-dessus du seuil de 1,44 %. Tant que la fenêtre d'1 h est chargée par un incident récent, un démarrage à froid un peu lent (délai de 3 s dépassé) suffit donc à rallumer l'alerte. On l'a observé à 16:04 et à 16:08. Deux pistes pour corriger :
- augmenter la fréquence de la sonde ;
- exiger un nombre minimal d'erreurs dans l'expression de l'alerte.

## 5. Runbook

[`flashticket-gitops/runbooks/orders-slo.md`](flashticket-gitops/runbooks/orders-slo.md) : symptômes, vérifications dans l'ordre, actions par cause, personnes à prévenir et historique des incidents. Capture 42.
