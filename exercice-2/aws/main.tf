terraform {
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

variable "my_ip_cidr" {
  type        = string
  description = "IP publique autorisee a acceder a OpenSearch/Kibana"
}

data "aws_caller_identity" "current" {}

resource "aws_opensearch_domain" "elk" {
  domain_name    = "oc-p5-elk"
  engine_version = "Elasticsearch_7.10"

  cluster_config {
    instance_type = "t3.small.search"
  }

  ebs_options {
    ebs_enabled = true
    volume_size = 10
  }

  access_policies = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { AWS = "*" }
        Action    = "es:*"
        Resource  = "arn:aws:es:eu-west-3:${data.aws_caller_identity.current.account_id}:domain/oc-p5-elk/*"
        Condition = {
          IpAddress = {
            "aws:SourceIp" = [var.my_ip_cidr, "${aws_instance.logstash.public_ip}/32"]
          }
        }
      }
    ]
  })

  tags = {
    Name    = "oc-p5-elk"
    Project = "OpenClassrooms-P5"
  }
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
  key_name   = "oc-p5-elk-key"
  public_key = file("~/.ssh/aws_lab_p5.pub")
}

resource "aws_security_group" "logstash_sg" {
  name        = "oc-p5-logstash-sg"
  description = "Autorise SSH uniquement depuis mon IP"

  ingress {
    description = "SSH restreint"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }

  egress {
    description = "Sortie libre pour apt et OpenSearch"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "oc-p5-logstash-sg"
    Project = "OpenClassrooms-P5"
  }
}

resource "aws_instance" "logstash" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = "t3.small"
  key_name               = aws_key_pair.lab_key.key_name
  vpc_security_group_ids = [aws_security_group.logstash_sg.id]

  tags = {
    Name    = "oc-p5-logstash"
    Project = "OpenClassrooms-P5"
  }
}

output "logstash_public_ip" {
  description = "IP publique de la VM Logstash"
  value       = aws_instance.logstash.public_ip
}

output "elasticsearch" {
  description = "URL de la base de données ElasticSearch"
  value       = aws_opensearch_domain.elk.endpoint
}

output "kibana" {
  description = "URL de connexion à l'instance Kibana"
  value       = aws_opensearch_domain.elk.dashboard_endpoint
}