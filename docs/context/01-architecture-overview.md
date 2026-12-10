# Architecture Overview

## Domain Responsibilities

VitalStream Health is a hybrid cloud portfolio project simulating a hospital cardiac monitoring pipeline. On-premises (GNS3-simulated hospital) sends patient vital-sign data to AWS for real-time anomaly detection and alerting.

**Seven functional domains:**
1. **Edge domain** — GNS3 hospital LAN: router, FRR/BGP, IPsec, simulated cardiac sensors
2. **Connectivity domain** — Dual IPsec VPN tunnels with BGP dynamic failover between hospital and AWS
3. **Cloud network domain** — VPC, subnets, routing, PrivateLink endpoint for IoT Core, private DNS
4. **Ingestion domain** — AWS IoT Core: device identity, MQTT topics, IoT rules routing to Kinesis
5. **Processing & inference domain** — Kinesis stream, Lambda consumer, SageMaker real-time endpoint for anomaly detection
6. **Notification domain** — SNS topic and subscriber management for anomaly alerts
7. **Persistence domain** — S3 (raw records via Firehose) and DynamoDB (queryable recent records)

**Cross-cutting concerns:**
- **Automation** — Terraform (AWS side), Ansible (GNS3 side)
- **Observability** — CloudWatch metrics, alarms, dashboard

**End-to-end traffic path:**
Sensor → DNS lookup resolves IoT Core hostname to PrivateLink's private IP (Route 53 private hosted zone) → MQTT packet enters IPsec tunnel → Virtual Private Gateway → VPC route table → PrivateLink endpoint → IoT Core service → IoT Rule → Kinesis → Lambda → SageMaker endpoint → anomaly check → SNS alert. Parallel path: Kinesis → Firehose → S3 for durable raw storage.

## Key Constraints

- **Region:** eu-west-3 (Paris)
- **Hospital CIDR:** 10.10.0.0/16
- **AWS VPC CIDR:** 10.20.0.0/16 — must never overlap hospital CIDR
- **Sensor traffic reaches AWS only via IPsec tunnel → VGW → VPC route table → PrivateLink endpoint → IoT Core. No public IoT Core endpoint.**
- **VPN termination uses an AWS Virtual Private Gateway. Both tunnels run BGP, with failover measured between the selected path and the alternate tunnel.**
- **SageMaker must be a real, deployed real-time endpoint invoked by Lambda, not detection logic embedded directly in Lambda code.**
- **All code must be real and deployable, but kept explicit and readable — avoid unnecessary abstraction or overly clever Terraform patterns.**
- **No AWS account is active yet; nothing should assume live deployment has happened.**
- **No real patient data — all sensor data is simulated.**
- **The GNS3 hospital topology is built MANUALLY via the GNS3 GUI by default, then configured with Ansible once it exists (Phase 4). There is a separate, OPTIONAL, non-default path documented at terraform/modules/gns3-topology/ using an unofficial community Terraform provider for GNS3 — note this in 02-networking-vpn.md as an optional extension, but do not build or activate it now.**

## Naming Conventions

- **Project name:** VitalStream Health
- **MQTT topic pattern:** `hospital/{ward}/{device_id}/vitals`
- **SNS topic:** `cardiac-alerts`
- **Terraform modules:** `network/`, `vpn/`, `vpc-endpoints/`, `iot/`, `streaming/`, `ml/`, `alerting/`, `storage/`
- **Terraform remote state:** S3 backend with DynamoDB lock table
- **Ansible playbooks:** FRR configuration, IPsec configuration, sensor-simulation systemd service

## Implementation Status

- **Phase:** Not yet started — no AWS account active, no infrastructure deployed
- **GNS3 topology:** Not built yet (manual GUI build planned for Phase 4)
- **Terraform:** The network lab configuration is in `infra/network`.
- **Ansible playbooks:** Not created yet
