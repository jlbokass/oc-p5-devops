# Terraform configuration for AWS provider and resources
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
  region  = "eu-west-3"
  profile = "lab-oc"
}

# Récupération de l'AMI Ubuntu 24.04 la plus récente pour la région spécifiée
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Identifiant officiel de Canonical (éditeur d'Ubuntu)

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# Création d'une paire de clés SSH pour l'accès aux instances EC2
resource "aws_key_pair" "lab_key" {
  key_name   = "oc-p5-lab-key"
  public_key = file(pathexpand("~/.ssh/aws_lab_p5.pub"))
}

variable "my_ip_cidr" {
  type        = string
  description = "Ton IP publique au format x.x.x.x/32 pour restreindre SSH"
}

resource "aws_security_group" "web_sg" {
  name        = "oc-p5-web-sg"
  description = "Autorise SSH depuis mon IP et HTTP public"

  ingress {
    description = "SSH restreint"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }

  ingress {
    description = "HTTP pour Angular via Nginx"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Sortie libre pour apt/npm/git"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "oc-p5-web-sg"
    Project = "OpenClassrooms-P5"
  }
}

resource "aws_instance" "web" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = "t3.micro"
  key_name                    = aws_key_pair.lab_key.key_name
  vpc_security_group_ids      = [aws_security_group.web_sg.id]
  associate_public_ip_address = true

  tags = {
    Name    = "oc-p5-lab-vm"
    Project = "OpenClassrooms-P5"
  }
}

output "public_ip" {
  value = aws_instance.web.public_ip
}

output "ssh_command" {
  value = "ssh -i ~/.ssh/aws_lab_p5 ubuntu@${aws_instance.web.public_ip}"
}