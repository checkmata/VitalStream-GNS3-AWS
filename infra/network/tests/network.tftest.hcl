mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = { names = ["eu-west-3a", "eu-west-3b"] }
  }
  mock_data "aws_ssm_parameter" {
    defaults = {
      value = "ami-0123456789abcdef0"
    }
  }
}

run "network_lab" {
  command = plan

  variables {
    customer_gateway_ip = "203.0.113.10"
  }

  assert {
    condition     = !aws_vpn_connection.hospital.static_routes_only
    error_message = "The VPN must use BGP."
  }

  assert {
    condition     = !aws_instance.probe.associate_public_ip_address && aws_instance.probe.metadata_options[0].http_tokens == "required"
    error_message = "The probe must stay private and require IMDSv2."
  }

  assert {
    condition     = toset(one(aws_security_group.probe.ingress).cidr_blocks) == toset(["10.10.1.0/24"])
    error_message = "Probe ingress must be limited to the hospital test subnet."
  }
}

run "reject_ipv6_gateway" {
  command = plan

  variables {
    customer_gateway_ip = "2001:db8::10"
  }

  expect_failures = [var.customer_gateway_ip]
}
