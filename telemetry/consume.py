import base64
import json
import os
import boto3
from records import validate

runtime = boto3.client("sagemaker-runtime")
storage = boto3.client("dynamodb")
alerts = boto3.client("sns")


def handler(event, context):
    for item in event["Records"]:
        try:
            record = validate(json.loads(base64.b64decode(item["kinesis"]["data"])))
            response = runtime.invoke_endpoint(EndpointName=os.environ["ENDPOINT"],
                ContentType="application/json", Body=json.dumps({"bpm": record["bpm"]}).encode())
            result = json.load(response["Body"])
            storage.put_item(TableName=os.environ["TABLE"], Item={
                "device_id": {"S": record["device_id"]}, "timestamp": {"S": record["timestamp"]},
                "bpm": {"N": str(record["bpm"])}, "score": {"N": str(result["score"])},
                "anomaly": {"BOOL": result["anomaly"]}})
            if result["anomaly"]:
                alerts.publish(TopicArn=os.environ["TOPIC"], Message=json.dumps({**record, **result}))
        except Exception:
            return {"batchItemFailures": [{"itemIdentifier": item["kinesis"]["sequenceNumber"]}]}
    return {"batchItemFailures": []}
