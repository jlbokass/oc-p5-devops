# Exercise 3 – High Availability and Load Balancing with HAProxy

This exercise deploys a high-availability web architecture on **AWS EC2** using **Terraform** and **HAProxy**. A single load balancer sits in front of two identical `nginxdemos/hello` web server instances, distributes HTTP traffic in round-robin mode, monitors backend health, and automatically routes around failures.

## Architecture

- **1 × Load Balancer (`oc-p5-haproxy`)**: Ubuntu 22.04 LTS (`t3.micro`) running **HAProxy** on port `80`
- **2 × Web Servers (`oc-p5-web-0`, `oc-p5-web-1`)**: Ubuntu 22.04 LTS (`t3.micro`) running Docker and the `nginxdemos/hello` container on port `80`
- **Security Group (`oc-p5-haproxy-sg`)**:
  - Inbound SSH (`22/tcp`) restricted to your public IP (`my_ip_cidr`)
  - Inbound HTTP (`80/tcp`) open publicly (`0.0.0.0/0`)
  - Outbound traffic allowed for package installation and Docker image pulls
- **Region & Profile**: `eu-north-1` (Stockholm) using AWS CLI profile `lab-oc`
- **SSH Key**: managed outside Terraform (`~/.ssh/oc-p5-key` / `aws_key_pair.lab_key`)

## Folder Structure

```text
exercice-3/
├── README.md
└── aws/
    ├── main.tf
    ├── install-webserver.sh
    └── haproxy.cfg
```

## Prerequisites

- Terraform `>= 1.6.0`
- AWS CLI configured with the `lab-oc` profile
- Local Ed25519 SSH key pair at `~/.ssh/oc-p5-key` and `~/.ssh/oc-p5-key.pub`

If you need to generate the SSH key pair:

```bash
ssh-keygen -t ed25519 -f ~/.ssh/oc-p5-key -C "oc-p5-devops"
chmod 600 ~/.ssh/oc-p5-key
```

## Usage

### 1. Provision Infrastructure with Terraform

```bash
cd exercice-3/aws
terraform init
MY_IP="$(curl -s [https://checkip.amazonaws.com](https://checkip.amazonaws.com))/32"
terraform plan -var="my_ip_cidr=${MY_IP}"
terraform apply -var="my_ip_cidr=${MY_IP}"
```

Terraform outputs:
- `haproxy_http`: public URL of the load balancer
- `haproxy_ssh`: SSH command for `oc-p5-haproxy`
- `webserver_private_ips`: private IPs of `oc-p5-web-0` and `oc-p5-web-1` (used in `haproxy.cfg` so backend traffic stays inside the VPC)
- `webserver_ssh`: SSH commands for both web servers

### 2. Configure HAProxy

Connect to `oc-p5-haproxy` via SSH, back up `/etc/haproxy/haproxy.cfg`, and add the `frontend` and `backend` sections with HTTP health checks:

```haproxy
frontend http_front
    bind *:80
    mode http
    default_backend http_back

backend http_back
    mode http
    balance roundrobin
    option httpchk GET /
    http-check expect status 200
    server oc-p5-web-0 <WEB_0_PRIVATE_IP>:80 check inter 2s fall 3 rise 2
    server oc-p5-web-1 <WEB_1_PRIVATE_IP>:80 check inter 2s fall 3 rise 2
```

Health check parameters:
- `option httpchk GET /` & `http-check expect status 200`: verifies that the backend responds with HTTP `200 OK`
- `inter 2s`: checks every 2 seconds
- `fall 3`: marks a server `DOWN` after 3 consecutive failures (~6s)
- `rise 2`: marks a server `UP` again after 2 consecutive successes (~4s)

Validate and restart HAProxy:

```bash
sudo haproxy -c -f /etc/haproxy/haproxy.cfg
sudo systemctl restart haproxy
sudo systemctl status haproxy --no-pager
```

### 3. Verify Load Balancing & Failover

Check round-robin distribution (note the non-breaking space `&nbsp;` in `nginxdemos/hello` HTML):

```bash
for i in {1..4}; do
  curl -s http://<HAPROXY_PUBLIC_DNS> | grep -iE "Server&nbsp;name"
  echo "---"
done
```

Expected behavior:
- **Normal operation**: responses alternate between the two container hostnames.
- **Failover test**: stop the container on `oc-p5-web-0` (`sudo docker stop <CONTAINER_ID>`). After ~6 seconds, all requests are routed to `oc-p5-web-1` with no HTTP errors.
- **Recovery test**: restart the container (`sudo docker start <CONTAINER_ID>`). After ~4 seconds, HAProxy automatically brings `oc-p5-web-0` back into rotation.

### 4. Retrieve Deliverable (`haproxy.cfg`)

```bash
scp -i ~/.ssh/oc-p5-key -o IdentitiesOnly=yes \
  ubuntu@<HAPROXY_PUBLIC_DNS>:/etc/haproxy/haproxy.cfg ./haproxy.cfg
```

### 5. Clean Up AWS Resources

```bash
terraform destroy -var="my_ip_cidr=$(curl -s [https://checkip.amazonaws.com](https://checkip.amazonaws.com))/32"
```

## Naming & Security Alignment

Compared to the original starter-kit:
- Replaced `us-east-1` with `eu-north-1` (`lab-oc` profile) and dynamic Ubuntu 22.04 AMI lookup.
- Replaced generated TLS keys (`tls_private_key`, which stored private keys in `terraform.tfstate`) with a local SSH key managed outside Terraform.
- Restricted SSH ingress (`22/tcp`) to `var.my_ip_cidr` instead of `0.0.0.0/0`.
- Standardized resource names and tags using the `oc-p5-*` prefix and `Project = "OpenClassrooms-P5"`.
- Configured HAProxy to reach backends via their private VPC IPs.