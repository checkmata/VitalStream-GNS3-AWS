# VitalStream Health

VitalStream simulates a hospital network in GNS3 and connects it to AWS over a redundant Site-to-Site VPN. The lab uses synthetic sensor data to explore how private connectivity supports a cloud telemetry pipeline.

## Current status

The repository contains the architecture notes and the Terraform configuration for a private AWS probe behind a BGP-enabled Site-to-Site VPN. The GNS3 topology, live AWS deployment, and failover measurements are pending.

## First milestone — VPN and BGP failover

Build a GNS3 lab with a test host and an edge router. Connect the edge router to an AWS VPC over two IPsec tunnels with BGP, then validate connectivity to a private test host in the VPC.

See the [network lab guide](docs/network-lab.md) for addressing, offline Terraform checks, deployment prerequisites, and the failover procedure.

The [local BGP exercise](docs/network-lab.md#run-bgp-failover-locally) uses Linux network namespaces and BIRD to verify two real BGP sessions and traffic recovery. It runs without AWS credentials.

1. Record the status of both tunnels, the BGP neighbors, the learned routes, and the active path.
2. Send a timestamped test probe from the GNS3 host to the VPC host at a fixed interval.
3. Disable the active tunnel in the lab and confirm that traffic resumes through the second tunnel.
4. Record the last successful probe before the interruption, the first successful probe after recovery, and the probe interval. Report the observed interruption and preserve the route and tunnel logs.
5. Restore the first tunnel and confirm that both sessions recover. Tear down the AWS resources after saving the evidence.

The milestone is complete when both BGP sessions are established and the saved logs show that reachability resumed through the standby tunnel. The observed interruption will be reported after the test.

## Design notes

- [Architecture overview](docs/context/01-architecture-overview.md)
- [Networking and VPN](docs/context/02-networking-vpn.md)
- [Infrastructure automation](docs/context/07-automation-cicd.md)

After the networking milestone, the planned telemetry flow is MQTT through AWS IoT Core, streaming and processing, anomaly scoring, and SNS alerts. Each stage can be validated independently with synthetic data.
