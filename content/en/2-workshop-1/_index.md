---
weight: 2
title: "Workshop 1: Social Media Sentiment Sentinel"
date: 2026-02-25
chapter: true
pre: "<b>2. </b>"
---

# Social Media Sentiment Sentinel

Welcome to the comprehensive project for building an automated Serverless YouTube comment sentiment analysis system (Serverless Data Pipeline).

In this project, we architect an end-to-end Big Data solution addressing key engineering challenges:
1. **Decoupled Data Ingestion:** Leveraging Amazon SQS as a resilient buffer combined with AWS Lambda to crawl multi-threaded data from YouTube Data API v3.
2. **Generative AI Transformation:** Integrating Large Language Models (LLMs) to deeply analyze contextual sarcasm, slang, and multilingual sentiments (Vietnamese, English, etc.).
3. **Multi-tier Data Lake Architecture:** Establishing Bronze/Silver storage layers on Amazon S3 with temporal partitioning (`year/month/day`).
4. **Serverless BI & Analytics:** Initializing schema-on-read metadata catalogs via Amazon Athena and building interactive real-time Business Intelligence dashboards on Amazon QuickSight.

> **Version Note (Post-Review Optimization):** The system has been deployed, verified with real execution outputs (screenshots below), and cleaned up following FinOps guidelines. This updated revision optimizes the architecture diagram and production code for Workshop 1 (standardizing on **Amazon Bedrock Claude 3 Haiku**, adding an **SQS DLQ** for `YoutubeVideoQueue`, and introducing an **SQS Fan-out queue `CommentBatchQueue`** at 50 comments/batch) to eliminate Lambda timeout bottlenecks and control AI inference costs.

---

### Live System Demonstration (Interactive BI Dashboard)

Below is the complete Business Intelligence (BI) Dashboard constructed directly from real crawled data and analyzed by Generative AI:

![Amazon QuickSight BI Dashboard - Social Media Sentiment Analysis](/aws-project/images/youtube/Quicksight-Dashboard-Full.png)

> **Key Highlights of the Dashboard:**
> - **Sentiment Distribution (Donut Chart):** Visual breakdown of POSITIVE, NEGATIVE, and NEUTRAL community responses.
> - **Language Distribution (Donut Chart):** Real-time monitoring of language diversity across crawled YouTube videos (VI, EN, ID, TL).
> - **Detailed Audit Table:** Granular validation table presenting original comment text, Vietnamese contextual summaries, and AI-classified sentiment labels.

---

## Operational Cost Estimation (FinOps & Cost Analysis)

Architected with a **100% Serverless mindset**, this solution maximizes both AWS Always Free Tier and 12-month Free Tier benefits. Costs scale strictly with actual processed video and comment volume:

| AWS Service | Configuration & Usage Volume | AWS Free Tier Coverage | Estimated Monthly Cost |
| :--- | :--- | :--- | :--- |
| **YouTube Data API v3** | Crawl metadata & comments (~10,000 units/day) | Free quota of 10,000 units/day from Google Cloud Console | **$0.00 USD** |
| **Amazon SQS** | Standard Queue decoupling Producer & Ingestor (~5,000 msgs/mo) | 1,000,000 requests/month permanently free | **$0.00 USD** |
| **AWS Lambda** | 3 functions: Producer, Ingestor, Transformer (~10,000 runs/mo, 256MB) | 1,000,000 requests & 400,000 GB-seconds/month free | **$0.00 USD** |
| **Amazon DynamoDB** | Video ID deduplication table (On-Demand Mode, < 10 MB) | 25 GB Storage & 25 WCU/RCU permanently free | **$0.00 USD** |
| **Amazon S3 Data Lake** | Bronze (Raw) & Silver (Processed) Layers (~300 MB) | 5 GB Standard Storage, 20,000 GET, 2,000 PUT | **$0.00 USD** |
| **Amazon Bedrock (AI)** | Anthropic **Claude 3 Haiku** (~2,000 comments = ~300K tokens) | $0.25 / 1M input tokens, $1.25 / 1M output tokens (or fallback = $0) | **~$0.15 – $0.30 USD** |
| **Amazon Athena** | Ad-hoc SQL queries scanning partitioned S3 data (< 200 MB) | $5.00 / 1 TB scanned | **<$0.01 USD** |
| **Amazon QuickSight** | 1 Author User building Business Intelligence Dashboards | 30-Day Free Trial for 1 Author User | **$0.00 USD** *(trial)* |
| **TOTAL** | **Complete end-to-end AI sentiment pipeline** | | **~$0.15 – $0.30 USD / month** |

> [!TIP]
> **FinOps Highlight:** Decoupling the pipeline with **Amazon SQS** buffers input volume and controls Generative AI invocation costs through batching. When utilizing fallback keyword-based classification, operational maintenance cost is essentially **$0.00 USD**!