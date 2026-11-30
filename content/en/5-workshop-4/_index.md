---
weight: 5
title: "Workshop 4: Dota 2 Data Lakehouse & Live Dashboard"
date: 2026-06-29
chapter: true
pre: "<b>5. </b>"
---

# Introduction: Dota 2 Meta Analytics Data Lakehouse

Dota 2 is not only a billion-dollar eSports title with the world's most prestigious tournament (The International), but behind it lies a **massive Big Data goldmine**. Every second, millions of movement decisions, skill usages, and item purchases by professional players are systematically recorded.

**Problem Statement:** *How can we collect hundreds of thousands of complex JSON files from an API, clean them, and analyze which "Meta" (which Heroes or items currently have the highest win rate) to serve players for real-time lookup... without "burning through" server maintenance costs?*

This project is the answer. It guides you step-by-step in building a **100% Serverless Data Lakehouse** on AWS. By rigorously applying **FinOps (cloud cost optimization)** and **Decoupling (architecture separation)** principles, this system can process massive amounts of data at a cost approaching... zero!

---

## System Architecture

This project is designed to Enterprise architecture standards, clearly divided into 4 independent layers (Swimlanes). This separation ensures that if one layer fails (e.g., the API goes down), the other layers continue to operate normally (Fault Tolerance).

![Dota 2 Serverless Data Pipeline](/aws-project/images/dota2/Dota2-Pipeline.png?featherlight=false&width=90pc)

### Data Flow Details:

**1. Ingestion & Automation Layer**
* **Action:** Uses **AWS Lambda** (triggered daily via **EventBridge Cron**) to call the OpenDota API.
* **Result:** Fetches professional match data in `JSON` format and ingests directly into **Amazon S3 (Raw Zone)**. Data is partitioned by the standard `dt=YYYY-MM-DD` from the start.

**2. Processing / ETL Layer**
* **Action:** When new JSON files land in the S3 Raw Zone (`Object Created`), with **Send notifications to Amazon EventBridge** enabled on the `S3 Raw Bucket` (since S3 Event Notifications do not support triggering Glue directly), S3 emits events to **Amazon EventBridge**. An **EventBridge Rule** captures this event pattern and triggers the **AWS Glue Workflow** (containing `dota2_etl_job`) to execute. This decoupled event-driven pattern isolates storage from compute according to AWS best practices.
* **Result:** Glue jobs parse JSON, flatten 10-player data arrays into tabular schemas, and output Snappy-compressed `Parquet` files to **Amazon S3 (Processed Zone)**.

**3. Analytics Layer**
* **Action:** Configures **Amazon Athena** integrated with **AWS Glue Data Catalog** (storing the `dota2_matches` Metadata Table schema, Parquet format, and S3 location) so data engineers can run ad-hoc SQL queries directly on S3 Processed data.
* **Optimization:** Implements **Partition Projection** inside the Catalog table's `TBLPROPERTIES` instead of Glue Crawlers, enabling Athena to infer new partitions automatically while accelerating queries and minimizing scan costs.

**4. Serving & API Layer**
* **Action:** AWS Glue calculates aggregated metrics (Winrate, Pickrate) and upserts them directly into **Amazon DynamoDB**.
* **Serving the UI:** When a user accesses a static Web page (hosted on S3 Static Hosting), the Web calls HTTP API Gateway → Lambda Backend → Reads DynamoDB and returns results (latency below 100ms).
* **FinOps Strategy:** Static data such as hero images, item names, and skill descriptions are not stored in the Data Lake to reduce costs. The Frontend fetches them directly from the game's library API (Direct Fetch).

![Dota 2 Meta Analytics Live Dashboard](/aws-project/images/dota2/5-api-and-ui/dota2-live-dashboard-demo-1.png?featherlight=false&width=90pc)

---

## Operational Cost Estimation (FinOps & Cost Analysis)

Adhering strictly to **FinOps principles** and the **Serverless Event-Driven** paradigm, this pipeline only consumes computing resources when data actually arrives (100% Pay-as-you-go). Below is the itemized monthly cost breakdown:

| AWS Service | Configuration & Usage Volume | AWS Free Tier Coverage | Estimated Monthly Cost |
| :--- | :--- | :--- | :--- |
| **Amazon S3** | Raw Zone (JSON) + Processed Zone (Parquet) + Static Web (~500 MB) | 5 GB Standard Storage, 20,000 GET, 2,000 PUT | **$0.00 USD** |
| **AWS Lambda** | Data Ingestion (1/day) + Backend API `/metrics` queries | 1,000,000 requests & 400,000 GB-seconds/month | **$0.00 USD** |
| **Amazon EventBridge** | EventBridge Schedule (Cron 2AM) + Rule listening to S3 events | Default AWS service events are 100% free | **$0.00 USD** |
| **AWS Glue (PySpark)** | Glue 4.0 Spark Job, 2 Workers (G.1X), runs ~2 mins/day (~1.5 DPU-hours/month) | No Free Tier for Glue Spark ETL | **~$0.66 – $0.88 USD** |
| **Amazon DynamoDB** | On-Demand mode (Pay-per-request), storing ~3,700 metrics records | Always-free tier: 25 GB Storage & 25 WCU/RCU | **$0.00 USD** |
| **Amazon Athena** | Ad-hoc SQL queries with Partition Projection (scans < 500 MB/month) | $5.00 / 1 TB scanned | **<$0.01 USD** |
| **Amazon API Gateway** | HTTP API v2 serving hero metric endpoints | 1,000,000 calls/month free in first 12 months | **$0.00 USD** |
| **Data Transfer (DTO)** | Direct Fetch images from Steam CDN, only JSON transmitted | 100 GB Free Data Transfer Out per month | **$0.00 USD** |
| **TOTAL** | **Automated daily production-grade Data Lakehouse** | | **~$0.80 – $1.00 USD / month** |

> [!TIP]
> **FinOps Highlight:** Compared to traditional monolithic data infrastructures running persistent cloud instances (EC2 $t3.medium$ + RDS PostgreSQL + Managed Airflow costing **$80 – $150 USD/month**), this **Serverless Data Lakehouse** architecture reduces operational expenses by **over 99%**, bringing enterprise Big Data processing within a zero-cost student/portfolio tier.

---

## What Will You Learn From This Project?

Upon completing this series, you will master practical skills of a **Modern Data Engineer**:

1. **Serverless Orchestration:** Connect Lambda, S3, Glue, and EventBridge into a fully automated pipeline without managing a single server.
2. **PySpark ETL:** Perform complex data transformations (Flattening Arrays) and apply the Parquet compression standard.
3. **Advanced Athena:** Master the Partition Projection technique.
4. **Cloud Security & FinOps:** Apply Least Privilege IAM Roles and cost optimization strategies (Pay-per-request DynamoDB, Parquet Snappy Compression).


{{% children %}}