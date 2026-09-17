# Serverless Alerting

## Domain Responsibilities

This domain covers the notification mechanism that alerts medical staff when an anomaly is detected in the cardiac sensor data.

**Components:**
- **SNS topic:** e.g. `cardiac-alerts` — receives anomaly notifications from Lambda
- **Subscribers:** email/SMS endpoints representing medical staff
- **Message attributes:** optional severity level for future filtering
- **Optional future endpoints:** `POST /alerts/subscribe`, `DELETE /alerts/subscribe/{id}` for programmatic subscriber management

**Flow:**
Lambda detects anomaly (from SageMaker response) → publishes to SNS topic → SNS delivers to staff subscribers

## Key Constraints

- **Alert delivery must complete in seconds, not minutes** — this is a latency requirement
- **Email/SMS via SNS** — standard SNS delivery mechanisms
- **Design as though HIPAA-grade data were involved** — even though this is simulated data
- **Least-privilege IAM roles** — Lambda's role must only have permissions needed for SNS Publish
- **SNS topic must support message attributes** for severity-based filtering (optional but planned)
- **Subscribers represent medical staff** — email or phone number endpoints

## Naming Conventions

- **SNS topic:** `cardiac-alerts`
- **Message attributes:** severity (string), device_id (string), patient_id (string)
- **Subscriber endpoints:** email addresses and/or phone numbers
- **Future API endpoints:** `POST /alerts/subscribe`, `DELETE /alerts/subscribe/{id}`

## Implementation Status

- **Phase:** Not yet started
- **SNS topic:** Not created
- **Subscribers:** Not registered
- **Message attributes:** Not configured
- **Lambda → SNS integration:** Not implemented
- **Future API endpoints:** Not implemented
