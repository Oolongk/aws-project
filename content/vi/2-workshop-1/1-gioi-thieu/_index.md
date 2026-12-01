---
weight: 1
date: 2026-02-25
title: "Giới thiệu và Kiến trúc"
chapter: false
pre: "<b>2.1. </b>"
---

## Bài toán đặt ra
Các thương hiệu cần hiểu khách hàng nói gì về họ trên mạng xã hội. Việc đọc thủ công hàng ngàn comment là bất khả thi, và các công cụ truyền thống không hiểu được sự "châm biếm" (Sarcasm).

## Kiến trúc Serverless (Event-Driven)

Hệ thống được thiết kế theo mô hình **Event-Driven Architecture** với 3 tầng chính:

1.  **Ingestion Layer:** Thu thập dữ liệu thô.
2.  **AI Processing Layer:** Xử lý và phân tích bằng AI.
3.  **Serving & BI Layer:** Truy vấn và hiển thị.

![Sơ đồ kiến trúc hệ thống](/aws-project/images/youtube/architecture_diagram.png)
    

### Điểm nhấn công nghệ
* **AWS Lambda & Amazon SQS Fan-out:** Tách rời `Producer_Lambda` → `YoutubeVideoQueue` (kèm `SQS DLQ`) → `Ingestor_Lambda` (vai trò Consumer) lưu Raw JSON xuống S3 và chia lô `50 bình luận/batch` đẩy qua `CommentBatchQueue` để `Transformer_Lambda` xử lý song song.
* **Amazon Bedrock (Claude 3 Haiku):** Trí tuệ nhân tạo đọc hiểu ngữ cảnh, tiếng lóng và tóm tắt cảm xúc đa ngôn ngữ với chi phí tối ưu.
* **Amazon S3 & DynamoDB:** Data Lake lưu trữ phân vùng `raw_data/` & `processed_data/` cùng bảng chống trùng lặp bình luận/video.
* **Kỹ thuật "Traffic Cop":** Kiểm soát luồng dữ liệu qua SQS và giới hạn lô để tránh cạn quota YouTube API và timeout Lambda.