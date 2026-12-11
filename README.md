# VitalStream Health

What happens to a sensor reading when a hospital loses its primary network link? VitalStream follows a synthetic heart-rate reading from an MQTT publisher to a receiver, then repeats the trip with the primary path down. The hospital and cloud edge both run locally in the GNS3 exercise.

## How a reading crosses the network

```mermaid
flowchart LR
    S["Hospital sensor<br/>10.10.1.10"] --> H["Hospital router<br/>BIRD + strongSwan"]
    H <-->|"Primary · IPsec + BGP"| A["Primary WAN switch"]
    H <-->|"Backup · IPsec + BGP"| B["Backup WAN switch"]
    A <--> C["Cloud-edge router"]
    B <--> C
    C --> M["MQTT broker<br/>10.20.1.10"]
    M --> R["Consumer<br/>SQLite + anomaly scoring"]
```

The two GNS3 switches give the routers independent paths. IKEv2 negotiates keys for each path, ESP encrypts the traffic, and BGP exchanges routes to the two LANs. Both BGP sessions are established before the test starts. When the primary path disappears, the routers can reach the same destination through the backup. The sensor keeps its MQTT destination throughout.

## What the failover test shows

| Phase | What the lab measures | Result from one GNS3 run |
| --- | --- | --- |
| Before the cut | BGP sessions and selected route | Both sessions established. Both routers preferred the primary path. |
| During the switch | Time between consecutive ping replies, with probes every 0.2 s | Longest observed gap **6.83 s**. |
| On the backup | Delivery of a fresh batch of synthetic readings | **12 of 12 received**. The injected **118 bpm** reading triggered one alert. |
| After restoration | Selected route and end-to-end reachability | Both routers returned to the primary path. Both verification probes succeeded. |

The ping stream runs across the interruption. The MQTT batch starts **after** the backup route is selected, so it tests delivery on that path. Each run saves route snapshots, ESP counters, probe timestamps and received readings under its own evidence directory.

## Try it locally

**Telemetry only.** From the repository root, run these commands in a Python virtual environment. The demo starts a loopback MQTT broker and prints the alert when the consumer detects the injected reading.

```bash
python -m pip install -r telemetry/requirements-local.txt
python telemetry/demo.py --database demo.sqlite
```

**Full GNS3 exercise on Windows.** Import the topology, start all four nodes, then run the launcher from PowerShell. Windows needs Python 3. Ubuntu 24.04 under WSL2 needs Python 3, iproute2, iputils-ping, BIRD 2, strongSwan with charon and swanctl, OpenSSL, Mosquitto and its clients. [GNS3 topology](lab/gns3/VitalStream.gns3) · [Network guide](docs/network-lab.md)

```powershell
./lab/gns3/run.ps1
```

On Linux, the same failover scenario can run over virtual Ethernet links.

```bash
sudo env VITALSTREAM_IKE=1 VITALSTREAM_MQTT=1 bash lab/bgp-failover.sh evidence/local-run
```

## How the AWS deployment fits

The AWS design keeps the hospital in GNS3 and connects its router to a VPC through AWS Site-to-Site VPN. Terraform defines the network. CloudFormation defines the telemetry services shown below. The templates have passed offline checks. End-to-end validation in an AWS account remains pending.

```mermaid
flowchart LR
    H["GNS3 hospital"] -->|"MQTT over VPN"| I["AWS IoT Core"]
    I --> K["Kinesis Data Streams"]
    K --> F["Firehose"] --> S["S3 archive"]
    K --> L["Lambda consumer"]
    L <-->|"Measurement / score"| M["SageMaker"]
    L --> D["DynamoDB readings"]
    L -->|"Anomaly"| N["SNS alert"]
```

Kinesis feeds two consumers. Firehose archives raw readings in S3. Lambda requests a score from SageMaker, stores the result in DynamoDB and publishes an SNS alert for an anomalous reading. A retried stream record can produce a duplicate notification.

To check the configuration locally, run the following from the repository root. For deployment inputs, private DNS, device certificates and teardown, follow the [AWS deployment guide](deploy/README.md).

```bash
terraform -chdir=infra/network init -backend=false
terraform -chdir=infra/network validate
terraform -chdir=infra/network test
python telemetry/package.py
cfn-lint -r eu-west-3 -t deploy/bootstrap.yaml infra/telemetry/stack.json
```
