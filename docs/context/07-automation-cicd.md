# Automation & CI/CD

## Domain Responsibilities

This domain covers the infrastructure-as-code and configuration management approach for the entire project.

**Components:**
- **Terraform (AWS side):** all AWS infrastructure provisioned as code
- **Terraform modules:** `network/`, `vpn/`, `vpc-endpoints/`, `iot/`, `streaming/`, `ml/`, `alerting/`, `storage/`
- **Terraform remote state:** S3 backend with DynamoDB lock table
- **Ansible (GNS3 side):** configuration of hospital-side hosts/router once topology exists
- **Ansible playbooks:** FRR (BGP) configuration, IPsec configuration, sensor-simulation script deployed as systemd service

**Separation of concerns:**
- Terraform manages all AWS resources
- Ansible manages GNS3-simulated hospital infrastructure (after manual topology creation)

## Key Constraints

- **All code must be real and deployable, but kept explicit and readable — avoid unnecessary abstraction or overly clever Terraform patterns.**
- **Reproducibility:** entire AWS stack must be destroyable and recreatable from code with no manual console steps
- **No AWS account is active yet; nothing should assume live deployment has happened.**
- **Terraform remote state:** S3 backend with DynamoDB lock table (must be bootstrapped manually or via a separate init step)
- **The GNS3 hospital topology is built MANUALLY via the GNS3 GUI by default, then configured with Ansible once it exists (Phase 4).** There is a separate, OPTIONAL, non-default path documented at `terraform/modules/gns3-topology/` using an unofficial community Terraform provider for GNS3 — note this as an optional extension, but do not build or activate it now.

## Naming Conventions

- **Terraform modules:** `network/`, `vpn/`, `vpc-endpoints/`, `iot/`, `streaming/`, `ml/`, `alerting/`, `storage/`
- **State backend:** S3 bucket + DynamoDB lock table
- **Ansible inventory:** GNS3 host definitions
- **Ansible playbooks:** one per concern (FRR, IPsec, sensor simulation)
- **systemd service:** sensor simulation runs as a managed service on GNS3 hosts

## Implementation Status

- **Phase:** Not yet started
- **Terraform root module:** `infra/network` provisions the first network milestone. It uses local state for the single-operator lab.
- **Terraform modules:** Not created
- **Remote state backend:** Not bootstrapped
- **Ansible inventory:** Not created
- **Ansible playbooks:** Not written
- **GNS3 Terraform provider (optional):** Not activated, folder does not exist yet
