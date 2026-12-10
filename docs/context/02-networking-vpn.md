# Networking & VPN

## Domain Responsibilities

This domain covers the site-to-site connectivity between the GNS3-simulated hospital network and AWS. It ensures sensor traffic reaches AWS services over a private, encrypted path.

**Components:**
- **Hospital side (GNS3):** Edge router running FRR (BGP) and IPsec client compatible with AWS VPN
- **AWS side:** Customer Gateway, Virtual Private Gateway (VGW), Site-to-Site VPN connection with 2 tunnels
- **Cloud network:** VPC (10.20.0.0/16), subnets across 2 AZs, route table routing hospital CIDR via VGW
- **PrivateLink:** VPC interface endpoint for IoT Core (one ENI per AZ), Route 53 private hosted zone resolving IoT Core hostname to endpoint's private IP
- **Security:** Security group on the endpoint restricting inbound traffic to hospital CIDR (10.10.0.0/16)

**End-to-end path for sensor traffic:**
Sensor DNS lookup → resolves IoT Core hostname to PrivateLink's private IP → MQTT packet enters IPsec tunnel → VGW receives → VPC route table delivers to PrivateLink endpoint subnet → PrivateLink forwards to IoT Core

## Key Constraints

- **Sensor traffic must reach AWS only via IPsec tunnel → VGW → VPC route table → PrivateLink endpoint → IoT Core. No public IoT Core endpoint.**
- **VPN termination uses an AWS Virtual Private Gateway. Both tunnels run BGP. Verify the selected path and failover with the private probe.**
- **Hospital CIDR:** 10.10.0.0/16
- **AWS VPC CIDR:** 10.20.0.0/16 — must never overlap hospital CIDR
- **Region:** eu-west-3
- **Tunnel redundancy** — the GNS3 edge router and WAN uplink are shared failure points.
- **Encryption in transit** — IPsec for tunnel, TLS for MQTT
- **The GNS3 hospital topology is built MANUALLY via the GNS3 GUI by default, then configured with Ansible once it exists (Phase 4).**

**Optional extension (NOT active now):**
There is a separate, OPTIONAL, non-default path documented at `terraform/modules/gns3-topology/` using an unofficial community Terraform provider for GNS3. This would allow defining the GNS3 topology as code, but it is not the default approach and should not be built or activated. If that folder already exists with a README, leave it untouched.

## Naming Conventions

- **AWS Customer Gateway:** represents the hospital's public IP
- **Virtual Private Gateway:** attached to the VPC
- **Site-to-Site VPN Connection:** 2 tunnels, each with independent BGP session
- **ASNs:** hospital-side ASN; AWS's default or configured ASN
- **Subnets:** at least 2 across 2 AZs for redundancy
- **Route table:** hospital CIDR routed via VGW

## Implementation Status

- **Phase:** The [first network milestone](../network-lab.md) has Terraform configuration and an offline test.
- **GNS3 topology:** Not built yet (manual GUI build planned)
- **VPN configuration:** Not configured
- **PrivateLink endpoint:** Not created
- **Route 53 private hosted zone:** Not created
- **Security groups:** Not configured
