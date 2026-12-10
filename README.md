# VitalStream Health

A synthetic hospital sensor publishes MQTT readings across a redundant network. The lab tests whether telemetry can reach the receiver after the preferred WAN path fails.

## Reproduce the local exercise

On Windows, import [the topology](lab/gns3/VitalStream.gns3) into GNS3 and start all four nodes. The two Ethernet switches simulate independent WAN paths. Windows Python 3 relays their UDP ports to TAP interfaces in Ubuntu 24.04 under WSL2. The Linux side needs Python 3, iproute2, iputils-ping, BIRD 2, strongSwan charon and swanctl, OpenSSL, Mosquitto and its clients.

Run the following from the repository root in PowerShell.

~~~powershell
./lab/gns3/run.ps1
~~~

Two Linux routers negotiate IKEv2, protect the overlay traffic with ESP and exchange LAN prefixes over BGP. The exercise disables the preferred overlay, checks the next hop on both routers, publishes twelve synthetic readings over the backup path, then restores the preferred path. Each run writes routes, timestamps, packet counters, received messages and a SQLite database under its own evidence directory.

On Linux the same scenario can use a pair of virtual Ethernet links.

~~~bash
sudo env VITALSTREAM_IKE=1 VITALSTREAM_MQTT=1 bash lab/bgp-failover.sh evidence/local-run
~~~

For a telemetry-only demo, install the dependencies in a Python virtual environment and run the loopback broker, publisher and consumer together.

~~~bash
python -m pip install -r telemetry/requirements-local.txt
python telemetry/demo.py --database demo.sqlite
~~~

The scorer compares each value with a baseline fitted to synthetic measurements. The example injects one reading of 118 bpm to exercise the alert path. This is a networking demonstration using fictional data.

## Observed result

In the GNS3 run on 10 December 2026, both BGP sessions established. The longest gap between successive ping replies during the primary outage was 6.83 seconds with probes sent every 0.2 seconds. Twelve MQTT messages arrived over the backup path and generated one alert. After restoration both routers selected the primary path and both verification probes succeeded.

## AWS design and validation

[Terraform](infra/network) describes the VPC, private subnets and BGP-enabled Site-to-Site VPN. [CloudFormation](infra/telemetry/stack.json) describes IoT ingestion, Kinesis, Firehose delivery to S3, Lambda processing, SageMaker inference, DynamoDB storage and SNS alerts. The cloud configuration has been checked offline. Running the local exercises requires no AWS account.

~~~bash
terraform -chdir=infra/network init -backend=false
terraform -chdir=infra/network validate
terraform -chdir=infra/network test
python telemetry/package.py
cfn-lint -r eu-west-3 -t infra/telemetry/stack.json
~~~

For a future deployment, supply the customer gateway's reachable public address and configure the real peer from the VPN connection details. The telemetry stack also needs the VPC and subnet IDs, an artifact bucket containing consumer.zip and model.tar.gz, an ECR inference image built from the telemetry directory, the account-specific IoT data hostname, a registered sensor certificate and an alert email. Private DNS resolution and routing from the sensor to the service endpoints must be verified in that environment. Stream retries can produce duplicate SNS notifications.

See the [network guide](docs/network-lab.md) for addressing and probe interpretation. The [design notes](docs/context/01-architecture-overview.md) describe the original proposal.

For a real AWS deployment with the hospital simulated in GNS3, follow the [parameterized deployment guide](deploy/README.md).
