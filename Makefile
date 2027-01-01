AWS_PROFILE := lab-oc
AWS_REGIONS ?= eu-west-3 eu-north-1

# Résolution unique par commande. MY_IP peut fournir une IPv4/32 explicite.
define resolve_ip
set -e; \
if [ "$${MY_IP+x}" = x ]; then \
  cidr="$$MY_IP"; \
else \
  ip=$$(curl -4fsS --max-time 10 https://checkip.amazonaws.com) || { echo "IPv4 introuvable" >&2; exit 1; }; \
  cidr="$$ip/32"; \
fi; \
printf '%s\n' "$$cidr" | awk -F '[.]' ' \
  NR != 1 || NF != 4 || !sub("/32$$", "", $$4) { exit 1 } \
  { for (i=1; i<=4; i++) if ($$i !~ /^(0|[1-9][0-9]?[0-9]?)$$/ || $$i+0 > 255) exit 1 }' \
  || { echo "IPv4 invalide, format attendu x.x.x.x/32" >&2; exit 1; };
endef

.DEFAULT_GOAL := help

.PHONY: help check-env \
        exo1-init exo1-plan exo1-apply exo1-ping exo1-deploy exo1-destroy \
        exo2-init exo2-plan exo2-apply exo2-destroy \
        exo3-init exo3-plan exo3-apply exo3-output exo3-destroy \
        aws-check aws-costs

help: ## Affiche la liste des commandes disponibles
	@echo "Commandes disponibles pour oc-p5-devops :"
	@grep -E '^[a-zA-Z0-9_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}'

check-env: ## Vérifie les CLI, le profil AWS et ton IP publique
	@git --version && terraform --version && ansible --version && aws --version
	@aws sts get-caller-identity --profile $(AWS_PROFILE) --no-cli-pager
	@$(resolve_ip) echo "IP autorisee : $$cidr"

# --- Exercice 1 : Terraform + Ansible ---
exo1-init: ## Exo 1 : initialise et valide Terraform
	cd exercice-1/terraform && terraform fmt -check && terraform init && terraform validate

exo1-plan: ## Exo 1 : simule le plan Terraform
	@$(resolve_ip) cd exercice-1/terraform && terraform plan -var="my_ip_cidr=$$cidr"

exo1-apply: ## Exo 1 : provisionne l'instance EC2
	@$(resolve_ip) cd exercice-1/terraform && terraform apply -var="my_ip_cidr=$$cidr"

exo1-ping: ## Exo 1 : teste la connexion Ansible (pong)
	cd exercice-1/ansible && ansible all -i hosts -m ping

exo1-deploy: ## Exo 1 : déploie Nginx et Angular via Ansible
	cd exercice-1/ansible && ansible-playbook -i hosts deploy.yml

exo1-destroy: ## Exo 1 : détruit l'infrastructure AWS
	@$(resolve_ip) cd exercice-1/terraform && terraform destroy -var="my_ip_cidr=$$cidr"

# --- Exercice 2 : AWS OpenSearch (Stack ELK) ---
exo2-init: ## Exo 2 : initialise et valide Terraform
	cd exercice-2/aws && terraform fmt -check && terraform init && terraform validate

exo2-plan: ## Exo 2 : simule le plan OpenSearch
	@$(resolve_ip) cd exercice-2/aws && terraform plan -var="my_ip_cidr=$$cidr"

exo2-apply: ## Exo 2 : déploie le domaine OpenSearch (~10-15 min)
	@$(resolve_ip) cd exercice-2/aws && terraform apply -var="my_ip_cidr=$$cidr"

exo2-destroy: ## Exo 2 : détruit le domaine OpenSearch
	@$(resolve_ip) cd exercice-2/aws && terraform destroy -var="my_ip_cidr=$$cidr"

# --- Exercice 3 : HAProxy & Haute disponibilité ---
exo3-init: ## Exo 3 : initialise et valide Terraform
	cd exercice-3/aws && terraform fmt -check && terraform init && terraform validate

exo3-plan: ## Exo 3 : simule le plan HAProxy + 2 webservers
	@$(resolve_ip) cd exercice-3/aws && terraform plan -var="my_ip_cidr=$$cidr"

exo3-apply: ## Exo 3 : déploie HAProxy et les 2 serveurs web
	@$(resolve_ip) cd exercice-3/aws && terraform apply -var="my_ip_cidr=$$cidr"

exo3-output: ## Exo 3 : affiche les sorties Terraform (URL, SSH, IPs)
	cd exercice-3/aws && terraform output

exo3-destroy: ## Exo 3 : détruit l'infrastructure HAProxy
	@$(resolve_ip) cd exercice-3/aws && terraform destroy -var="my_ip_cidr=$$cidr"

# --- Audit & Nettoyage AWS ---
aws-check: ## Liste les ressources du lab à Paris et Stockholm
	@set -e; for region in $(AWS_REGIONS); do \
		echo "--- Domaines OpenSearch ($$region) ---"; \
		aws opensearch list-domain-names --profile $(AWS_PROFILE) --region $$region --no-cli-pager; \
		echo "--- Instances EC2 ($$region) ---"; \
		aws ec2 describe-instances --profile $(AWS_PROFILE) --region $$region \
		  --query "Reservations[].Instances[].[InstanceId,State.Name,InstanceType,Tags[?Key=='Name'].Value|[0]]" \
		  --output table --no-cli-pager; \
		echo "--- Volumes EBS ($$region) ---"; \
		aws ec2 describe-volumes --profile $(AWS_PROFILE) --region $$region \
		  --query "Volumes[].[VolumeId,State,Size]" \
		  --output table --no-cli-pager; \
		echo "--- Elastic IPs ($$region) ---"; \
		aws ec2 describe-addresses --profile $(AWS_PROFILE) --region $$region \
		  --query "Addresses[].[PublicIp,AllocationId,AssociationId]" \
		  --output table --no-cli-pager; \
	done

aws-costs: ## Coûts du compte depuis le début du mois UTC, aujourd’hui inclus
	@set -e; \
	start=$$(date -u +%Y-%m-01); \
	end=$$(date -u -v+1d +%F 2>/dev/null || date -u -d tomorrow +%F); \
	aws ce get-cost-and-usage --region us-east-1 --profile $(AWS_PROFILE) \
	  --time-period "Start=$$start,End=$$end" \
	  --granularity MONTHLY --metrics "UnblendedCost" \
	  --group-by Type=DIMENSION,Key=SERVICE Type=DIMENSION,Key=REGION \
	  --query "ResultsByTime[0].Groups[].[Keys[0],Keys[1],Metrics.UnblendedCost.Amount]" \
	  --output table --no-cli-pager
