---
weight: 4
title: "Workshop 3: Clickstream AI Data Lakehouse"
date: 2026-06-25
chapter: false
pre: "<b>4. </b>"
---


## Bài toán đặt ra
Trong kỷ nguyên số, việc thấu hiểu hành vi người dùng (độc giả) theo thời gian thực chính là chìa khóa sống còn của các nền tảng báo điện tử. Việc xử lý luồng dữ liệu clickstream khổng lồ (dạng JSON phi cấu trúc) đòi hỏi một hệ thống tự động hóa hoàn toàn từ khâu thu thập, nén, biến đổi dữ liệu (ETL) cho đến việc đưa vào mô hình AI để gợi ý bài viết cá nhân hóa, đồng thời phải tối ưu chi phí vận hành tiệm cận mức $0.

## Kiến trúc Serverless (Event-Driven)

Hệ thống được thiết kế theo mô hình **Event-Driven Architecture** (Kiến trúc hướng sự kiện) và kiến trúc Zero-ETL với 3 tầng xử lý chính:

1. **Ingestion Layer:** Thu thập dữ liệu clickstream thời gian thực từ giả lập và nén tự động on-the-fly từ JSON sang định dạng cột (Parquet).
2. **Orchestration & ETL Layer:** Điều phối toàn bộ workflow, khắc phục triệt để lỗi "Race Condition" giữa các dịch vụ, và gọi SQL Serverless để biến đổi dữ liệu sang định dạng chuẩn cho AI.
3. **Storage & AI Layer:** Lưu trữ dữ liệu khổng lồ trên Data Lake và huấn luyện mô hình Trí tuệ Nhân tạo (Recommender System) với chiến lược quản trị chi phí khắt khe.

> **Ghi chú phiên bản (Post-Review Optimization):** Hệ thống đã được triển khai, kiểm chứng kết quả thực tế (ảnh minh họa ở mục Verification) và thực hiện Clean-up theo chuẩn FinOps. Phiên bản cập nhật này tối ưu hóa sơ đồ kiến trúc và mã nguồn hướng Production cho Workshop 3 (chuyển sang **Step Functions Polling Loop (`GetCrawler` + `Choice`)**, tích hợp trực tiếp **`athena:startQueryExecution.sync`** bỏ vòng lặp chờ trong Lambda, và **Incremental Partition Pruning 4 cột** `year/month/day/hour`) nhằm khắc phục triệt để giới hạn timeout và giảm >95% lượng dữ liệu Athena phải quét.

![Sơ đồ kiến trúc hệ thống Clickstream](/aws-project/images/Clickstream/Clicksteam-Diagram.png?featherlight=false&width=90pc)

### Điểm nhấn công nghệ
* **Amazon Kinesis Data Firehose:** Cổng tiếp nhận luồng dữ liệu streaming và ép kiểu trực tiếp JSON sang Parquet theo phân vùng Hive `year/month/day/hour/` dựa vào AWS Glue Schema.
* **AWS Step Functions:** "Nhạc trưởng" điều phối toàn bộ workflow bằng **Native Polling Loop (`GetCrawler` + `Choice`)** và **Native Integration (`athena:startQueryExecution.sync`)**, khắc phục hoàn toàn lỗi Race Condition và timeout 15 phút của Lambda.
* **AWS Lambda & Amazon Athena:** Lambda chỉ đóng vai trò query builder (`<100ms`) sinh SQL **Incremental Partition Pruning** theo 4 cột `year/month/day/hour` cho Athena chạy trực tiếp qua Step Functions `.sync`.
* **Amazon S3:** Kho lưu trữ vật lý (Data Lake) chứa file Parquet và CSV.
* **Amazon Personalize:** Mô hình học máy tự động (AutoML) gợi ý bài viết kết hợp chiến lược FinOps "Hit and Run" siêu tiết kiệm.

---

## Ước tính Chi phí Vận hành (FinOps & Cost Estimation)

Dự án Clickstream AI Data Lakehouse kết hợp giữa luồng streaming và trí tuệ nhân tạo (Machine Learning/AutoML). Toàn bộ hệ thống được xây dựng theo kiến trúc Serverless Event-Driven và áp dụng triệt để chiến lược **FinOps** giúp tối ưu hóa chi phí:

| Dịch vụ AWS | Cấu hình & Quy mô sử dụng | Bậc miễn phí (AWS Free Tier) | Chi phí ước tính (Tháng) |
| :--- | :--- | :--- | :--- |
| **Amazon Kinesis Data Firehose** | Tiếp nhận luồng clickstream, convert trực tiếp JSON sang Parquet (~100 MB) | $0.029/GB ingested + $0.018/GB data format conversion | **<$0.02 USD** |
| **Amazon S3** | Data Lake chứa Parquet data, Glue metadata và dataset tương tác người dùng | 5 GB Standard Storage, 20,000 GET, 2,000 PUT | **$0.00 USD** |
| **AWS Glue Data Catalog & Crawler** | Crawler tự động trích xuất schema phân vùng Parquet (chạy 1-2 lần, 2 DPU) | 1 triệu metadata requests miễn phí; Crawler tính $0.44/DPU-giờ | **~$0.03 – $0.05 USD** |
| **AWS Step Functions** | Điều phối State Machine: Native Polling Crawler → Lambda build query → `athena:startQueryExecution.sync` → SNS | 4,000 state transitions miễn phí vĩnh viễn mỗi tháng | **$0.00 USD** |
| **AWS Lambda** | Tạo chuỗi SQL Incremental Partition Pruning & đường dẫn S3 theo giờ (`<100ms`, không vòng lặp chờ) | 1,000,000 requests & 400,000 GB-giây/tháng miễn phí | **$0.00 USD** |
| **Amazon Athena** | Truy vấn Incremental SQL (Partition Pruning 4 cột `year/month/day/hour`), gọi qua Step Functions `.sync` | $5.00 / 1 TB dữ liệu quét (giảm >95% lượng quét, < 100 MB/tháng) | **<$0.01 USD** |
| **Amazon Personalize** | Huấn luyện mô hình Recommender System (User-Personalization) & tạo Campaign | **Miễn phí 2 tháng đầu**: 100 giờ huấn luyện + 20,000 TPS-giờ/tháng | **$0.00 USD** |
| **Amazon SNS** | Gửi email thông báo khi Step Functions hoàn thành toàn bộ workflow | 1,000 email notifications/tháng miễn phí vĩnh viễn | **$0.00 USD** |
| **TỔNG CỘNG** | **Hệ thống AI Data Lakehouse xử lý streaming và huấn luyện mô hình** | | **~$0.05 – $0.10 USD / tháng** |

> [!TIP]
> **Điểm sáng FinOps – Chiến lược "Hit-and-Run" cho Amazon Personalize:**
> Amazon Personalize cung cấp 2 tháng trải nghiệm miễn phí hào phóng, tuy nhiên Campaign (Serving Endpoint) có tính phí duy trì theo giờ nếu để chạy liên tục sau khi hoàn thành thử nghiệm. Dự án áp dụng quy tắc **Hit-and-Run**: Sau khi huấn luyện mô hình, kiểm tra gợi ý (GetRecommendations) và đánh giá độ chính xác (Offline Metrics), chúng ta tiến hành xóa Campaign hoặc thiết lập kịch bản tự động dọn dẹp. Kết hợp cùng việc **Kinesis Firehose nén Parquet on-the-fly** (giảm 80% dung lượng S3 và phí quét Athena), toàn bộ hệ thống thực hành Big Data & AI chỉ tiêu tốn chưa đến **$0.10 USD**!

---

## Nội dung

{{% children %}}