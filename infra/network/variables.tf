variable "aws_region" {
  description = "AWS region for the network lab."
  type        = string
  default     = "eu-west-3"
}

variable "customer_gateway_ip" {
  description = "Static public IPv4 address of the hospital gateway or its NAT device."
  type        = string

  validation {
    condition     = can(cidrnetmask("${var.customer_gateway_ip}/32"))
    error_message = "Provide an IPv4 address without a CIDR suffix."
  }
}
