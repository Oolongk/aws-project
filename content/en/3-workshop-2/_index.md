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

> **Version Note (Post-Review Optimization):** The system has been deployed, verified with real execution outputs (screenshots in the Verification section), and cleaned up following FinOps guidelines. This updated revision optimizes the architecture diagram and production code for Workshop 2 (adding an **SQS DLQ**, **7-day DynamoDB TTL** on `IoT_Fleet_Data`, and **30-minute Stateful Deduplication & Cooldown** via `IoT_Alert_State`) to eliminate Alert Fatigue and optimize storage cost.

![System Architecture Diagram](/aws-project/images/IoTSentinel/IoT-Sentinel-Diagram.png)

### System Architecture (Hot Path & Production Extension)

The system employs an **Event-Driven Serverless** architecture cleanly separated into 2 zones:

- **Core Implemented — Hot Path (Deployed in Practice):**
  - **AWS IoT Core (IoT Rule Action 1)** receives telemetry data (GPS, temperature) over MQTT/TLS and routes it to **Amazon SQS** (paired with **SQS DLQ** to isolate failed payloads).
  - **AWS Lambda (Processor)** processes records in batches and persists hot telemetry into **DynamoDB (`IoT_Fleet_Data`)** configured with a **7-day TTL** to optimize storage costs.
  - **Alert Fatigue Prevention:** Lambda checks per-truck state in **DynamoDB (`IoT_Alert_State`)** using **Stateful Deduplication & a 30-minute Cooldown** — dispatching only 01 `CRITICAL` email via **Amazon SNS** when a truck exceeds > 8°C (instead of sending hundreds of duplicate emails every 5 seconds), and automatically sending 01 `RESOLVED` email once temperature stabilizes.
- **Production Extension — Cold Path Analytics (Extension Design):**
  - From the same **AWS IoT Rule (Action 2)**, a parallel branch streams telemetry via **Amazon Data Firehose**, converting JSON to **Apache Parquet** for long-term storage on **Amazon S3 (Cold Archive)**.
  - Integrates **AWS Glue Data Catalog** and **Amazon Athena** to execute compliance SQL queries (*Cold-Chain Compliance Audit*) without adding load to the real-time alerting pipeline.

---

## Operational Cost Estimation (FinOps & Cost Analysis)

The IoT Fleet Sentinel architecture is engineered 100% on a **Serverless Event-Driven** paradigm. Sensors only publish lightweight telemetry upon triggers, incurring zero idle infrastructure overhead:

| AWS Service | Configuration & Usage Volume | AWS Free Tier Coverage | Estimated Monthly Cost |
| :--- | :--- | :--- | :--- |
| **AWS IoT Core** | MQTT telemetry for GPS & temperature metrics (~50,000 messages/month) | 2,250,000 messages/month free for 12 months | **$0.00 USD** |
| **AWS IoT Rules Engine** | Routes all telemetry to SQS (Action 1) and optional Cold Path archive (Action 2) | Included free with IoT Core Rule Actions | **$0.00 USD** |
| **Amazon SQS** | Decoupling buffer queue for telemetry (with SQS DLQ isolating failed payloads) | 1,000,000 requests/month permanently free | **$0.00 USD** |
| **AWS Lambda** | Batch-processes SQS messages, writes DynamoDB (7d TTL), checks `IoT_Alert_State` & triggers SNS | 1,000,000 requests & 400,000 GB-seconds/month free | **$0.00 USD** |
| **Amazon DynamoDB** | Telemetry and alert-state tables (`IoT_Fleet_Data` & `IoT_Alert_State`, < 50 MB) | 25 GB Storage & 25 WCU/RCU permanently free | **$0.00 USD** |
| **Amazon SNS** | Dispatches deduplicated `CRITICAL` / `RESOLVED` email notifications (~500 alerts/mo) | 1,000 email notifications/month permanently free | **$0.00 USD** |
| **TOTAL** | **Full 24/7 automated cold chain monitoring infrastructure** | | **$0.00 USD / month** |

> [!TIP]
> **FinOps Highlight:** Combining **AWS IoT Rules Engine** full telemetry routing into **Amazon SQS** batch processing with **Stateful 30-min Cooldown** and **7-day DynamoDB TTL** keeps full telemetry observability while suppressing duplicate email storms, running at **$0.00/month** within AWS Free Tier!