---
weight: 5
date: 2026-07-06
title: "Automation và Observability"
chapter: false
pre: "<b>6.5. </b>"
---

EventBridge Scheduler kích hoạt Daily Ingestion theo lịch mỗi ngày. Sau đó, một EventBridge Rule theo dõi sự kiện Glue Job State Change (`SUCCEEDED`) tự động kích hoạt Glue PySpark QMJ Transform, và S3 `ObjectCreated` event kích hoạt Lambda QMJ Loader nạp single-partition vào DynamoDB (không dùng Glue Workflow độc lập).

{{% children %}}