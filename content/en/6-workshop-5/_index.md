---
weight: 6
title: "Workshop 5: US Stock Screener Pipeline"
date: 2026-07-06
chapter: true
pre: "<b>6. </b>"
---
# US Stock Screener Pipeline

US Stock Screener Pipeline is a Data Engineering project that builds an end-to-end quantitative pipeline to ingest, normalize, and score S&P 500 stocks using Quality Minus Junk (QMJ) metrics, displaying results on a web frontend.

The objective of the project extends beyond fetching stock prices: the pipeline maintains historical datasets, segregates Raw and Processed zones, and provides a serving layer for QMJ ticker lookups.

## Project Objectives

| Objective | Project Solution |
|---|---|
| Ingest S&P 500 stock data | Fetch the ticker list from Wikipedia and market data from Yahoo Finance via `yfinance` |
| Build historical data | Local Backfill Script fetches price data from 2023 and writes by actual trading date |
| Update data daily | AWS Glue Python Shell fetches the latest price snapshot, Company Info, and Financials snapshot |
| Normalize input data | Enforce schema, convert column names to `snake_case`, cast metrics to `float64`, and date fields to `string` |
| Compute quantitative scores | AWS Glue PySpark computes profitability, growth, safety, value, momentum, and QMJ score |
| Serve data to the Web | Lambda QMJ Loader loads Processed Parquet into DynamoDB; Lambda Reader returns data to the API and Frontend |

## Key Deliverables

After completing the pipeline, the system creates three primary data layers:

| Data Layer | Location | Role |
|---|---|---|
| Raw Zone | `s3://stock-screener-raw-your-name/raw_us_market/` | Store normalized raw data from Backfill and Daily Ingestion |
| Processed Zone | `s3://stock-screener-processed-your-name/processed_qmj/as_of_date=YYYY-MM-DD/` | Store QMJ-scored, ranked Parquet output by date |
| Serving Store | DynamoDB table `qmj_screener` | Store data projected by `ticker` and `snapshot_date` for fast API queries |

Users can enter a ticker (e.g., `AAPL`) on the Web Frontend to view QMJ score history and metrics for stock screening.


![US Stock Screener Pipeline Architecture](/aws-project/images/stock-screener/diagram.jpg?featherlight=false&width=90pc)

## Architecture Layers

| Layer | Component | Responsibility |
|---|---|---|
| Data Sources | Wikipedia, Yahoo Finance, yfinance | Provide S&P 500 tickers, prices, Company Info, and Financials |
| Ingestion Layer | Local Backfill Script, Glue Python Shell | Load historical data and update daily into Raw Zone |
| Storage Layer | Amazon S3 Raw Zone, Amazon S3 Processed Zone | Store Snappy-compressed Parquet by processing stage |
| Processing Layer | AWS Glue PySpark | Clean, deduplicate, compute metrics and QMJ ranking |
| Serving Layer | S3 Event Notification, Lambda QMJ Loader, DynamoDB | Convert analytical dataset into API-optimized data |
| Presentation Layer | Lambda Reader, API Gateway, Static Web Frontend | Provide API and display QMJ information to users |

## Core Datasets

| Dataset | Description | Source |
|---|---|---|
| `us_prices_raw.parquet` | Trading prices by ticker and `price_date` | Local Backfill and Glue Python Shell |
| `us_company_info.parquet` | Company information snapshot | Local Backfill and Glue Python Shell |
| `us_financials_raw.parquet` | Quarterly or annual financial reports | Glue Python Shell |
| QMJ Processed Parquet | QMJ score, rank, profitability, growth, safety, value, and momentum | Glue PySpark Transform |
| `qmj_screener` | API-serving data by `ticker` and `snapshot_date` | Lambda QMJ Loader |

## Design Principles

| Principle | Application in Project |
|---|---|
| Schema parity | Backfill and Daily Ingestion normalize all column names, data types, and date formats before writing Parquet |
| Partitioning | Prices partitioned by trading date; Company Info and Financials partitioned by pipeline run date |
| Reprocessing | Glue Transform can be re-run from Raw Zone when QMJ formulas change, without re-crawling source data |
| Idempotent serving write | Lambda Loader uses `ticker` and `snapshot_date` as composite write key to prevent duplicate DynamoDB records |
| Separation of concerns | S3 Processed is the analytical source of truth; DynamoDB is only a serving projection for Web/API |

---

## Operational Cost Estimation (FinOps & Cost Estimation)

The US Stock Screener Pipeline is engineered for optimal balance between quantitative financial compute performance and cloud infrastructure costs. Below is the itemized cost breakdown for automated daily pipeline execution:

| AWS Service | Configuration & Usage Scale | AWS Free Tier | Estimated Monthly Cost |
| :--- | :--- | :--- | :--- |
| **Local Backfill Script** | Historical ingestion (2023–present) run on local workstation, uploaded to S3 | Local workstation compute resource | **$0.00 USD** |
| **AWS Glue (Python Shell)** | Daily S&P 500 ingestion from Yahoo Finance (allocated **0.0625 DPU**, runs ~3–5 min/day) | $0.44 / DPU-hour $\times$ 0.0625 DPU $\times$ ~2.5 hrs/month | **~$0.07 USD** |
| **Amazon S3** | Raw Zone + Processed Zone + Frontend Static Hosting (~300 MB Parquet) | 5 GB Standard Storage, 20,000 GET, 2,000 PUT | **$0.00 USD** |
| **AWS Glue (PySpark)** | QMJ metric scoring job for 500 stocks (2 Workers G.1X, runs 3 min/day $\approx$ 3 DPU-hours/month) | $0.44 / DPU-hour for Spark ETL engine | **~$1.32 USD** |
| **AWS Lambda** | Lambda QMJ Loader (DynamoDB batch writes) + Lambda Reader (API backend) | 1,000,000 requests & 400,000 GB-seconds/month free | **$0.00 USD** |
| **Amazon DynamoDB** | Table `qmj_screener` in On-Demand capacity mode, storing ~500 records/day | 25 GB Storage & 25 WCU/RCU free forever | **$0.00 USD** |
| **Amazon API Gateway** | HTTP API v2 serving real-time QMJ ticker queries to the Frontend | 1,000,000 requests/month free (first 12 months) | **$0.00 USD** |
| **TOTAL** | **Automated daily quantitative QMJ ingestion, transformation & serving** | | **~$1.40 – $1.60 USD / month** |

> [!TIP]
> **FinOps Highlights & Architectural Considerations:**
> 1. **95% Ingestion Cost Savings with AWS Glue Python Shell:** Instead of spinning up a heavyweight Spark cluster (minimum 2 DPUs $\approx$ $0.88/hr) merely to invoke REST APIs and pull price snapshots for 500 tickers, the pipeline leverages **AWS Glue Python Shell at 0.0625 DPU** (1/16 DPU $\approx$ $0.0275/hr). This slashes daily crawler execution costs down to a negligible **~$0.07 USD/month**.
> 2. **Event-Driven Direct Flow vs. SQS Decoupling:** For scheduled daily batch drops (1 file per day), direct **S3 Event Notification $\rightarrow$ Lambda QMJ Loader** is lightweight, serverless, and incurs zero idle costs. For high-throughput enterprise environments with multiple concurrent file drops, an **Amazon SQS buffer (with Dead-Letter Queue - DLQ)** can be seamlessly introduced between S3 and Lambda to prevent throttling and guarantee at-least-once delivery, staying entirely within SQS's 1 million free monthly requests!

---

## Document Scope

This guide covers project deployment in the following phases:

| Chapter | Content |
|---|---|
| Chapter 1 | AWS resource preparation, S3 zones, IAM Roles, and data contract |
| Chapter 2 | Local Backfill and Glue Python Shell Daily Ingestion |
| Chapter 3 | Glue PySpark QMJ Transformation |
| Chapter 4 | Lambda QMJ Loader, DynamoDB, Lambda Reader, API Gateway, and Web Frontend |
| Chapter 5 | Daily Ingestion Automation and Pipeline Observability |
| Chapter 6 | Testing evidence archival and AWS resource cleanup |

{{% children %}}