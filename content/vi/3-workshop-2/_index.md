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

![Sơ đồ kiến trúc hệ thống](/aws-project/images/IoTSentinel/IoT-Sentinel-Diagram.png)

### Điểm nhấn công nghệ
* **AWS IoT Core:** Cổng giao tiếp an toàn nhận dữ liệu MQTT từ hàng ngàn thiết bị.
* **Amazon SQS:** "Giảm xóc" (Buffer) gom dữ liệu, chống quá tải hệ thống.
* **AWS Lambda:** Chạy code Python serverless để xử lý logic không cần quản lý máy chủ.
* **Amazon DynamoDB:** NoSQL Database lưu trữ dữ liệu hành trình siêu tốc độ.
* **Amazon SNS:** Đẩy thông báo khẩn cấp qua Email khi nhiệt độ vượt ngưỡng.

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