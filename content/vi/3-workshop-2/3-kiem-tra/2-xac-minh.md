---
weight: 2
date :  "2026-05-13" 
title: "Xác minh Luồng Dữ liệu & Cảnh báo"
chapter: false
pre: "<b>3.3.2. </b>"
---

#### 1. Kiểm tra kho lưu trữ DynamoDB

Ngay khi script Python đang chạy, dữ liệu đã được đẩy qua IoT Core, vào SQS và được Lambda ghi thẳng xuống cơ sở dữ liệu.

1. Quay lại AWS Console, mở **DynamoDB**.
2. Chọn **Explore items** (Khám phá dữ liệu) ở menu bên trái.
3. Chọn bảng `IoT_Fleet_Data` của bạn.
4. Nhấn nút **Run** (Hoặc Scan). Bạn sẽ thấy hàng loạt bản ghi (Items) hiện ra với đầy đủ thông tin: `truck_id`, `temperature`, `latitude`, `longitude` và `timestamp_ms`.

![Dữ liệu DynamoDB](/aws-project/images/IoTSentinel/3-kiem-tra/dynamo_data.png?featherlight=false&width=90pc)

*Dữ liệu được cập nhật liên tục theo thời gian thực (Real-time)!*

#### 2. Kiểm tra Email cảnh báo khẩn cấp

Trong mã nguồn giả lập, nhiệt độ được thiết lập dao động ngẫu nhiên. Nếu có bất kỳ xe tải nào có nhiệt độ vượt ngưỡng **8.0°C**, hàm Lambda sẽ lập tức kích hoạt SNS.

1. Hãy mở hộp thư Email cá nhân của bạn (Email đã đăng ký ở Bài 3.2.1).
2. Khi chạy thực tế trên AWS trong lúc thực hành lab, các email cảnh báo từ AWS SNS (`TemperatureAlerts`) được gửi thẳng tới hộp thư ngay khi xe tải vượt ngưỡng `8.0°C`:
3. Nội dung email chỉ đích danh xe tải gặp sự cố và mức nhiệt độ đo được *(ở phiên bản V2 nâng cấp trong Bài 3.2.2, tiêu đề email được chuẩn hóa thành `[CRITICAL]` / `[RESOLVED]` kèm cơ chế Cooldown 30 phút vừa được kiểm chứng bên dưới)*.

![Email cảnh báo](/aws-project/images/IoTSentinel/3-kiem-tra/email_alert.png?featherlight=false&width=90pc)

---

#### 3. Kết quả thực tế (Demo & Verification) & Kiểm thử Cooldown 30 phút (Zero AWS Cost)

Tổng hợp đầy đủ bằng chứng triển khai thực tế của Workshop 2 trước bước Dọn dẹp tài nguyên (`3.4`):

1. **Terminal giả lập thiết bị IoT (`truck_simulator.py`) gửi MQTT telemetry thời gian thực:**
![Chạy script Python truck_simulator.py](/aws-project/images/IoTSentinel/3-kiem-tra/run_script.png?featherlight=false&width=90pc)

2. **Bảng dữ liệu nóng `IoT_Fleet_Data` trên Amazon DynamoDB & Email cảnh báo SNS thực tế:**
   - Dữ liệu DynamoDB (`dynamo_data.png`) và Email cảnh báo (`email_alert.png`) đã xác minh luồng IoT Core → SQS → Lambda → DynamoDB/SNS ở mục 1 và 2 phía trên.

3. **Kiểm thử mô phỏng cục bộ (Local Mock Verification) chứng minh Stateful Cooldown & Auto-Resolution (không tốn chi phí AWS):**
   - Để xác minh logic chống spam email trong hàm `evaluate_alert()` ở Bài 3.2.2, một script kiểm thử mô phỏng xe `T-100` gửi liên tiếp **360 bản ghi vượt ngưỡng (`> 8.0°C`, mỗi 5 giây trong suốt 30 phút)** và sau đó hạ nhiệt về **`5.20°C` (`<= 8.0°C`)** đã được chạy trực tiếp trên hàm `lambda_handler` / `evaluate_alert()`:
   - **Kết quả thực thi thực tế:**
     - **360 sự kiện vượt ngưỡng:** Chỉ gửi **1 email `[CRITICAL]`** duy nhất ở sự kiện đầu tiên (`t = 0s`), **chặn toàn bộ 359 lần lặp** trong cửa sổ Cooldown 1800 giây.
     - **Khi nhiệt độ về ngưỡng an toàn (`5.20°C <= 8°C`):** Hệ thống tự động gửi **1 email `[RESOLVED]`** và đưa trạng thái trên `IoT_Alert_State` về `NORMAL` (giảm **99.4%** lượng email cảnh báo thừa).
     - Lưu đủ **361** bản ghi telemetry vào `IoT_Fleet_Data` kèm thuộc tính `ttl` 7 ngày.

![Kết quả test local chứng minh Stateful Cooldown 30 phút WS2](/aws-project/images/IoTSentinel/3-kiem-tra/cooldown_verification_test.png?featherlight=false&width=90pc)

---