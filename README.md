# AWS infrastructure, log analysis and failover

OpenClassrooms DevOps · Project 5

Three independent AWS labs explore how to deploy a web application, investigate HTTP traffic and keep serving requests when a backend fails. Each lab has its own Terraform state. You can run them separately.

| Lab | What to inspect | AWS region |
| --- | --- | --- |
| 1 · Application deployment | [Terraform](exercice-1/terraform/main.tf) provisions EC2. [Ansible](exercice-1/ansible/deploy.yml) installs Nginx and deploys a compiled Angular app. | Paris (`eu-west-3`) |
| 2 · Log analysis | [Terraform](exercice-2/aws/main.tf) provisions EC2 and Amazon OpenSearch Service running Elasticsearch 7.10. [Logstash](exercice-2/logstash/logstash.conf) parses Nginx logs for Kibana. | Paris (`eu-west-3`) |
| 3 · Backend failover | [Terraform](exercice-3/aws/main.tf) provisions three EC2 instances. [HAProxy](exercice-3/aws/haproxy.cfg) checks two Docker backends and distributes HTTP requests. | Stockholm (`eu-north-1`) |

## Before you deploy

Run the commands below from the repository root in the same shell. The [Makefile](Makefile) provides optional shortcuts for repeat runs.

- Install Git, curl, OpenSSH, Terraform 1.6+, AWS CLI and Ansible.
- Configure the AWS profile `lab-oc` used by the Terraform providers. The labs assume a default VPC and subnets with public connectivity.
- Use matching private and public SSH keys. Labs 1 and 2 expect `~/.ssh/aws_lab_p5` and its `.pub` file. Lab 3 uses `~/.ssh/oc-p5-key` and its `.pub` file.
- Keep private keys, local inventories and Terraform state out of Git. Retain the state locally until cleanup.

```bash
aws sts get-caller-identity --profile lab-oc
curl -4fsS --max-time 10 https://checkip.amazonaws.com
```

Check the account and IPv4 address. Replace the example below with your own address. Terraform reads `TF_VAR_my_ip_cidr` as the input variable `my_ip_cidr`. The `/32` limits the rule to one address.

```bash
export TF_VAR_my_ip_cidr="192.0.2.10/32"
```

**AWS resources can incur charges.** Run each step separately. Check formatting, initialize the provider, validate the configuration and review the plan. Each apply computes a fresh plan and asks for confirmation.

## 1. Deploy Angular with Ansible

```bash
terraform -chdir=exercice-1/terraform fmt -check
terraform -chdir=exercice-1/terraform init
terraform -chdir=exercice-1/terraform validate
terraform -chdir=exercice-1/terraform plan
terraform -chdir=exercice-1/terraform apply
terraform -chdir=exercice-1/terraform output
```

Copy [hosts.example](exercice-1/ansible/hosts.example) to `exercice-1/ansible/hosts`. Replace `<PUBLIC_IP>` with the Terraform `public_ip` output and check the SSH key path.

```bash
ansible all -i exercice-1/ansible/hosts -m ping
ansible-playbook -i exercice-1/ansible/hosts exercice-1/ansible/deploy.yml
curl -I "http://$(terraform -chdir=exercice-1/terraform output -raw public_ip)/"
```

Look for `pong`, then open the URL in a browser and confirm the Angular app loads. Run `ansible-playbook -i exercice-1/ansible/hosts exercice-1/ansible/deploy.yml` again with unchanged sources and inspect the play recap for unexpected changes.

## 2. Explore Nginx traffic in Kibana

```bash
terraform -chdir=exercice-2/aws fmt -check
terraform -chdir=exercice-2/aws init
terraform -chdir=exercice-2/aws validate
terraform -chdir=exercice-2/aws plan
terraform -chdir=exercice-2/aws apply
terraform -chdir=exercice-2/aws output
```

The apply step creates the infrastructure. Install Logstash separately on the EC2 host identified by `logstash_public_ip`.

1. Copy the [sample log](exercice-2/samples/nginx-access.log) to `/usr/share/logstash/data/nginx-access.log` on the host. Give Logstash read access.
2. Copy the [pipeline](exercice-2/logstash/logstash.conf) to the host. Set `ES_URL` in the Logstash process environment to the `elasticsearch` output prefixed with `https://`. Start Logstash with that pipeline.
3. Open Kibana using the `kibana` output. Select the `nginx-access` index, use `@timestamp` as the time field and select the dates in the sample log.
4. Save the dashboard and four screenshots covering the full dashboard, HTTP methods (donut), total bytes sent per 12 hours and the top five URLs (stacked counts per 12 hours).

**Check the import.** The source contains 14,496 lines, including six empty requests. Inspect parsing failures before comparing counts. The file input uses `sincedb_path => "/dev/null"`, so restarting Logstash can replay the file and inflate totals.

## 3. Test backend failover

```bash
terraform -chdir=exercice-3/aws fmt -check
terraform -chdir=exercice-3/aws init
terraform -chdir=exercice-3/aws validate
terraform -chdir=exercice-3/aws plan
terraform -chdir=exercice-3/aws apply
terraform -chdir=exercice-3/aws output
```

Terraform installs HAProxy and starts the web containers. Follow the [configuration and failover guide](exercice-3/README.md#2-configure-haproxy) to set the current private IPs, validate the configuration and test recovery. The IPs in the saved configuration belong to a previous deployment.

Verify that requests alternate between backends, then stop one container. Once HAProxy marks it down, only the healthy backend should respond. Restart the container and check that both return to rotation. The single HAProxy instance remains a point of failure.

## Clean up

Save your evidence first. Run **only the destroy command for the lab you want to remove** and review Terraform’s confirmation prompt.

| Lab | Cleanup command |
| --- | --- |
| Angular | `terraform -chdir=exercice-1/terraform destroy` |
| Log analysis | `terraform -chdir=exercice-2/aws destroy` |
| HAProxy | `terraform -chdir=exercice-3/aws destroy` |

Check both regions if you used all three labs.

```bash
for region in eu-west-3 eu-north-1; do
  echo "$region"
  aws opensearch list-domain-names --profile lab-oc --region "$region"
  aws ec2 describe-instances --profile lab-oc --region "$region" --query 'Reservations[].Instances[].[InstanceId,State.Name]'
  aws ec2 describe-volumes --profile lab-oc --region "$region" --query 'Volumes[].[VolumeId,State]'
  aws ec2 describe-addresses --profile lab-oc --region "$region" --query 'Addresses[].PublicIp'
done
```

This inventory covers four resource types. To review account-wide costs by service and region for the current UTC month, use Cost Explorer. The end date is exclusive, so use tomorrow to include today. The first date command for tomorrow works on macOS and the fallback works on Linux.

```bash
start=$(date -u +%Y-%m-01)
end=$(date -u -v+1d +%F 2>/dev/null || date -u -d tomorrow +%F)
aws ce get-cost-and-usage --profile lab-oc --region us-east-1 \
  --time-period "Start=$start,End=$end" --granularity MONTHLY \
  --metrics UnblendedCost --group-by Type=DIMENSION,Key=SERVICE Type=DIMENSION,Key=REGION \
  --query 'ResultsByTime[0].Groups[].[Keys[0],Keys[1],Metrics.UnblendedCost.Amount]' --output table
```
