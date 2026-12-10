# VPN and BGP failover lab

## Topology

| Component | Address or role |
| --- | --- |
| GNS3 test host | `10.10.1.10/24`, default gateway `10.10.1.1` |
| GNS3 edge LAN interface | `10.10.1.1/24` |
| GNS3 edge WAN interface | Internet uplink capable of reaching both AWS VPN endpoints |
| GNS3 edge software | Linux IP forwarding, FRR for BGP, strongSwan for route-based IPsec |
| Customer gateway BGP ASN | `65010` |
| AWS VPC and test subnet | `10.20.0.0/16` and `10.20.1.0/24` |
| Private AWS probe | `10.20.1.10`, ICMP echo from the GNS3 test subnet |

Connect the test host and edge LAN through a GNS3 Ethernet switch. Connect the edge WAN to the lab's upstream network. Confirm that the test host can ping the edge LAN address before attempting cloud connectivity.

Both VPN tunnels have their own BGP session. The virtual private gateway can favor one tunnel on egress. Record the actual path in each direction. The two tunnels protect against a tunnel failure. The edge router and its WAN uplink are shared.

See the AWS documentation for [customer gateway addressing](https://docs.aws.amazon.com/vpn/latest/s2svpn/cgw-options.html) and [VPN routing behavior](https://docs.aws.amazon.com/vpn/latest/s2svpn/vpn-route-priority.html).

## Validate the infrastructure without AWS credentials

Run from `infra/network` with Terraform 1.7 or newer.

```sh
terraform init -input=false
terraform fmt -check -recursive
terraform validate
terraform test
```

The test uses a mocked AWS provider. It checks BGP mode, private addressing, IMDSv2, and the source CIDR allowed to ping the probe.

## Run BGP failover locally

Use Linux or WSL 2 with `iproute2`, `iputils-ping`, and BIRD 2 available. From the repository root, run:

```sh
sudo bash lab/bgp-failover.sh
```

The script creates two isolated routers with the hospital and probe addresses, brings up two eBGP sessions, and verifies the preferred path in both directions. It disables that link, checks that both routers select the backup and that ICMP works, then restores the preferred path. The log directory is `evidence/bgp-local`. The script removes its namespaces and stops its processes on exit.

This local exercise covers BGP policy and convergence over virtual Ethernet links. The GNS3 integration, strongSwan IPsec tunnels, and AWS gateway behavior are covered by the live milestone below.

### Verified run

Ubuntu 24.04 on WSL 2 with BIRD 2.14 established both sessions. The hospital router used `172.30.1.2` before the cut, switched to `172.30.2.2` after the cut, and returned to `172.30.1.2` when the preferred link recovered. The probe router followed the corresponding return path. The continuous ICMP probe showed no missed sequence at the 200 ms sampling interval in this run. This result applies to the local links and timers used by the exercise.

## What can be prepared offline

### Local ESP tunnel check

Run `sudo bash lab/ipsec-smoke.sh` on Linux with network namespaces, XFRM, OpenSSL, and iputils. The script creates two isolated network stacks and installs temporary AES-GCM security associations with a fresh key per direction. It checks ICMP reachability and verifies that both inbound and outbound ESP packet counters increased on each peer. On Ubuntu 24.04 under WSL, three of three probes succeeded. The combined GNS3 exercise in the README adds IKE negotiation, BGP and MQTT delivery over the backup path.

| Available now | Supplied or verified at deployment |
| --- | --- |
| Private CIDRs, lab addresses and customer ASN | Static public IPv4 for the customer gateway or its NAT device and UDP reachability |
| Terraform configuration and local BGP tests | AWS account access, resource IDs, endpoint addresses, and real route propagation |
| Router configuration structure and validation procedure | Tunnel peer addresses and parameters from the VPN configuration, including a pre-shared key per tunnel |
| Synthetic telemetry, application code, and local processing tests | AWS service integration, IAM behavior, and end-to-end measurements |

## Cloud deployment checklist

1. Confirm you have an AWS sandbox account, a budget for the lab, and a **static public IPv4 address** for the edge or its NAT device. Verify the necessary UDP 500/4500 path for NAT traversal before provisioning. If you lack a suitable public IP, finish the local lab first and decide on a reachable gateway before allocating AWS resources.
2. Configure a named AWS profile in your environment and set `TF_VAR_customer_gateway_ip` to the verified public IPv4 address. From `infra/network`, run `terraform plan -out=lab.tfplan` and review the proposed resources before applying that plan.
3. Use the VPN connection ID output to download the AWS customer gateway configuration. Configure strongSwan with the per-tunnel IKE details and keys, route-based interfaces, and FRR with the BGP peer IPs and AWS ASN from that configuration. Advertise `10.10.1.0/24` and confirm that the VPC route table receives it through VPN route propagation. Confirm the VPC prefix is installed on the edge and forwarded through the tunnel interfaces.
4. Keep the VPN configuration, pre-shared keys, and Terraform state out of Git. Local state is used for this single-operator lab.

## Collect failover evidence

On the Linux test host, start a continuous timestamped probe. Run until both the disruption and recovery have been captured.

```sh
mkdir -p evidence
ping -D -O -i 1 10.20.1.10 | tee evidence/failover-ping.log
```

1. Save `show bgp summary`, the route for `10.20.1.10`, and tunnel counters from the edge before the test.
2. Disable the active tunnel in the lab while leaving its peer operational. Capture the changed next hop and the working tunnel's counters after recovery.
3. Record the last successful echo before disruption, the first after recovery, and the missed sequence numbers. Report the gap between successful replies and the one-second sampling interval. If all sequence numbers return, report that no interruption was observed at that resolution.
4. Restore the disabled tunnel, confirm both sessions, and destroy the AWS resources with `terraform destroy` when the lab is finished.

Publish only evidence with sensitive values removed. Live AWS and failover results will be added after the lab is run.
