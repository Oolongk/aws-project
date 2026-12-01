---
weight: 5
date: 2026-07-06
title: "Automation & Observability"
chapter: false
pre: "<b>6.5. </b>"
---
EventBridge Scheduler triggers Daily Ingestion on a daily schedule. An EventBridge Rule watching `Glue Job State Change` (`SUCCEEDED`) then triggers the Glue PySpark QMJ Transform job, and S3 `ObjectCreated` notifications invoke Lambda QMJ Loader for single-partition DynamoDB ingestion (without a separate Glue Workflow orchestrator).

{{% children %}}