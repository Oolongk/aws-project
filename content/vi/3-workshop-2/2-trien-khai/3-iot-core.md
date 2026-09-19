---
weight: 3
date :  "2026-05-13" 
title: "Cấu hình AWS IoT Core & IoT Rules"
chapter: false
pre: "<b>3.2.3. </b>"
---

#### 1. Tạo "Thing" cho xe tải
Trong AWS IoT Core, mỗi xe tải được coi là một "Thing". Chúng ta sẽ tạo một định danh đại diện cho đội xe.

1. Mở dịch vụ **IoT Core**.
2. Vào **Manage** > **All devices** > **Things** > Nhấn **Create things**.
3. Chọn **Create single thing** > Nhấn **Next**.
4. **Thing name**: `Vaccine_Truck_Fleet` > Nhấn **Next**.
5. Chọn **Auto-generate a new certificate** > Nhấn **Next**.

**Tải Chứng chỉ bảo mật (Cực kỳ quan trọng):**
1. Tại trang **Download certificates**, bạn hãy tải xuống 3 file sau:
   - `Device certificate`
   - `Private key file`
   - `Amazon Root CA 1`
2. **Lưu ý**: Sau khi rời trang này bạn sẽ không bao giờ tải lại được Private key. Hãy lưu chúng vào thư mục `certs/` trong dự án của bạn trên máy tính.

![Tải chứng chỉ IoT](/aws-project/images/IoTSentinel/2-trien-khai/iot_certs.png?featherlight=false&width=90pc)

3. Nhấn **Done**.

---

#### 2. Tạo AWS IoT Policy & Đính kèm (Attach) vào Certificate

> **Nguyên lý bảo mật AWS IoT (Bắt buộc):** Trong AWS IoT Core, việc có Certificate (X.509) và Private Key mới chỉ đáp ứng khâu **Xác thực (Authentication - định danh xe tải)**. Để xe tải được phép kết nối mạng (Connect) và bắn dữ liệu nhiệt độ lên topic `telemetry/trucks` (Publish), chứng chỉ này **bắt buộc phải được gắn một AWS IoT Policy** cấp quyền rõ ràng. Nếu không có Policy, Broker IoT Core sẽ từ chối kết nối ngay lập tức (`Connection Refused: Not Authorized`).

**Bước 2.1: Khởi tạo AWS IoT Policy**
1. Tại menu bên trái của **IoT Core**, mở rộng mục **Security** > chọn **Policies**.
2. Bấm nút màu cam **Create policy**.
3. Tại ô **Policy name**, đặt tên là `Vaccine_Truck_IoT_Policy`.
4. Tại khung **Policy document**, chuyển sang chế độ **JSON** và dán chính sách giới hạn quyền tối thiểu sau:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "iot:Connect",
      "Resource": "arn:aws:iot:ap-southeast-1:YOUR_ACCOUNT_ID:client/truck_*"
    },
    {
      "Effect": "Allow",
      "Action": "iot:Publish",
      "Resource": "arn:aws:iot:ap-southeast-1:YOUR_ACCOUNT_ID:topic/telemetry/trucks"
    }
  ]
}
```

![Tạo AWS IoT Policy cho đội xe](/aws-project/images/IoTSentinel/2-trien-khai/iot_policy_create.png?featherlight=false&width=90pc)

5. Bấm **Create** để lưu chính sách. Policy sẽ xuất hiện trong danh mục quản lý:
![Danh sách AWS IoT Policies](/aws-project/images/IoTSentinel/2-trien-khai/iot_policy_list.png?featherlight=false&width=90pc)

**Bước 2.2: Gắn (Attach) Policy vào Certificate của xe tải**
1. Tại menu bên trái, vào mục **Security** > chọn **Certificates**.
2. Bấm vào mã định danh của Certificate bạn vừa tạo cho `Vaccine_Truck_Fleet`.
3. Chuyển sang tab **Policies**, bấm nút **Attach policies** ở góc bên phải.
4. Tích chọn vào policy `Vaccine_Truck_IoT_Policy` vừa tạo và bấm **Attach policies**.
5. Màn hình xác nhận Certificate đã được ủy quyền hợp lệ với chính sách `Vaccine_Truck_IoT_Policy`:

![Đính kèm IoT Policy vào Certificate thành công](/aws-project/images/IoTSentinel/2-trien-khai/iot_cert_attach_policy.png?featherlight=false&width=90pc)

---

#### 3. Cấu hình IoT Rule (Định tuyến dữ liệu)
Luật (Rule) này sẽ tự động bắt các bản tin gửi lên Topic `telemetry/trucks` và đẩy thẳng vào hàng đợi SQS đã tạo ở bài 2.2.

1. Vào menu **Message routing** > **Rules** > Nhấn **Create rule**.
![Cấu hình IoT Rule](/aws-project/images/IoTSentinel/2-trien-khai/iot_rule_1.png?featherlight=false&width=90pc)

2. **Rule name**: `IoT_To_SQS_Rule`.
![Cấu hình IoT Rule](/aws-project/images/IoTSentinel/2-trien-khai/iot_rule_2.png?featherlight=false&width=90pc)

3. **SQL statement**: Nhập câu lệnh để lấy toàn bộ dữ liệu:
   ```sql
   SELECT * FROM 'telemetry/trucks'
   ```
4. Nhấn **Next**.
![Cấu hình IoT Rule](/aws-project/images/IoTSentinel/2-trien-khai/iot_rule_3.png?featherlight=false&width=90pc)

5. **Attach action**: Chọn **SQS queue**.
   - Chọn hàng đợi: `IoT_Fleet_Queue`.
6. Nhấn **Create**.

![Cấu hình IoT Rule](/aws-project/images/IoTSentinel/2-trien-khai/iot_rule_4.png?featherlight=false&width=90pc)

---

#### 4. Lấy Endpoint kết nối

Để phần mềm giả lập xe tải biết "nhà" của AWS ở đâu để gửi dữ liệu tới, bạn cần lấy địa chỉ **Endpoint** duy nhất của tài khoản. Ở giao diện mới, thông tin này đã được chuyển vào mục Cấu hình miền.

1. Tại thanh menu bên trái của **AWS IoT Core**, bạn cuộn lên phần trên cùng.
2. Tìm nhóm menu **Connect** (Kết nối) và chọn **Domain configurations** (Cấu hình miền).
3. Tại giao diện chính, bạn sẽ thấy cột **Domain name**. Đây chính là địa chỉ Endpoint của bạn.
4. Hãy copy chuỗi địa chỉ này (có dạng `afjy7...-ats.iot.ap-southeast-1.amazonaws.com`) và lưu lại để sử dụng cho Chương 3.

![Lấy IoT Endpoint từ Domain Configuration](/aws-project/images/IoTSentinel/2-trien-khai/iot_endpoint_new.png?featherlight=false&width=90pc)
