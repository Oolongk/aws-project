---
weight: 6
title: "Workshop 5: US Stock Screener Pipeline"
date: 2026-07-06
chapter: true
pre: "<b>6. </b>"
---

# US Stock Screener Pipeline

US Stock Screener Pipeline là dự án Data Engineering xây dựng hệ thống thu thập, chuẩn hóa, tính điểm **Quality Minus Junk (QMJ)** cho cổ phiếu S&P 500 và hiển thị kết quả trên Web Frontend.

Mục tiêu của dự án không chỉ là lấy dữ liệu giá cổ phiếu. Pipeline phải duy trì được dữ liệu lịch sử, tách rõ Raw Data và Processed Data, đồng thời tạo một Serving Layer để người dùng tra cứu kết quả QMJ theo từng mã cổ phiếu.

## Mục tiêu dự án

| Mục tiêu | Cách dự án xử lý |
|---|---|
| Thu thập dữ liệu cổ phiếu S&P 500 | Lấy danh sách ticker từ Wikipedia và dữ liệu thị trường từ Yahoo Finance thông qua `yfinance` |
| Xây dựng dữ liệu lịch sử | Local Backfill Script lấy dữ liệu giá từ năm 2023 và ghi theo ngày giao dịch thực tế |
| Cập nhật dữ liệu hằng ngày | AWS Glue Python Shell lấy phiên giá mới nhất, Company Info và Financials snapshot |
| Chuẩn hóa dữ liệu đầu vào | Ép schema, chuyển tên cột về `snake_case`, ép metric về `float64` và date fields về `string` |
| Tính điểm định lượng | AWS Glue PySpark tính profitability, growth, safety, value, momentum và QMJ score |
| Cung cấp dữ liệu cho Web | Lambda QMJ Loader nạp Processed Parquet vào DynamoDB; Lambda Reader trả dữ liệu cho API và Frontend |

## Kết quả đầu ra

Sau khi hoàn thành pipeline, hệ thống tạo ba lớp dữ liệu chính:

| Lớp dữ liệu | Vị trí | Vai trò |
|---|---|---|
| Raw Zone | `s3://stock-screener-raw-tên-của-bạn/raw_us_market/` | Lưu dữ liệu gốc đã chuẩn hóa từ Backfill và Daily Ingestion |
| Processed Zone | `s3://stock-screener-processed-tên-của-bạn/processed_qmj/as_of_date=YYYY-MM-DD/` | Lưu Parquet đã tính QMJ, xếp hạng cổ phiếu và các score thành phần |
| Serving Store | DynamoDB table `qmj_screener` | Lưu projection theo `ticker` và `snapshot_date` để API truy vấn nhanh |

Người dùng có thể nhập ticker, ví dụ `AAPL`, trên Web Frontend để xem lịch sử điểm QMJ và các chỉ số phục vụ việc sàng lọc cổ phiếu.


![Kiến trúc US Stock Screener Pipeline](/aws-project/images/stock-screener/diagram.jpg?featherlight=false&width=90pc)

## Các lớp trong kiến trúc

| Layer | Thành phần | Trách nhiệm |
|---|---|---|
| Data Sources | Wikipedia, Yahoo Finance, yfinance | Cung cấp ticker S&P 500, giá, Company Info và Financials |
| Ingestion Layer | Local Backfill Script, Glue Python Shell | Nạp lịch sử và cập nhật dữ liệu hằng ngày vào Raw Zone |
| Storage Layer | Amazon S3 Raw Zone, Amazon S3 Processed Zone | Lưu dữ liệu Parquet Snappy theo từng giai đoạn xử lý |
| Processing Layer | AWS Glue PySpark | Làm sạch, deduplicate, tính metric và QMJ ranking |
| Serving Layer | S3 Event Notification, Lambda QMJ Loader, DynamoDB | Chuyển analytical dataset thành dữ liệu tối ưu cho API |
| Presentation Layer | Lambda Reader, API Gateway, Static Web Frontend | Cung cấp API và hiển thị thông tin QMJ cho người dùng |

## Bộ dữ liệu chính

| Dataset | Mô tả | Nguồn tạo |
|---|---|---|
| `us_prices_raw.parquet` | Giá giao dịch theo ticker và `price_date` | Local Backfill và Glue Python Shell |
| `us_company_info.parquet` | Snapshot thông tin doanh nghiệp | Local Backfill và Glue Python Shell |
| `us_financials_raw.parquet` | Báo cáo tài chính quarterly hoặc annual | Glue Python Shell |
| QMJ Processed Parquet | QMJ score, rank, profitability, growth, safety, value và momentum | Glue PySpark Transform |
| `qmj_screener` | Bản dữ liệu phục vụ API theo `ticker` và `snapshot_date` | Lambda QMJ Loader |

## Nguyên tắc thiết kế

| Nguyên tắc | Cách áp dụng trong dự án |
|---|---|
| Schema parity | Backfill và Daily Ingestion chuẩn hóa cùng tên cột, kiểu dữ liệu và định dạng date trước khi ghi Parquet |
| Partitioning | Prices lưu theo ngày giao dịch; Company Info và Financials lưu theo ngày chạy pipeline |
| Reprocessing | Có thể chạy lại Glue Transform từ Raw Zone khi thay đổi công thức QMJ mà không cần crawl lại dữ liệu nguồn |
| Idempotent serving write | Lambda Loader dùng `ticker` và `snapshot_date` làm khóa ghi đè để giảm bản ghi trùng trên DynamoDB |
---

## Ước tính Chi phí Vận hành (FinOps & Cost Estimation)

Dự án US Stock Screener Pipeline được thiết kế hướng tới sự cân bằng tối ưu giữa hiệu năng tính toán tài chính định lượng và chi phí hạ tầng điện toán đám mây. Dưới đây là bảng phân bổ chi phí chi tiết khi pipeline vận hành cập nhật tự động hàng ngày:

| Dịch vụ AWS | Cấu hình & Quy mô sử dụng | Bậc miễn phí (AWS Free Tier) | Chi phí ước tính (Tháng) |
| :--- | :--- | :--- | :--- |
| **Local Backfill Script** | Thu thập dữ liệu lịch sử từ 2023 trên máy trạm cục bộ, đẩy trực tiếp lên S3 | Miễn phí tài nguyên tính toán cục bộ | **$0.00 USD** |
| **AWS Glue (Python Shell)** | Cào dữ liệu S&P 500 hàng ngày từ Yahoo Finance (cấu hình **0.0625 DPU**, chạy ~3-5 phút/ngày) | $0.44 / DPU-giờ $\times$ 0.0625 DPU $\times$ 2.5 giờ/tháng | **~$0.07 USD** |
| **Amazon S3** | Raw Zone + Processed Zone + Frontend Static Hosting (~300 MB Parquet) | 5 GB Standard Storage, 20,000 GET, 2,000 PUT | **$0.00 USD** |
| **AWS Glue (PySpark)** | Job tính điểm QMJ cho 500 cổ phiếu (2 Workers G.1X, chạy 3 phút/ngày $\approx$ 3 DPU-hours/tháng) | $0.44 / DPU-giờ cho Spark ETL engine | **~$1.32 USD** |
| **AWS Lambda** | Lambda QMJ Loader (ghi DynamoDB) + Lambda Reader (phục vụ API tra cứu) | 1,000,000 requests & 400,000 GB-giây/tháng miễn phí | **$0.00 USD** |
| **Amazon DynamoDB** | Table `qmj_screener` chế độ On-Demand, lưu trữ ~500 records/ngày | 25 GB Storage & 25 WCU/RCU miễn phí vĩnh viễn | **$0.00 USD** |
| **Amazon API Gateway** | HTTP API v2 kết nối Frontend tra cứu ticker QMJ theo thời gian thực | 1,000,000 requests/tháng miễn phí (12 tháng đầu) | **$0.00 USD** |
| **TỔNG CỘNG** | **Hệ thống thu thập, tính toán QMJ định lượng và tra cứu tự động 24/7** | | **~$1.40 – $1.60 USD / tháng** |

> [!TIP]
> **Điểm sáng FinOps & Giải pháp Kiến trúc:**
> 1. **Tiết kiệm 95% chi phí Ingestion với AWS Glue Python Shell:** Thay vì khởi chạy cụm Spark tốn kém (tối thiểu 2 DPU $\approx$ $0.88/giờ) chỉ để gọi API và lấy dữ liệu JSON/CSV của 500 mã, dự án sử dụng **Glue Python Shell với cấu hình 0.0625 DPU** (1/16 DPU $\approx$ $0.0275/giờ). Điều này giúp việc cào dữ liệu hằng ngày chỉ tốn vỏn vẹn **~$0.07 USD/tháng**.
> 2. **Tối ưu hóa Event-Driven vs. SQS Buffer:** Với tần suất batch daily 1 file/ngày, việc sử dụng trực tiếp **S3 Event Notification $\rightarrow$ Lambda QMJ Loader** giúp kiến trúc tinh gọn, giảm độ trễ và không phát sinh thêm chi phí. Tuy nhiên, đối với môi trường Enterprise có nhiều data source ghi đồng thời, hệ thống có thể dễ dàng gắn thêm **Amazon SQS (kèm Dead-Letter Queue - DLQ)** làm tầng đệm bảo đảm chịu lỗi 100% (Fault Tolerance) mà vẫn hoàn toàn nằm gọn trong hạn mức 1 triệu tin nhắn miễn phí của SQS!

---

## Phạm vi tài liệu

Tài liệu này hướng dẫn triển khai dự án theo các phase sau:

| Chương | Nội dung |
|---|---|
| Chương 1 | Chuẩn bị AWS resources, S3 zones, IAM Roles và data contract |
| Chương 2 | Local Backfill và Glue Python Shell Daily Ingestion |
| Chương 3 | Glue PySpark QMJ Transformation |
| Chương 4 | Lambda QMJ Loader, DynamoDB, Lambda Reader, API Gateway và Web Frontend |
| Chương 5 | Tự động hóa lịch trình Daily Ingestion và giám sát (Observability) |
| Chương 6 | Lưu trữ bằng chứng kiểm thử và dọn dẹp tài nguyên AWS |

{{% children %}}