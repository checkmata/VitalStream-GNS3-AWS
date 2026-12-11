#!/usr/bin/env bash
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
set -a
source deploy/site.env
set +a
export AWS_PAGER=""
need() { local value=${!1:-}; [[ -n $value && $value != REPLACE* ]] || { echo "Set $1 in deploy/site.env" >&2; exit 2; }; }
need AWS_PROFILE
need AWS_REGION
need CUSTOMER_GATEWAY_IP
export TF_VAR_aws_region=$AWS_REGION TF_VAR_customer_gateway_ip=$CUSTOMER_GATEWAY_IP
tf() { terraform -chdir=infra/network "$@"; }
mkdir -p deploy/private
case "${1:-}" in
  network)
    aws sts get-caller-identity
    tf init
    tf apply
    ;;
  router)
    vpn=$(tf output -raw vpn_connection_id)
    aws ec2 describe-vpn-connections --vpn-connection-ids "$vpn" --query 'VpnConnections[0].CustomerGatewayConfiguration' --output text > deploy/private/aws.xml
    python3 deploy/router.py deploy/private/aws.xml deploy/private
    ;;
  telemetry)
    need SENSOR_CERTIFICATE_ARN
    need ALERT_EMAIL
    aws cloudformation deploy --stack-name vitalstream-artifacts --template-file deploy/bootstrap.yaml
    output() { aws cloudformation describe-stacks --stack-name vitalstream-artifacts --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue | [0]" --output text; }
    bucket=$(output Bucket)
    logs=$(output AccessLogBucket)
    repo=$(output ImageRepo)
    registry=${repo%%/*}
    aws ecr get-login-password | docker login --username AWS --password-stdin "$registry"
    tag=$(git rev-parse --short HEAD)
    docker buildx build --platform linux/amd64 --provenance=false --push -t "$repo:$tag" telemetry
    digest=$(aws ecr describe-images --repository-name "${repo#*/}" --image-ids imageTag="$tag" --query 'imageDetails[0].imageDigest' --output text)
    python3 telemetry/package.py
    upload() {
        local file="infra/telemetry/build/$1" hash
        hash=$(sha256sum "$file" | cut -d' ' -f1)
        aws s3 cp "$file" "s3://$bucket/$hash/$1" >&2
        echo "$hash/$1"
    }
    model_key=$(upload model.tar.gz)
    consumer_key=$(upload consumer.zip)
    hostname=$(aws iot describe-endpoint --endpoint-type iot:Data-ATS --query endpointAddress --output text)
    net=$(tf output -json telemetry_network)
    args=()
    for key in VpcId PrivateSubnetA PrivateSubnetB; do args+=("$key=$(jq -er --arg k "$key" '.[$k]' <<< "$net")"); done
    aws cloudformation deploy --stack-name vitalstream-telemetry --template-file infra/telemetry/stack.json --capabilities CAPABILITY_IAM --parameter-overrides "${args[@]}" "ModelKey=$model_key" "ConsumerKey=$consumer_key" "ArtifactBucket=$bucket" "AccessLogBucket=$logs" "InferenceImage=$repo@$digest" "IoTDataHostname=$hostname" "SensorCertificateArn=$SENSOR_CERTIFICATE_ARN" "AlertEmail=$ALERT_EMAIL"
    resolver=$(aws cloudformation describe-stack-resource --stack-name vitalstream-telemetry --logical-resource-id InboundDns --query StackResourceDetail.PhysicalResourceId --output text)
    aws route53resolver list-resolver-endpoint-ip-addresses --resolver-endpoint-id "$resolver" --query 'IpAddresses[].Ip' --output text | tr '\t' '\n' | awk -v h="$hostname" '{print "server=/" h "/" $1}' > deploy/private/vitalstream-dns.conf
    echo "Sensor MQTT hostname: $hostname"
    ;;
  verify)
    start=${2:?Supply the UTC timestamp recorded immediately before running the sensor}
    resource() { aws cloudformation describe-stack-resource --stack-name vitalstream-telemetry --logical-resource-id "$1" --query StackResourceDetail.PhysicalResourceId --output text; }
    values=$(jq -n --arg start "$start" '{":device":{S:"sensor-01"},":start":{S:$start}}')
    aws dynamodb query --table-name "$(resource Readings)" --consistent-read \
      --key-condition-expression 'device_id = :device AND #ts >= :start' \
      --expression-attribute-names '{"#ts":"timestamp"}' --expression-attribute-values "$values" \
      --output json | jq -e '{readings:(.Items|length),anomalies:([.Items[]|select(.anomaly.BOOL)]|length)} | ., (.readings == 12 and .anomalies == 1)'
    aws s3 ls "s3://$(resource Archive)/" --recursive | tail -n 5
    ;;
  *) echo "Usage: bash deploy/aws.sh network|router|telemetry|verify [UTC-start]"; exit 2 ;;
esac
