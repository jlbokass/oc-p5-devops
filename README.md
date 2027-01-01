# AWS infrastructure, log analysis and failover

OpenClassrooms DevOps · Project 5

Three independent AWS labs explore how to deploy a web application, investigate HTTP traffic and keep serving requests when a backend fails. Each lab has its own Terraform state. You can run them separately.

| Lab | What to inspect | AWS region |
| --- | --- | --- |
| 1 · Application deployment | [Terraform](exercice-1/terraform/main.tf) provisions EC2. [Ansible](exercice-1/ansible/deploy.yml) installs Nginx and deploys a compiled Angular app. | Paris (`eu-west-3`) |
| 2 · Log analysis | [Terraform](exercice-2/aws/main.tf) provisions EC2 and Amazon OpenSearch Service running Elasticsearch 7.10. [Logstash](exercice-2/logstash/logstash.conf) parses Nginx logs for Kibana. | Paris (`eu-west-3`) |
| 3 · Backend failover | [Terraform](exercice-3/aws/main.tf) provisions three EC2 instances. [HAProxy](exercice-3/aws/haproxy.cfg) checks two Docker backends and distributes HTTP requests. | Stockholm (`eu-north-1`) |

## Before you deploy

Run [Makefile](Makefile) commands from the repository root. Start with `make help` to explore the targets without AWS credentials.

- Install GNU Make, Git, curl, OpenSSH, Terraform 1.6+, AWS CLI and Ansible.
- Configure the AWS profile `lab-oc` used by the Terraform providers. The labs assume a default VPC and subnets with public connectivity.
- Use matching private and public SSH keys. Labs 1 and 2 expect `~/.ssh/aws_lab_p5` and its `.pub` file. Lab 3 uses `~/.ssh/oc-p5-key` and its `.pub` file.
- Keep private keys, local inventories and Terraform state out of Git. Retain the state locally until cleanup.

```bash
make check-env
```

Check the AWS account and public IPv4 address shown. Make detects the address for SSH access. If needed, supply your own IPv4 CIDR with `MY_IP` on both plan and apply.

**AWS resources can incur charges.** Each `init` target checks formatting, initializes Terraform and validates the configuration. Review the plan before applying. Each apply computes a fresh plan and asks for confirmation.

## 1. Deploy Angular with Ansible

```bash
make exo1-init
make exo1-plan
make exo1-apply
```

Copy [hosts.example](exercice-1/ansible/hosts.example) to `exercice-1/ansible/hosts`. Replace `<PUBLIC_IP>` with the Terraform `public_ip` output and check the SSH key path.

```bash
make exo1-ping
make exo1-deploy
curl -I "http://$(terraform -chdir=exercice-1/terraform output -raw public_ip)/"
```

Look for `pong`, then open the URL in a browser and confirm the Angular app loads. Run `make exo1-deploy` again with unchanged sources and inspect the play recap for unexpected changes.

## 2. Explore Nginx traffic in Kibana

```bash
make exo2-init
make exo2-plan
make exo2-apply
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
make exo3-init
make exo3-plan
make exo3-apply
make exo3-output
```

Terraform installs HAProxy and starts the web containers. Follow the [configuration and failover guide](exercice-3/README.md#2-configure-haproxy) to set the current private IPs, validate the configuration and test recovery. The IPs in the saved configuration belong to a previous deployment.

Verify that requests alternate between backends, then stop one container. Once HAProxy marks it down, only the healthy backend should respond. Restart the container and check that both return to rotation. The single HAProxy instance remains a point of failure.

## Clean up

Save your evidence first. Run **only the destroy target for the lab you want to remove** and review Terraform’s confirmation prompt.

| Lab | Cleanup command |
| --- | --- |
| Angular | `make exo1-destroy` |
| Log analysis | `make exo2-destroy` |
| HAProxy | `make exo3-destroy` |

Check both regions if you used all three labs.

```bash
make aws-check AWS_REGION=eu-west-3
make aws-check AWS_REGION=eu-north-1
```

These checks list OpenSearch domains, EC2 instances, EBS volumes and Elastic IPs in one region at a time. They cannot establish a zero balance. The current `make aws-costs` query uses a fixed December 2026 date range.
