# AWS infrastructure, log analysis and failover

OpenClassrooms DevOps · Project 5

Three independent AWS labs explore how to deploy a web application, investigate HTTP traffic and keep serving requests when a backend fails. Each lab has its own Terraform state. You can run them separately.

| Lab | What to inspect | AWS region |
| --- | --- | --- |
| 1 · Application deployment | [Terraform](exercice-1/terraform/main.tf) provisions EC2. [Ansible](exercice-1/ansible/deploy.yml) installs Nginx and deploys a compiled Angular app. | Paris (`eu-west-3`) |
| 2 · Log analysis | [Terraform](exercice-2/aws/main.tf) provisions EC2 and Amazon OpenSearch Service running Elasticsearch 7.10. [Logstash](exercice-2/logstash/logstash.conf) parses Nginx logs for Kibana. | Paris (`eu-west-3`) |
| 3 · Backend failover | [Terraform](exercice-3/aws/main.tf) provisions three EC2 instances. [HAProxy](exercice-3/aws/haproxy.cfg) checks two Docker backends and distributes HTTP requests. | Stockholm (`eu-north-1`) |

## Before you deploy

Start each lab from the repository root. Run one command at a time. The [Makefile](Makefile) is optional.

- Install Git, curl, OpenSSH, Terraform 1.6+, AWS CLI and Ansible.
- Configure the AWS profile `lab-oc` used by the Terraform providers. The labs assume a default VPC and subnets with public connectivity.
- Use matching private and public SSH keys. Labs 1 and 2 expect `~/.ssh/aws_lab_p5` and its `.pub` file. Lab 3 uses `~/.ssh/oc-p5-key` and its `.pub` file.
- Keep private keys, local inventories and Terraform state out of Git. Retain the state locally until cleanup.

```bash
aws sts get-caller-identity --profile lab-oc
curl -4 https://checkip.amazonaws.com
```

Check the AWS account. When Terraform asks for `my_ip_cidr`, enter your public IPv4 address followed by `/32`. For example, if curl returns `192.0.2.10`, enter `192.0.2.10/32`.

**AWS resources can incur charges.** Review the changes in `terraform plan` before running `terraform apply`.

## 1. Deploy Angular with Ansible

From the repository root, open the Terraform directory and check the configuration.

```bash
cd exercice-1/terraform
terraform fmt
terraform init
terraform validate
terraform plan
```

If the plan matches the resources you expect, create them. Use `show` to inspect the state and `output` to find the server IP.

```bash
terraform apply
terraform show
terraform output
```

Switch to the Ansible directory. On your first run, create the inventory from the example.

```bash
cd ../ansible
cp -i hosts.example hosts
```

Edit `hosts`. Replace `<PUBLIC_IP>` with the value of `public_ip` and check the SSH key path.

```bash
ansible all -i hosts -m ping
```

Once you see `pong`, deploy the application.

```bash
ansible-playbook -i hosts deploy.yml
```

Open the server IP over HTTP in your browser. Check that Angular loads. Run the playbook again and check whether the recap shows `changed=0`.

## 2. Explore Nginx traffic in Kibana

From the repository root, prepare the OpenSearch domain and the Logstash server.

```bash
cd exercice-2/aws
terraform fmt
terraform init
terraform validate
terraform plan
```

Review the plan, then create the resources and display their addresses.

```bash
terraform apply
terraform output
```

The apply step creates the infrastructure. Install Logstash separately on the EC2 host identified by `logstash_public_ip`.

1. Copy the [sample log](exercice-2/samples/nginx-access.log) to `/usr/share/logstash/data/nginx-access.log` on the host. Give Logstash read access.
2. Copy the [pipeline](exercice-2/logstash/logstash.conf) to the host. Set `ES_URL` in the Logstash process environment to the `elasticsearch` output prefixed with `https://`. Start Logstash with that pipeline.
3. Open Kibana using the `kibana` output. Select the `nginx-access` index, use `@timestamp` as the time field and select the dates in the sample log.
4. Save the dashboard and four screenshots covering the full dashboard, HTTP methods (donut), total bytes sent per 12 hours and the top five URLs (stacked counts per 12 hours).

**Check the import.** The source contains 14,496 lines, including six empty requests. Inspect parsing failures before comparing counts. The file input uses `sincedb_path => "/dev/null"`, so restarting Logstash can replay the file and inflate totals.

## 3. Test backend failover

Start with the [HAProxy walkthrough](exercice-3/README.md#1-provision-infrastructure-with-terraform). It covers the three EC2 instances, proxy configuration and recovery test.

Verify that requests alternate between backends, then stop one container. Once HAProxy marks it down, only the healthy backend should respond. Restart the container and check that both return to rotation. The single HAProxy instance remains a point of failure.

## Clean up

Save your evidence before removing any resources. From the repository root, choose the directory for the lab you want to remove.

| Lab | Command |
| --- | --- |
| Angular | `cd exercice-1/terraform` |
| Log analysis | `cd exercice-2/aws` |
| HAProxy | `cd exercice-3/aws` |

Check which resources Terraform tracks in that directory.

```bash
terraform state list
```

When you are ready to remove them, run the command below and review the list before confirming.

```bash
terraform destroy
```

In the AWS console, check Paris for labs 1 and 2 and Stockholm for lab 3. Check EC2 instances, volumes, Elastic IPs and OpenSearch domains. Review costs in Cost Explorer.
