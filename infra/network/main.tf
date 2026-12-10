terraform {
  required_version = ">= 1.7.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project = "VitalStream"
      Stage   = "network-lab"
    }
  }
}

resource "aws_vpc" "lab" {
  enable_dns_hostnames = true
  cidr_block           = "10.20.0.0/16"
  tags                 = { Name = "vitalstream-lab" }
}

resource "aws_subnet" "probe" {
  availability_zone       = data.aws_availability_zones.lab.names[0]
  vpc_id                  = aws_vpc.lab.id
  cidr_block              = "10.20.1.0/24"
  map_public_ip_on_launch = false
  tags                    = { Name = "vitalstream-probe" }
}

data "aws_availability_zones" "lab" {
  state = "available"
}

resource "aws_subnet" "telemetry" {
  vpc_id                  = aws_vpc.lab.id
  availability_zone       = data.aws_availability_zones.lab.names[1]
  cidr_block              = "10.20.2.0/24"
  map_public_ip_on_launch = false
}

resource "aws_route_table_association" "telemetry" {
  subnet_id      = aws_subnet.telemetry.id
  route_table_id = aws_route_table.probe.id
}

resource "aws_route_table" "probe" {
  vpc_id = aws_vpc.lab.id
}

resource "aws_route_table_association" "probe" {
  subnet_id      = aws_subnet.probe.id
  route_table_id = aws_route_table.probe.id
}

resource "aws_vpn_gateway" "lab" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "vitalstream-vgw" }
}

resource "aws_customer_gateway" "hospital" {
  type       = "ipsec.1"
  bgp_asn    = 65010
  ip_address = var.customer_gateway_ip
  tags       = { Name = "vitalstream-hospital" }
}

resource "aws_vpn_connection" "hospital" {
  type                = "ipsec.1"
  customer_gateway_id = aws_customer_gateway.hospital.id
  vpn_gateway_id      = aws_vpn_gateway.lab.id
  static_routes_only  = false
  tags                = { Name = "vitalstream-hospital" }
}

resource "aws_vpn_gateway_route_propagation" "probe" {
  vpn_gateway_id = aws_vpn_gateway.lab.id
  route_table_id = aws_route_table.probe.id
}

resource "aws_security_group" "probe" {
  name        = "vitalstream-probe"
  description = "ICMP probe from the simulated hospital"
  vpc_id      = aws_vpc.lab.id

  ingress {
    description = "ICMP echo requests from the hospital LAN"
    protocol    = "icmp"
    from_port   = 8
    to_port     = 0
    cidr_blocks = ["10.10.1.0/24"]
  }
}

data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_instance" "probe" {
  ami                         = nonsensitive(data.aws_ssm_parameter.al2023.value)
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.probe.id
  private_ip                  = "10.20.1.10"
  associate_public_ip_address = false
  vpc_security_group_ids      = [aws_security_group.probe.id]

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    encrypted = true
  }

  tags = { Name = "vitalstream-probe" }
}
