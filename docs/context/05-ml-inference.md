# ML Inference

## Domain Responsibilities

This domain covers the machine learning anomaly detection pipeline: training a model, deploying it as a SageMaker real-time endpoint, and invoking it from Lambda to score incoming vital-sign records.

**Components:**
- **Training artifact:** stored in S3, used to create SageMaker model
- **SageMaker model:** trained artifact registered as a SageMaker model resource
- **SageMaker endpoint configuration:** specifies instance type and model to deploy
- **SageMaker real-time endpoint:** deployed and invoked per record by Lambda (`InvokeEndpoint`)
- **Lambda integration:** Lambda calls `InvokeEndpoint` with each record, receives anomaly score/classification, decides whether to alert

**Flow:**
Lambda receives record from Kinesis → Lambda invokes SageMaker endpoint → endpoint returns anomaly score/classification → Lambda evaluates result → if anomaly, publishes to SNS

## Key Constraints

- **SageMaker must be a real, deployed real-time endpoint invoked by Lambda, not detection logic embedded directly in Lambda code.** This is a hard architectural requirement — it exercises the real SageMaker workflow (training artifact → model → endpoint).
- **Start with a simple model** — even a basic classifier or threshold-style model to start; model can be swapped later without touching surrounding infrastructure
- **Small instance type** — minimal cost for portfolio project
- **InvokeEndpoint** is the API used by Lambda to call SageMaker
- **Region:** eu-west-3
- **Latency target:** anomaly-to-alert should complete in seconds, not minutes
- **Cost control:** single small SageMaker instance

## Naming Conventions

- **S3 location for training artifacts:** (to be defined)
- **SageMaker model name:** (to be defined)
- **Endpoint configuration name:** (to be defined)
- **Endpoint name:** (to be defined)
- **Lambda function:** invokes endpoint per record

## Implementation Status

- **Phase:** Not yet started
- **Training script:** Not created
- **Training artifact:** Not uploaded to S3
- **SageMaker model:** Not created
- **Endpoint configuration:** Not defined
- **Real-time endpoint:** Not deployed
- **Lambda integration:** Not implemented
