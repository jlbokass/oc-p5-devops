terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region  = "eu-north-1"
  profile = "lab-oc"
}

variable "my_ip_cidr" {
  type        = string
  description = "Public IP in x.x.x.x/32 format to restrict SSH access"
}

variable "ssh_public_key_path" {
  type        = string
  default     = "~/.ssh/oc-p5-key.pub"
  description = "Path to the local SSH public key"
}

variable "ssh_private_key_path" {
  type        = string
  default     = "~/.ssh/oc-p5-key"
  description = "Path to the local SSH private key"
}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "aws_key_pair" "lab_key" {
  key_name   = "oc-p5-exo3-key"
  public_key = file(pathexpand(var.ssh_public_key_path))

  tags = {
    Name    = "oc-p5-exo3-key"
    Project = "OpenClassrooms-P5"
  }
}

resource "aws_security_group" "haproxy_sg" {
  name        = "oc-p5-haproxy-sg"
  description = "Allow restricted SSH and public HTTP"

  ingress {
    description = "SSH restricted to local IP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }

  ingress {
    description = "HTTP public access"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Outbound traffic for apt and Docker"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "oc-p5-haproxy-sg"
    Project = "OpenClassrooms-P5"
  }
}

resource "aws_instance" "webserver" {
  count                  = 2
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = "t3.micro"
  vpc_security_group_ids = [aws_security_group.haproxy_sg.id]
  key_name               = aws_key_pair.lab_key.key_name

  tags = {
    Name    = "oc-p5-web-${count.index}"
    Project = "OpenClassrooms-P5"
  }

  connection {
    type        = "ssh"
    user        = "ubuntu"
    private_key = file(pathexpand(var.ssh_private_key_path))
    host        = self.public_ip
  }

  provisioner "remote-exec" {
    script = "./install-webserver.sh"
  }
}

resource "aws_instance" "haproxy" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = "t3.micro"
  vpc_security_group_ids = [aws_security_group.haproxy_sg.id]
  key_name               = aws_key_pair.lab_key.key_name

  tags = {
    Name    = "oc-p5-haproxy"
    Project = "OpenClassrooms-P5"
  }

  connection {
    type        = "ssh"
    user        = "ubuntu"
    private_key = file(pathexpand(var.ssh_private_key_path))
    host        = self.public_ip
  }

  provisioner "remote-exec" {
    inline = [
      "sudo apt-get update -y",
      "sudo apt-get install -y haproxy",
    ]
  }
}

output "haproxy_http" {
  value = "http://${aws_instance.haproxy.public_dns}"
}

output "haproxy_ssh" {
  value = "ssh -i ${var.ssh_private_key_path} -o IdentitiesOnly=yes ubuntu@${aws_instance.haproxy.public_dns}"
}

output "webserver_private_ips" {
  value = { for i in aws_instance.webserver : i.tags.Name => i.private_ip }
}

output "webserver_ssh" {
  value = { for i in aws_instance.webserver : i.tags.Name => "ssh -i ${var.ssh_private_key_path} -o IdentitiesOnly=yes ubuntu@${i.public_dns}" }
}