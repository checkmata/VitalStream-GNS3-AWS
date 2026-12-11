# Connect the GNS3 site to AWS

Use a dedicated Linux router appliance in GNS3 with strongSwan (starter, IKEv2 and PSK), BIRD 2 and Linux VTI support. Connect its WAN to a GNS3 Cloud with upstream Internet routing and configure its default route. Name its hospital-facing interface lan0 and assign 10.10.1.1/24. Connect the synthetic sensor to that LAN, with 10.10.1.10/24 and gateway 10.10.1.1. Allow forwarding between the LAN and the VPN interfaces. Exempt hospital-to-VPC traffic from masquerading. Permit UDP 500/4500 and ESP as applicable upstream. The AWS variant uses this persistent router in place of the local exercise's temporary router namespaces.

## Operator inputs

From a Linux/WSL checkout install AWS CLI v2, Terraform, Docker with Buildx, Git, jq and Python 3. Authenticate the AWS CLI (for example with IAM Identity Center), copy deploy/site.env.example to deploy/site.env and fill in the profile, region and public IPv4 of the router or its upstream NAT. Use a shell-compatible value for each entry. Keep the checkout and Terraform state on an access-controlled filesystem. VPN state and generated files contain tunnel keys.

For telemetry, supply the ARN of an active IoT device certificate in the same region/account and an email for SNS. Keep the device private key and certificate on the sensor. If provisioning a new device identity, generate a private key and CSR on the sensor, then use AWS IoT create-certificate-from-csr with --set-as-active; save the returned certificate PEM on the sensor. Use the Amazon Root CA for the ATS endpoint.

## Deployment order

1. Run `bash deploy/aws.sh network` and review the Terraform plan before accepting. This starts billable resources.
2. Run `bash deploy/aws.sh router`. Transfer the generated files securely from deploy/private to the dedicated router. On that appliance run `sudo bash install-router.sh /secure/path/to/generated-files LAN_INTERFACE` using the installer from this directory. It configures the LAN gateway, installs both tunnel definitions and BIRD routes, and enables them on boot. It backs up the original BIRD config. Check both peers with ipsec statusall and birdc show protocols, then ping the Terraform probe_private_ip from the sensor.
3. Run `bash deploy/aws.sh telemetry`. This provisions an artifact bucket and ECR repository, uploads the model and Lambda package, pushes the inference image and deploys the pipeline. Confirm the SNS subscription email. The script uses content-addressed S3 keys and the ECR image digest so CloudFormation sees artifact changes.
4. Copy deploy/private/vitalstream-dns.conf into the site's dnsmasq configuration, reload dnsmasq, and make the sensor use that resolver. Verify that the printed IoT hostname resolves to a private VPC address. Install telemetry/requirements-local.txt on the sensor and run `python telemetry/sensor.py --host HOST_FROM_DEPLOY --ca ROOT_CA.pem --cert SENSOR.pem --key SENSOR.key` from the checkout.
5. Immediately before a single publish run, record START=$(date -u +%Y-%m-%dT%H:%M:%S) on the operator machine. After processing, run `bash deploy/aws.sh verify "$START"` to check for twelve recent readings and one anomaly and list recent archive objects. Allow time for Firehose buffering. Inspect the deployed stack's Readings table and Archive bucket, and confirm receipt of the anomaly notification. Disable one VPN connection on the router with `ipsec down aws1`, check the backup BGP route, repeat the publish, then restore it with `ipsec up aws1`. Record the actual outage from continuous timestamped probes.

## After the demonstration

Preserve evidence first. Remove all object versions and delete markers from the telemetry archive and delete the vitalstream-telemetry stack. Wait for deletion before destroying the network with Terraform using the same profile, region and input as deployment. Delete artifact bucket objects including every version and delete marker, remove ECR images, empty the access log bucket including versions and delete markers, then delete the vitalstream-artifacts stack. Deactivate and remove the device certificate if dedicated to this exercise. Check for remaining resources and charges.

On the sensor, copy deploy/sensor.env.example to deploy/sensor.env and enter the printed IoT hostname and the three local PEM paths. Run ash deploy/publish.sh to verify private DNS and publish the synthetic samples.
