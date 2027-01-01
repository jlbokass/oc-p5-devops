AWS_PROFILE := lab-oc
AWS_REGION  := eu-north-1
MY_IP       ?= $(shell curl -s https://checkip.amazonaws.com)/32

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
	@echo "IP autorisee : $(MY_IP)"

# --- Exercice 1 : Terraform + Ansible ---
exo1-init: ## Exo 1 : initialise et valide Terraform
	cd exercice-1/terraform && terraform fmt -check && terraform init && terraform validate

exo1-plan: ## Exo 1 : simule le plan Terraform
	cd exercice-1/terraform && terraform plan -var="my_ip_cidr=$(MY_IP)"

exo1-apply: ## Exo 1 : provisionne l'instance EC2
	cd exercice-1/terraform && terraform apply -var="my_ip_cidr=$(MY_IP)"

exo1-ping: ## Exo 1 : teste la connexion Ansible (pong)
	cd exercice-1/ansible && ansible all -i hosts -m ping

exo1-deploy: ## Exo 1 : déploie Nginx et Angular via Ansible
	cd exercice-1/ansible && ansible-playbook -i hosts deploy.yml

exo1-destroy: ## Exo 1 : détruit l'infrastructure AWS
	cd exercice-1/terraform && terraform destroy -var="my_ip_cidr=$(MY_IP)"

# --- Exercice 2 : AWS OpenSearch (Stack ELK) ---
exo2-init: ## Exo 2 : initialise et valide Terraform
	cd exercice-2/aws && terraform fmt -check && terraform init && terraform validate

exo2-plan: ## Exo 2 : simule le plan OpenSearch
	cd exercice-2/aws && terraform plan -var="my_ip_cidr=$(MY_IP)"

exo2-apply: ## Exo 2 : déploie le domaine OpenSearch (~10-15 min)
	cd exercice-2/aws && terraform apply -var="my_ip_cidr=$(MY_IP)"

exo2-destroy: ## Exo 2 : détruit le domaine OpenSearch
	cd exercice-2/aws && terraform destroy -var="my_ip_cidr=$(MY_IP)"

# --- Exercice 3 : HAProxy & Haute disponibilité ---
exo3-init: ## Exo 3 : initialise et valide Terraform
	cd exercice-3/aws && terraform fmt -check && terraform init && terraform validate

exo3-plan: ## Exo 3 : simule le plan HAProxy + 2 webservers
	cd exercice-3/aws && terraform plan -var="my_ip_cidr=$(MY_IP)"

exo3-apply: ## Exo 3 : déploie HAProxy et les 2 serveurs web
	cd exercice-3/aws && terraform apply -var="my_ip_cidr=$(MY_IP)"

exo3-output: ## Exo 3 : affiche les sorties Terraform (URL, SSH, IPs)
	cd exercice-3/aws && terraform output

exo3-destroy: ## Exo 3 : détruit l'infrastructure HAProxy
	cd exercice-3/aws && terraform destroy -var="my_ip_cidr=$(MY_IP)"

# --- Audit & Nettoyage AWS ---
aws-check: ## Vérifie qu'aucune ressource facturable ne tourne
	@echo "--- Domaines OpenSearch ($(AWS_REGION)) ---"
	aws opensearch list-domain-names --profile $(AWS_PROFILE) --region $(AWS_REGION) --no-cli-pager
	@echo "--- Instances EC2 ($(AWS_REGION)) ---"
	aws ec2 describe-instances --profile $(AWS_PROFILE) --region $(AWS_REGION) \
	  --query "Reservations[].Instances[].[InstanceId,State.Name,InstanceType,Tags[?Key=='Name'].Value|[0]]" \
	  --output table --no-cli-pager
	@echo "--- Volumes EBS ($(AWS_REGION)) ---"
	aws ec2 describe-volumes --profile $(AWS_PROFILE) --region $(AWS_REGION) \
	  --query "Volumes[].[VolumeId,State,Size]" \
	  --output table --no-cli-pager
	@echo "--- Elastic IPs ($(AWS_REGION)) ---"
	aws ec2 describe-addresses --profile $(AWS_PROFILE) --region $(AWS_REGION) \
	  --query "Addresses[].[PublicIp,AllocationId,AssociationId]" \
	  --output table --no-cli-pager

aws-costs: ## Affiche les coûts AWS du mois de décembre 2026
	aws ce get-cost-and-usage --profile $(AWS_PROFILE) \
	  --time-period Start=2026-12-01,End=2026-12-25 \
	  --granularity MONTHLY --metrics "UnblendedCost" \
	  --group-by Type=DIMENSION,Key=SERVICE Type=DIMENSION,Key=REGION \
	  --query "ResultsByTime[0].Groups[].[Keys[0],Keys[1],Metrics.UnblendedCost.Amount]" \
	  --output table --no-cli-pager


