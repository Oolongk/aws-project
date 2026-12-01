---
weight: 2
title: "Workshop 1: Phân tích Cảm xúc Mạng xã hội"
date: 2026-02-25
chapter: true
pre: "<b>2. </b>"
---

# Social Media Sentiment Sentinel

Chào mừng bạn đến với dự án xây dựng hệ thống phân tích cảm xúc bình luận YouTube tự động (Serverless Data Pipeline).

Trong dự án này, chúng ta xây dựng giải pháp Data Engineering toàn diện giải quyết bài toán Big Data thực tế:
1. **Thu thập dữ liệu tự động (Decoupled Ingestion):** Sử dụng Amazon SQS làm bộ đệm kết hợp AWS Lambda cào dữ liệu đa luồng từ YouTube API v3.
2. **Xử lý trí tuệ nhân tạo (Generative AI Transformation):** Tích hợp mô hình ngôn ngữ lớn (LLM) để hiểu sâu sắc ngữ cảnh, tiếng lóng và sắc thái cảm xúc đa ngôn ngữ (Tiếng Việt, Tiếng Anh, v.v.).
3. **Lưu trữ Data Lake đa tầng (Multi-tier Storage):** Chuẩn hóa kiến trúc Bronze/Silver Layer trên Amazon S3 với kỹ thuật phân vùng Partitioning theo thời gian (`year/month/day`).
4. **Phân tích & Trực quan hóa dữ liệu (Serverless BI & Analytics):** Khởi tạo Data Catalog bằng Amazon Athena và xây dựng Dashboard phân tích trực quan thời gian thực trên Amazon QuickSight.

> **Ghi chú phiên bản (Post-Review Optimization):** Hệ thống đã được triển khai, kiểm chứng kết quả thực tế (ảnh minh họa bên dưới) và thực hiện Clean-up theo chuẩn FinOps. Phiên bản cập nhật này tối ưu hóa sơ đồ kiến trúc và mã nguồn hướng Production cho Workshop 1 (chuyển sang **Amazon Bedrock Claude 3 Haiku**, bổ sung **SQS DLQ** cho `YoutubeVideoQueue` và tách luồng **SQS Fan-out `CommentBatchQueue`** 50 bình luận/lô) nhằm khắc phục triệt để nút thắt timeout và tối ưu chi phí AI.

---

### Kết quả Trực quan hóa Hệ thống (Live Demo Dashboard)

Dưới đây là bảng điều khiển Business Intelligence (BI) hoàn chỉnh được xây dựng trực tiếp từ dữ liệu cào thực tế và phân tích bởi AI:

![Amazon QuickSight BI Dashboard - Kết quả Phân tích Cảm xúc Mạng Xã Hội](/aws-project/images/youtube/Quicksight-Dashboard-Full.png)

> **Điểm nổi bật của Dashboard:**
> - **Biểu đồ tròn phân bổ Cảm xúc (Sentiment Breakdown):** Thống kê trực quan tỷ lệ bình luận TÍCH CỰC, TIÊU CỰC và TRUNG LẬP.
> - **Biểu đồ phân bổ Ngôn ngữ (Language Distribution):** Nhận diện chính xác tỷ lệ bình luận tiếng Việt (VI), tiếng Anh (EN) và các ngôn ngữ quốc tế khác.
> - **Bảng đối soát dữ liệu chi tiết (Detailed Audit Table):** Trực tiếp kiểm chứng văn bản bình luận gốc, bản tóm tắt ý chính tiếng Việt và nhãn cảm xúc do mô hình AI dán nhãn.

---

## Ước tính Chi phí Vận hành (FinOps & Cost Estimation)

Hệ thống được thiết kế theo tư duy **Serverless 100%**, tận dụng tối đa gói miễn phí trọn đời (Always Free Tier) và gói 12 tháng đầu của AWS. Chi phí chỉ phát sinh tỷ lệ thuận với số lượng video và bình luận được phân tích thực tế:

| Dịch vụ AWS | Cấu hình & Quy mô sử dụng | Bậc miễn phí (AWS Free Tier) | Chi phí ước tính (Tháng) |
| :--- | :--- | :--- | :--- |
| **YouTube Data API v3** | Cào metadata & bình luận video (~10,000 units/ngày) | Miễn phí hạn mức 10,000 units/ngày từ Google Cloud Console | **$0.00 USD** |
| **Amazon SQS** | Standard Queue làm bộ đệm tin nhắn (~5,000 messages/tháng) | 1,000,000 requests/tháng miễn phí vĩnh viễn | **$0.00 USD** |
| **AWS Lambda** | 3 hàm: Producer, Ingestor, Transformer (~10,000 invocations/tháng, 256MB) | 1,000,000 requests & 400,000 GB-giây/tháng miễn phí | **$0.00 USD** |
| **Amazon DynamoDB** | Bảng chống trùng lặp Video ID (On-Demand Mode, < 10 MB) | 25 GB Storage & 25 WCU/RCU miễn phí vĩnh viễn | **$0.00 USD** |
| **Amazon S3 Data Lake** | Bronze (Raw) & Silver (Processed) Layers (~300 MB) | 5 GB Standard Storage, 20,000 GET, 2,000 PUT | **$0.00 USD** |
| **Amazon Bedrock (AI)** | Mô hình Anthropic **Claude 3 Haiku** (~2,000 bình luận = ~300K tokens) | $0.25 / 1M input tokens, $1.25 / 1M output tokens (hoặc fallback keyword = $0) | **~$0.15 – $0.30 USD** |
| **Amazon Athena** | Truy vấn ad-hoc quét partition S3 (< 200 MB quét) | $5.00 / 1 TB dữ liệu quét | **<$0.01 USD** |
| **Amazon QuickSight** | 1 Author User xây dựng BI Dashboard phân tích | Miễn phí 30 ngày dùng thử (Free Trial 30 days) cho 1 Author | **$0.00 USD** *(thử nghiệm)* |
| **TỔNG CỘNG** | **Hệ thống phân tích cảm xúc AI tự động hoàn chỉnh** | | **~$0.15 – $0.30 USD / tháng** |

> [!TIP]
> **Điểm sáng FinOps:** Việc tách rời kiến trúc thành 3 hàm Lambda thông qua **Amazon SQS** giúp ngăn chặn rủi ro nghẽn cổ chai và kiểm soát chi phí gọi AI Bedrock chính xác theo lô (Batch Processing). Nếu kích hoạt chế độ Fallback Keyword Rule-based khi chưa được cấp quota Claude, toàn bộ chi phí duy trì hệ thống tiệm cận **$0.00 USD**!