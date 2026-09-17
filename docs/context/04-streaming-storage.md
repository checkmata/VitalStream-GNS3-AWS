# Streaming & Storage

## Domain Responsibilities

This domain covers the streaming pipeline that buffers ingested sensor data, processes it through Lambda, and persists both raw and processed data for durable storage and later review.

**Components:**
- **Kinesis Data Stream:** buffers incoming records from IoT Rule (start with 1 shard)
- **Kinesis Firehose:** delivers raw records to S3, partitioned by date/device
- **Lambda (stream consumer):** parses/validates records, invokes SageMaker endpoint, evaluates anomaly result, publishes to SNS on anomaly
- **S3 bucket:** raw records delivered via Firehose, partitioned by date/device
- **DynamoDB table:** queryable recent records — partition key `device_id`, sort key `timestamp`, plus `value` and `anomaly_flag`

**Parallel paths:**
1. IoT Rule → Kinesis Data Stream → Lambda → SageMaker → SNS (on anomaly)
2. Kinesis Data Stream → Firehose → S3 (durable raw storage)
3. Lambda (or separate consumer) → DynamoDB (queryable recent records)

## Key Constraints

- **No silent data loss** — stream retention configured, failed deliveries handled explicitly (dead-letter/retry) rather than dropped
- **Scalability:** pipeline must tolerate multiple concurrent simulated sensors without redesign
- **Encryption at rest** — S3 and DynamoDB encryption enabled
- **Durability:** raw data persisted independently of whether an alert fired
- **Kinesis shards:** start with 1 shard (minimal cost), scalable
- **Region:** eu-west-3
- **Cost control:** minimal Kinesis shards for portfolio project

## Naming Conventions

- **Kinesis stream:** used by IoT Rule as destination
- **Firehose delivery stream:** Kinesis → S3
- **S3 bucket:** raw records, partitioned by `date/device`
- **DynamoDB table:** partition key `device_id`, sort key `timestamp`, attributes: `value`, `anomaly_flag`
- **Dead-letter queue:** for failed deliveries (if implemented)

## Implementation Status

- **Phase:** Not yet started
- **Kinesis Data Stream:** Not created
- **Kinesis Firehose:** Not configured
- **Lambda consumer:** Not implemented
- **S3 bucket:** Not created
- **DynamoDB table:** Not created
- **Dead-letter handling:** Not implemented
