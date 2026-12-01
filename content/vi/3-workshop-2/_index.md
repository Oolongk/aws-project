---
weight: 3
pre: "<b>3. </b>"
title: "Workshop 2: Hệ thống IoT Giám sát Đội xe"
date: 2026-05-13
chapter: false
---

## Bài toán đặt ra
Trong ngành vận tải y tế (vắc-xin) hoặc thực phẩm đông lạnh, việc duy trì nhiệt độ ổn định là yếu tố sống còn. Việc giám sát thủ công là không thể với hàng ngàn xe tải đang di chuyển, và chỉ một sự cố hỏng hệ thống làm mát cũng có thể gây thiệt hại khổng lồ.

## Kiến trúc Serverless (Event-Driven)

Hệ thống được thiết kế theo mô hình **Event-Driven Architecture** (Kiến trúc hướng sự kiện) với 3 tầng chính:

1.  **Ingestion Layer:** Thu thập dữ liệu GPS và nhiệt độ thời gian thực từ các thiết bị IoT trên xe tải.
2.  **Processing & Buffering Layer:** Đệm luồng dữ liệu khổng lồ và xử lý logic tự động để phát hiện bất thường.
3.  **Storage & Alerting Layer:** Lưu trữ chuỗi thời gian (time-series) và kích hoạt cảnh báo khẩn cấp.

> **Ghi chú phiên bản (Post-Review Optimization):** Hệ thống đã được triển khai, kiểm chứng kết quả thực tế (ảnh minh họa ở mục Verification) và thực hiện Clean-up theo chuẩn FinOps. Phiên bản cập nhật này tối ưu hóa sơ đồ kiến trúc và mã nguồn hướng Production (chuyển Claude 3 Haiku + SQS Fan-out ở WS1, Stateful Cooldown ở WS2, Step Functions Polling + Partition Pruning ở WS3) nhằm khắc phục triệt để các nút thắt về timeout, chi phí và alert fatigue.

![Sơ đồ kiến trúc hệ thống](/aws-project/images/IoTSentinel/IoT-Sentinel-Diagram.png)

### Kiến trúc Hệ thống (Hot Path & Production Extension)

Hệ thống áp dụng kiến trúc **Event-Driven Serverless** tách làm 2 phân vùng rõ ràng:

- **Core Implemented — Hot Path (Triển khai thực tế):**
  - **AWS IoT Core (IoT Rule Action 1)** nhận dữ liệu telemetry (GPS, nhiệt độ) qua MQTT/TLS và định tuyến vào **Amazon SQS** (kèm **SQS DLQ** cách ly gói tin lỗi).
  - **AWS Lambda (Processor)** xử lý theo lô, ghi dữ liệu nóng vào **DynamoDB (`IoT_Fleet_Data`)** có cấu hình **TTL 7 ngày** để tối ưu chi phí lưu trữ.
  - **Chống bão cảnh báo (Alert Fatigue):** Lambda đối chiếu trạng thái xe tại bảng **DynamoDB (`IoT_Alert_State`)** với cơ chế **Stateful Deduplication & Cooldown 30 phút** — chỉ gửi 01 email `CRITICAL` qua **Amazon SNS** khi xe mới vượt ngưỡng > 8°C (thay vì gửi hàng trăm email lặp lại mỗi 5 giây) và tự động gửi 01 email `RESOLVED` khi nhiệt độ ổn định trở lại.
- **Production Extension — Cold Path Analytics (Thiết kế mở rộng):**
  - Từ cùng một **AWS IoT Rule (Action 2)**, nhánh dữ liệu thứ hai đẩy qua **Amazon Data Firehose** chuyển đổi JSON sang **Apache Parquet** lưu dài hạn trên **Amazon S3 (Cold Archive)**.
  - Kết hợp **AWS Glue Data Catalog** và **Amazon Athena** để chạy truy vấn SQL kiểm toán tuân thủ chuỗi lạnh (*Cold-Chain Compliance Audit*) mà không làm tăng tải cho luồng cảnh báo thời gian thực.

---

## Ước tính Chi phí Vận hành (FinOps & Cost Estimation)

Hệ thống IoT Fleet Sentinel được xây dựng 100% trên nền tảng **Serverless Event-Driven**. Các thiết bị cảm biến chỉ gửi bản tin khi hoạt động, và các dịch vụ chỉ bị tính tiền theo số lượng sự kiện thực tế phát sinh:

| Dịch vụ AWS | Cấu hình & Quy mô sử dụng | Bậc miễn phí (AWS Free Tier) | Chi phí ước tính (Tháng) |
| :--- | :--- | :--- | :--- |
| **AWS IoT Core** | Kết nối MQTT, gửi bản tin đo nhiệt độ/định vị (~50,000 messages/tháng) | 2,250,000 messages/tháng miễn phí (12 tháng đầu) | **$0.00 USD** |
| **AWS IoT Rules Engine** | Lọc dữ liệu vi phạm ngưỡng nhiệt độ (`temperature > 8.0`) | Miễn phí kèm theo IoT Core Rule Actions | **$0.00 USD** |
| **Amazon SQS** | Hàng đợi đệm tin nhắn cảnh báo dị thường (~5,000 messages/tháng) | 1,000,000 requests/tháng miễn phí vĩnh viễn | **$0.00 USD** |
| **AWS Lambda** | Xử lý tin nhắn từ SQS, ghi DynamoDB và gọi SNS (~5,000 runs, 128MB) | 1,000,000 requests & 400,000 GB-giây/tháng miễn phí | **$0.00 USD** |
| **Amazon DynamoDB** | Lưu trữ telemetry và lịch sử cảnh báo vi phạm (< 50 MB) | 25 GB Storage & 25 WCU/RCU miễn phí vĩnh viễn | **$0.00 USD** |
| **Amazon SNS** | Gửi email cảnh báo khẩn cấp đến người quản trị kho/xe (~500 emails/tháng) | 1,000 email notifications/tháng miễn phí vĩnh viễn | **$0.00 USD** |
| **TỔNG CỘNG** | **Hệ thống giám sát chuỗi cung ứng lạnh hoạt động 24/7** | | **$0.00 USD / tháng** |

> [!TIP]
> **Điểm sáng FinOps:** Bằng cách sử dụng **AWS IoT Rules Engine** để sàng lọc dữ liệu ngay tại rìa (Edge filtering), hệ thống chỉ đẩy những sự kiện vi phạm nhiệt độ hoặc định kỳ vào SQS/Lambda. Điều này giúp loại bỏ 90% lượng tính toán không cần thiết, giúp hệ thống vận hành với chi phí **hoàn toàn 0 đồng** trong hạn mức AWS Free Tier!