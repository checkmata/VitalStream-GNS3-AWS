# IoT Ingestion

## Domain Responsibilities

This domain handles device identity, MQTT-based ingestion of cardiac sensor data, and routing of messages into the streaming pipeline.

**Components:**
- **IoT "Thing" registry:** one entry per simulated sensor device
- **X.509 certificate and IoT policy:** per-device authentication and authorization
- **MQTT topic convention:** `hospital/{ward}/{device_id}/vitals`
- **IoT Rule:** forwards matched topics to Kinesis Data Stream
- **Device provisioning:** optional `POST /devices/register` via IoT Core device provisioning

**Traffic flow:**
Simulated sensor publishes MQTT message → authenticated via X.509 cert → IoT Core receives → IoT Rule matches topic pattern → routes to Kinesis Data Stream

## Key Constraints

- **MQTT publish, not REST** — device ingestion is an MQTT publish, not a REST call
- **Per-device X.509 certificate** — each sensor has its own certificate for authentication
- **IoT Policy** — governs what topics each device can publish to
- **Topic structure:** `hospital/{ward}/{device_id}/vitals` — hierarchical, supports filtering
- **IoT Rule routes to Kinesis** — not directly to Lambda (Kinesis provides buffering and replay)
- **PrivateLink path required** — sensor traffic arrives via IPsec tunnel → VGW → PrivateLink endpoint, not public IoT Core endpoint
- **Design as though HIPAA-grade data were involved** — even though this is simulated data

## Naming Conventions

- **Topic pattern:** `hospital/{ward}/{device_id}/vitals`
- **Device identity:** IoT Thing name matches device_id
- **Certificate:** per-device X.509 certificate
- **IoT Rule:** routes to Kinesis stream
- **Optional future endpoints:** `GET /vitals/{device_id}?range=...`, `POST /alerts/subscribe`, `DELETE /alerts/subscribe/{id}`

## Implementation Status

- **Phase:** Not yet started
- **IoT Things:** Not registered
- **Certificates:** Not generated
- **IoT Policies:** Not created
- **IoT Rules:** Not configured
- **Kinesis destination:** Not created yet (covered in 04-streaming-storage.md)
