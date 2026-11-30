---
weight: 5
title: "Workshop 4: Dota 2 Data Lakehouse & Live Dashboard"
date: 2026-06-29
chapter: true
pre: "<b>5. </b>"
---

#  Giới thiệu Dự án: Dota 2 Meta Analytics Data Lakehouse

Dota 2 không chỉ là một tựa game eSports tỷ đô với những giải đấu danh giá nhất hành tinh (The International), mà đằng sau nó còn là một **mỏ vàng dữ liệu khổng lồ (Big Data)**. Mỗi giây trôi qua, hàng triệu quyết định di chuyển, sử dụng kỹ năng, và mua trang bị của các game thủ chuyên nghiệp được hệ thống ghi nhận. 

**Bài toán đặt ra:** *Làm thế nào để thu thập hàng trăm ngàn file JSON phức tạp từ API, làm sạch chúng, và phân tích ra được "Meta" (những vị Tướng hay Trang bị nào đang có tỷ lệ thắng cao nhất) để phục vụ cho người chơi tra cứu theo thời gian thực... mà không làm "cháy túi" vì tiền duy trì Server?*

Dự án này chính là câu trả lời. Tôi sẽ hướng dẫn bạn tự tay xây dựng một **Data Lakehouse Serverless 100%** trên AWS. Bằng việc áp dụng triệt để tư duy **FinOps (Tối ưu hóa chi phí đám mây)** và **Decoupling (Phân tách kiến trúc)**, hệ thống này có thể xử lý lượng dữ liệu khổng lồ với chi phí tiệm cận... 0 đồng!

---

## Kiến trúc Hệ thống (Architecture Design)

Dự án được thiết kế theo chuẩn Enterprise Architecture, phân tách rõ ràng thành 4 lớp (Swimlanes) độc lập. Việc phân tách này đảm bảo nếu một lớp bị lỗi (ví dụ API sập), các lớp khác vẫn hoạt động bình thường (Fault Tolerance).

![Dota 2 Serverless Data Pipeline](/aws-project/images/dota2/Dota2-Pipeline.png?featherlight=false&width=90pc)

### Chi tiết luồng dữ liệu (Data Flow):

**1. Tầng Thu thập (Ingestion & Automation Layer)**
* **Hành động:** Sử dụng **AWS Lambda** (kích hoạt tự động hàng ngày bằng **EventBridge Cron**) để gọi OpenDota API.
* **Kết quả:** Kéo dữ liệu trận đấu chuyên nghiệp về dưới định dạng `JSON` và lưu thẳng vào **Amazon S3 (Raw Zone)**. Dữ liệu được gom nhóm (Partition) theo chuẩn `dt=YYYY-MM-DD` ngay từ đầu.

**2. Tầng Xử lý (Processing / ETL Layer)**
* **Hành động:** Khi file JSON mới hạ cánh xuống S3 Raw Zone (`Object Created`), nhờ bật tính năng **Send notifications to Amazon EventBridge** trên `S3 Raw Bucket` (thay vì S3 Event Notification trực tiếp vốn không hỗ trợ Glue), S3 sẽ đẩy sự kiện sang **Amazon EventBridge**. Một **EventBridge Rule** sẽ bắt sự kiện này và tự động kích hoạt **AWS Glue Workflow** (chứa `dota2_etl_job`) thực thi. Đây là mô hình Event-Driven Decoupled chuẩn của AWS, giúp phân tách hoàn toàn giữa tầng lưu trữ (S3) và tầng tính toán (Glue).
* **Kết quả:** Glue Job sẽ đọc JSON, làm phẳng (Flatten) mảng dữ liệu 10 người chơi phức tạp thành dạng bảng, sau đó ghi ra **Amazon S3 (Processed Zone)** dưới định dạng `Parquet` siêu nén bằng thuật toán Snappy.

**3. Tầng Phân tích (Analytics Layer)**
* **Hành động:** Thiết lập **Amazon Athena** kết hợp **AWS Glue Data Catalog** (lưu trữ Metadata Table `dota2_matches` gồm Schema, định dạng Parquet và đường dẫn S3) để đội ngũ Data Engineer gõ SQL truy vấn Ad-hoc trực tiếp lên S3 Processed.
* **Tối ưu:** Áp dụng kỹ thuật **Partition Projection** trong `TBLPROPERTIES` của bảng Catalog thay vì dùng Glue Crawler, giúp Athena tự nội suy phân vùng mới, tăng tốc truy vấn và giảm thiểu chi phí quét dữ liệu xuống mức thấp nhất.

**4. Tầng Phục vụ (Serving & API Layer)**
* **Hành động:** AWS Glue (từ lớp Processing) sau khi xử lý xong sẽ tính toán sẵn các chỉ số Aggregation (Winrate, Pickrate) và Upsert thẳng vào cơ sở dữ liệu siêu tốc **Amazon DynamoDB**.
* **Phục vụ UI:** Khi người dùng truy cập trang Web tĩnh (lưu trữ trên S3 Static Hosting), Web sẽ gọi HTTP API Gateway → Lambda Backend → Đọc DynamoDB và trả về kết quả (độ trễ dưới 100ms).
* **Tuyệt chiêu FinOps:** Các dữ liệu tĩnh như hình ảnh, tên trang bị, mô tả kỹ năng sẽ KHÔNG lưu trong Data Lake để đỡ tốn tiền. Frontend sẽ gọi API trực tiếp sang thư viện của game để lấy (Direct Fetch).

![Dota 2 Meta Analytics Live Dashboard](/aws-project/images/dota2/5-api-and-ui/dota2-live-dashboard-demo-1.png?featherlight=false&width=90pc)

---

## Ước tính Chi phí Vận hành (FinOps & Cost Estimation)

Áp dụng triệt để nguyên lý **FinOps** và mô hình **Serverless Event-Driven**, toàn bộ hệ thống chỉ tiêu tốn tài nguyên khi có dữ liệu mới phát sinh (Pay-as-you-go). Dưới đây là bảng phân bổ chi phí chi tiết cho hệ thống xử lý dữ liệu hàng ngày:

| Dịch vụ AWS | Cấu hình & Quy mô sử dụng | Bậc miễn phí (AWS Free Tier) | Chi phí ước tính (Tháng) |
| :--- | :--- | :--- | :--- |
| **Amazon S3** | Raw Zone (JSON) + Processed Zone (Parquet) + Static Web (~500 MB) | 5 GB Standard Storage, 20,000 GET, 2,000 PUT | **$0.00 USD** |
| **AWS Lambda** | Ingestion cào dữ liệu (1 lần/ngày) + Backend API `/metrics` | 1,000,000 requests & 400,000 GB-giây/tháng | **$0.00 USD** |
| **Amazon EventBridge** | EventBridge Schedule (Cron 2AM) + Rule lắng nghe sự kiện S3 | Toàn bộ sự kiện nội bộ AWS Default Bus miễn phí | **$0.00 USD** |
| **AWS Glue (PySpark)** | Glue 4.0 Spark Job, 2 Workers (G.1X), chạy 2 phút/ngày (~1.5 DPU-hours/tháng) | Không có Free Tier cho Glue ETL | **~$0.66 – $0.88 USD** |
| **Amazon DynamoDB** | Chế độ On-Demand (Pay-per-request), lưu ~3,700 items metrics | 25 GB Storage & 25 WCU/RCU miễn phí vĩnh viễn | **$0.00 USD** |
| **Amazon Athena** | Truy vấn SQL ad-hoc có Partition Projection (quét < 500 MB/tháng) | $5.00 / 1 TB dữ liệu quét | **<$0.01 USD** |
| **Amazon API Gateway** | HTTP API v2 phục vụ truy vấn metrics từ Web UI | 1,000,000 calls/tháng miễn phí (12 tháng đầu) | **$0.00 USD** |
| **Data Transfer (DTO)** | Direct Fetch ảnh từ Steam CDN, chỉ truyền tải JSON API | 100 GB Data Transfer Out miễn phí/tháng | **$0.00 USD** |
| **TỔNG CỘNG** | **Toàn bộ Data Pipeline hoạt động tự động hàng ngày** | | **~$0.80 – $1.00 USD / tháng** |

> [!TIP]
> **Điểm sáng FinOps:** Nếu so sánh với kiến trúc truyền thống sử dụng máy chủ ảo chạy liên tục (EC2 $t3.medium$ + RDS PostgreSQL + Managed Airflow tiêu tốn từ **$80 – $150 USD/tháng**), kiến trúc **Serverless Data Lakehouse** trong dự án này giúp tiết kiệm hơn **99% chi phí**, đưa bài toán Big Data về mức ngân sách học tập và thử nghiệm tiệm cận 0 đồng!

---

## Bạn sẽ học được gì từ dự án này?

Khi hoàn thành series bài viết này, bạn sẽ nắm vững các kỹ năng thực chiến của một **Modern Data Engineer**:

1. **Serverless Orchestration:** Nối ghép Lambda, S3, Glue và EventBridge thành một dây chuyền tự động hoàn toàn mà không cần quản lý một con Server nào.
2. **PySpark ETL:** Thao tác chuyển đổi dữ liệu phức tạp (Flattening Arrays) và áp dụng chuẩn nén Parquet.
3. **Advanced Athena:** Chinh phục kỹ thuật Partition Projection.
4. **Cloud Security & FinOps:** Áp dụng Least Privilege IAM Role và chiến lược tối ưu chi phí (Pay-per-request DynamoDB, Parquet Snappy Compression).


{{% children %}}