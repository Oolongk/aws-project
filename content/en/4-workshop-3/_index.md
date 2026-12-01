---
weight: 4
title: "Workshop 3: Clickstream AI Data Lakehouse"
date: 2026-06-25
chapter: false
pre: "<b>4. </b>"
---


## Problem Statement
In the digital age, understanding user (reader) behavior in real time is the key to survival for electronic newspaper platforms. Processing massive clickstream data (unstructured JSON) requires a fully automated system from data ingestion, compression, and transformation (ETL) to feeding it into an AI model for personalized article recommendations, while optimizing operational costs close to $0.

## Serverless Architecture (Event-Driven)

The system is designed following the **Event-Driven Architecture** and Zero-ETL architecture with 3 main processing layers:

1. **Ingestion Layer:** Collects real-time clickstream data from an emulator and automatically compresses it on-the-fly from JSON to columnar format (Parquet).
2. **Orchestration & ETL Layer:** Orchestrates the entire workflow, completely resolving "Race Condition" errors between services, and invokes Serverless SQL to transform data into standard formats for AI.
3. **Storage & AI Layer:** Stores massive amounts of data on a Data Lake and trains an Artificial Intelligence model (Recommender System) with a strict cost management strategy.

> **Version Note (Post-Review Optimization):** The system has been deployed, verified with real execution outputs (screenshots in the Verification section), and cleaned up following FinOps guidelines. This updated revision optimizes the orchestration flow and SQL ETL code for Workshop 3 (adopting a **Step Functions Polling Loop (`GetCrawler` + `Choice`)**, direct **`athena:startQueryExecution.sync`** integration replacing Lambda polling loops, and **4-column Incremental Partition Pruning** `year/month/day/hour`) to eliminate timeout risks and reduce Athena scan volume by >95%.

![Clickstream system architecture diagram](/aws-project/images/Clickstream/Clicksteam-Diagram.png?featherlight=false&width=90pc)

### Technology Highlights
* **Amazon Kinesis Data Firehose:** Streams ingestion gateway converting JSON directly to Snappy Parquet into Hive-style partitions `year/month/day/hour/` via AWS Glue Schema.
* **AWS Step Functions:** Orchestrates the end-to-end pipeline using a **Native Polling Loop (`GetCrawler` + `Choice`)** and **`athena:startQueryExecution.sync`**, eliminating Race Conditions and Lambda timeout constraints.
* **AWS Lambda & Amazon Athena:** Lambda acts as a lightweight query builder (`<100ms`) generating **Incremental Partition Pruning** SQL (`year/month/day/hour`) executed natively by Athena via Step Functions `.sync`.
* **Amazon S3:** Physical storage repository (Data Lake) containing Parquet and CSV files.
* **Amazon Personalize:** Automated machine learning model (AutoML) for recommending articles, combined with an ultra-saving FinOps "Hit and Run" strategy.

---

## Operational Cost Estimation (FinOps & Cost Estimation)

The Clickstream AI Data Lakehouse project merges real-time streaming pipelines with machine learning (AutoML). The entire architecture is built on a Serverless Event-Driven paradigm and strictly applies **FinOps** cost optimization principles:

| AWS Service | Configuration & Usage Scale | AWS Free Tier | Estimated Monthly Cost |
| :--- | :--- | :--- | :--- |
| **Amazon Kinesis Data Firehose** | Ingest clickstream events, convert JSON to Parquet on-the-fly (~100 MB) | $0.029/GB ingested + $0.018/GB data format conversion | **<$0.02 USD** |
| **Amazon S3** | Data Lake hosting raw Parquet, Glue metadata, and user interactions CSV | 5 GB Standard Storage, 20,000 GET, 2,000 PUT | **$0.00 USD** |
| **AWS Glue Data Catalog & Crawler** | Crawler automatically discovers Parquet schema & partitions (1–2 runs, 2 DPUs) | 1M free metadata requests; Crawler charged at $0.44/DPU-hour | **~$0.03 – $0.05 USD** |
| **AWS Step Functions** | Orchestrates State Machine: Native Polling Crawler → Lambda query builder → `athena:startQueryExecution.sync` → SNS | 4,000 state transitions/month free forever | **$0.00 USD** |
| **AWS Lambda** | Builds Incremental Partition Pruning SQL & hourly S3 path (`<100ms`, zero polling loop) | 1,000,000 requests & 400,000 GB-seconds/month free | **$0.00 USD** |
| **Amazon Athena** | Executes Incremental SQL (4-column `year/month/day/hour` Partition Pruning) via Step Functions `.sync` | $5.00 / 1 TB data scanned (>95% scan reduction, < 100 MB/month) | **<$0.01 USD** |
| **Amazon Personalize** | Trains Recommender System model (User-Personalization) & creates test Campaign | **Free for first 2 months**: 100 training hours + 20,000 TPS-hours/month | **$0.00 USD** |
| **Amazon SNS** | Sends email alerts upon Step Functions workflow completion/failure | 1,000 email notifications/month free forever | **$0.00 USD** |
| **TOTAL** | **End-to-end Streaming AI Data Lakehouse & Model Training** | | **~$0.05 – $0.10 USD / month** |

> [!TIP]
> **FinOps Highlight – "Hit-and-Run" Strategy for Amazon Personalize:**
> Amazon Personalize offers a generous 2-month Free Tier. However, active Campaigns (real-time inference endpoints) incur hourly standby charges if left running indefinitely after testing. This workshop teaches the **Hit-and-Run** best practice: after training the model, querying recommendations (`GetRecommendations`), and evaluating offline metrics, we immediately tear down the active Campaign or automate cleanup. Coupled with **Kinesis Firehose on-the-fly Parquet conversion** (reducing S3 storage footprint and Athena scan volume by 80%), the entire Big Data & AI pipeline costs less than **$0.10 USD**!

---

## Contents

{{% children %}}