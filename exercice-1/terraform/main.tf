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

# Retrieve the latest Ubuntu 24.04 AMI for the specified region
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Official Canonical (Ubuntu publisher) ID

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# Create an SSH key pair for EC2 instance access
resource "aws_key_pair" "lab_key" {
  key_name   = "oc-p5-lab-key"
  public_key = file(pathexpand("~/.ssh/aws_lab_p5.pub"))
}

variable "my_ip_cidr" {
  type        = string
  description = "Your public IP in x.x.x.x/32 format to restrict SSH"
}

resource "aws_security_group" "web_sg" {
  name        = "oc-p5-web-sg"
  description = "Allow SSH from my IP and public HTTP"

  ingress {
    description = "Restricted SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }

  ingress {
    description = "HTTP for Angular via Nginx"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Allow outbound traffic for apt/npm/git"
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