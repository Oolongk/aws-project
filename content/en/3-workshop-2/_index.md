---
weight: 3
pre: "<b>3. </b>"
title: "Workshop 2: IoT Fleet Monitoring System"
date: 2026-05-13
chapter: false
---

## The Problem
In the medical transport (vaccines) or frozen food industry, maintaining a stable temperature is a matter of survival. Manual monitoring is impossible with thousands of moving trucks, and just one cooling system failure can cause massive losses.

## Serverless Architecture (Event-Driven)

The system is designed following the **Event-Driven Architecture** model with 3 main layers:

1.  **Ingestion Layer:** Collects real-time GPS and temperature data from IoT devices on the trucks.
2.  **Processing & Buffering Layer:** Buffers the massive data stream and automatically processes logic to detect anomalies.
3.  **Storage & Alerting Layer:** Stores time-series data and triggers emergency alerts.

![System Architecture Diagram](/aws-project/images/IoTSentinel/IoT-Sentinel-Diagram.png)

### Technology Highlights
* **AWS IoT Core:** A secure gateway that receives MQTT data from thousands of devices.
* **Amazon SQS:** A "Shock absorber" (Buffer) that aggregates data, preventing system overload.
* **AWS Lambda:** Runs serverless Python code to process logic without managing servers.
* **Amazon DynamoDB:** A NoSQL Database that stores journey data at super high speed.
* **Amazon SNS:** Pushes emergency alerts via Email when the temperature exceeds the threshold.

---

## Operational Cost Estimation (FinOps & Cost Analysis)

The IoT Fleet Sentinel architecture is engineered 100% on a **Serverless Event-Driven** paradigm. Sensors only publish lightweight telemetry upon triggers, incurring zero idle infrastructure overhead:

| AWS Service | Configuration & Usage Volume | AWS Free Tier Coverage | Estimated Monthly Cost |
| :--- | :--- | :--- | :--- |
| **AWS IoT Core** | MQTT telemetry for GPS & temperature metrics (~50,000 messages/month) | 2,250,000 messages/month free for 12 months | **$0.00 USD** |
| **AWS IoT Rules Engine** | Filter anomaly events at ingestion (`temperature > 8.0`) | Included free with IoT Core Rule Actions | **$0.00 USD** |
| **Amazon SQS** | Decoupling buffer queue for temperature anomalies (~5,000 msgs/mo) | 1,000,000 requests/month permanently free | **$0.00 USD** |
| **AWS Lambda** | Processes SQS events, persists to DynamoDB & triggers SNS (~5k runs, 128MB) | 1,000,000 requests & 400,000 GB-seconds/month free | **$0.00 USD** |
| **Amazon DynamoDB** | Telemetry and anomaly event history tables (< 50 MB) | 25 GB Storage & 25 WCU/RCU permanently free | **$0.00 USD** |
| **Amazon SNS** | Emergency email dispatch to fleet managers (~500 alerts/mo) | 1,000 email notifications/month permanently free | **$0.00 USD** |
| **TOTAL** | **Full 24/7 automated cold chain monitoring infrastructure** | | **$0.00 USD / month** |

> [!TIP]
> **FinOps Highlight:** Using **AWS IoT Rules Engine** for edge evaluation filters normal readings directly at ingestion, forwarding only anomalies or scheduled rollups to downstream Lambda/DynamoDB. This eliminates 90% of redundant compute, ensuring ongoing operations at **$0.00/month** within AWS Free Tier!