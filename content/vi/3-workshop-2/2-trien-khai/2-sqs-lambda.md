---
weight: 2
date :  "2026-05-13" 
title: "Tạo Amazon SQS & Viết AWS Lambda"
chapter: false
pre: "<b>3.2.2. </b>"
---

#### 1. Tạo hàng đợi Amazon SQS
Amazon SQS đóng vai trò là "giảm xóc" cho hệ thống. Khi hàng ngàn xe tải gửi dữ liệu cùng lúc, SQS sẽ hứng toàn bộ và giữ chúng trong hàng đợi để Lambda xử lý dần dần, tránh gây tràn tải.

1. Tìm kiếm và mở dịch vụ **Simple Queue Service (SQS)**.
2. Nhấn **Create queue**.
3. Cấu hình hàng đợi:
   - **Type**: Chọn **Standard**.
   - **Name**: `IoT_Fleet_Queue`.
4. Giữ các thiết lập mặc định và nhấn **Create queue**.
![Tạo SQS Queue](/aws-project/images/IoTSentinel/2-trien-khai/sqs_create.png?featherlight=false&width=90pc)
5. **Quan trọng**: Sau khi tạo xong, hãy copy **URL** của hàng đợi (có dạng `https://sqs...`) để sử dụng trong bước cấu hình IoT Rule sau này.
![Tạo SQS Queue](/aws-project/images/IoTSentinel/2-trien-khai/sqs_create_2.png?featherlight=false&width=90pc)

> **Khả năng phục hồi (Resilience):** Trong phần cấu hình **Dead-letter queue**, bật tùy chọn trỏ về hàng đợi `SQS DLQ` (`Maximum receives = 3`) để cô lập các gói tin lỗi thay vì thử lại vô hạn.

---

#### 2. Viết hàm xử lý AWS Lambda
Hàm Lambda này là "bộ não" của hệ thống. Nó sẽ tự động kích hoạt khi có dữ liệu trong SQS, phân tích nhiệt độ và quyết định có gửi cảnh báo hay không.

**Bước A: Tạo hàm Lambda**
1. Mở dịch vụ **Lambda** > Nhấn **Create function**.
2. Chọn **Author from scratch**:
   - **Function name**: `IoT_Process_Data`.
   - **Runtime**: Chọn **Python 3.9** hoặc mới hơn.
3. Nhấn **Create function**.
![Cấp quyền cho Lambda](/aws-project/images/IoTSentinel/2-trien-khai/lambda_create.png?featherlight=false&width=90pc)

**Bước B: Cấp quyền Least-Privilege cho Lambda (Chuẩn AWS Security)**

Để Lambda có thể đọc dữ liệu từ SQS, ghi vào DynamoDB và gửi tin cảnh báo qua SNS mà không vi phạm nguyên tắc bảo mật đám mây, chúng ta sẽ thiết lập một **Inline Policy** giới hạn phạm vi truy cập chính xác theo mô hình **Least Privilege**:

1. Vào tab **Configuration** > **Permissions** > Bấm vào tên **Execution role** để mở giao diện quản lý IAM Role.
![Cấu hình Execution role Lambda](/aws-project/images/IoTSentinel/2-trien-khai/lambda_role_config.png?featherlight=false&width=90pc)

2. Nhấn **Add permissions** > Chọn **Create inline policy**.
3. Chọn tab **JSON**, xóa nội dung mặc định và dán đoạn chính sách phân quyền giới hạn chuẩn bên dưới:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "SQSReadAndConsumeMessages",
      "Effect": "Allow",
      "Action": [
        "sqs:ReceiveMessage",
        "sqs:DeleteMessage",
        "sqs:GetQueueAttributes"
      ],
      "Resource": "arn:aws:sqs:ap-southeast-1:YOUR_ACCOUNT_ID:IoT_Fleet_Queue"
    },
    {
      "Sid": "DynamoDBFleetAndAlertState",
      "Effect": "Allow",
      "Action": [
        "dynamodb:GetItem",
        "dynamodb:PutItem",
        "dynamodb:BatchWriteItem"
      ],
      "Resource": [
        "arn:aws:dynamodb:ap-southeast-1:YOUR_ACCOUNT_ID:table/IoT_Fleet_Data",
        "arn:aws:dynamodb:ap-southeast-1:YOUR_ACCOUNT_ID:table/IoT_Alert_State"
      ]
    },
    {
      "Sid": "SNSPublishAlerts",
      "Effect": "Allow",
      "Action": [
        "sns:Publish"
      ],
      "Resource": "arn:aws:sns:ap-southeast-1:YOUR_ACCOUNT_ID:*"
    },
    {
      "Sid": "CloudWatchLambdaLogs",
      "Effect": "Allow",
      "Action": [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:PutLogEvents"
      ],
      "Resource": "arn:aws:logs:*:*:log-group:/aws/lambda/IoT_Process_Data:*"
    }
  ]
}
```

![Soạn thảo Inline Policy JSON cho Lambda](/aws-project/images/IoTSentinel/2-trien-khai/lambda_role_inline_json.png?featherlight=false&width=90pc)

4. Bấm **Next**, đặt **Policy name**: `IoT_Process_Data_LeastPrivilege` và nhấn nút **Create policy**.
![Đặt tên Policy Least-Privilege](/aws-project/images/IoTSentinel/2-trien-khai/lambda_role_name_policy.png?featherlight=false&width=90pc)

5. Sau khi tạo xong, Role của bạn chỉ chứa đúng 2 quyền: quyền cơ bản `AWSLambdaBasicExecutionRole` và inline policy `IoT_Process_Data_LeastPrivilege`, hoàn toàn không sử dụng bất kỳ quyền `*FullAccess` nào.
![IAM Role chuẩn Least-Privilege](/aws-project/images/IoTSentinel/2-trien-khai/lambda_role_summary_least_privilege.png?featherlight=false&width=90pc)

> **Lưu ý bảo mật (Enterprise Best Practice):** Việc sử dụng các chính sách quyền mở rộng như `AmazonSQSFullAccess`, `AmazonDynamoDBFullAccess`, `AmazonSNSFullAccess` là một lỗi vi phạm an ninh đám mây phổ biến trong môi trường thực tế. Hãy đảm bảo cấp quyền `dynamodb:GetItem` và `dynamodb:PutItem` (cùng `dynamodb:BatchWriteItem` cho ghi theo lô) cho **cả 2 bảng `IoT_Fleet_Data` và `IoT_Alert_State`**, đồng thời cô lập đúng `IoT_Fleet_Queue` và topic cảnh báo theo chuẩn **AWS Well-Architected Security Pillar**.

**Bước C: Viết Code xử lý (Stateful Cooldown 30 phút + TTL 7 ngày)**
Vào tab **Configuration** > **Environment variables** thêm biến `SNS_TOPIC_ARN` (dán ARN Topic `TemperatureAlerts` từ bài 3.2.1), sau đó quay lại tab **Code** của Lambda, dán đoạn mã dưới đây và nhấn **Deploy**:

```python
import json
import os
import time
from decimal import Decimal
import boto3

dynamodb = boto3.resource("dynamodb")
sns = boto3.client("sns")

TELEMETRY_TABLE = dynamodb.Table(os.environ.get("TELEMETRY_TABLE", "IoT_Fleet_Data"))
STATE_TABLE = dynamodb.Table(os.environ.get("STATE_TABLE", "IoT_Alert_State"))
SNS_TOPIC_ARN = os.environ["SNS_TOPIC_ARN"]

TEMP_THRESHOLD = 8.0
COOLDOWN_SECONDS = 1800  # 30 phút chống gửi email lặp lại (Alert Fatigue)
TTL_DAYS = 7


def evaluate_alert(truck_id, temp, now_sec):
    """Stateful Deduplication & Cooldown: chỉ gửi 1 email CRITICAL mỗi 30 phút và 1 email RESOLVED."""
    resp = STATE_TABLE.get_item(Key={"truck_id": truck_id})
    state = resp.get("Item", {})
    prev_status = state.get("status", "NORMAL")
    last_alert_ts = int(state.get("last_alert_ts", 0))

    if temp > TEMP_THRESHOLD:
        if prev_status != "ALERTING" or (now_sec - last_alert_ts) >= COOLDOWN_SECONDS:
            sns.publish(
                TopicArn=SNS_TOPIC_ARN,
                Subject=f"[CRITICAL] Xe {truck_id} vượt ngưỡng nhiệt độ ({temp}°C)",
                Message=(
                    f"Xe tải {truck_id} ghi nhận {temp}°C (vượt ngưỡng {TEMP_THRESHOLD}°C). "
                    f"Hệ thống tạm chặn cảnh báo lặp trong {COOLDOWN_SECONDS // 60} phút."
                ),
            )
            STATE_TABLE.put_item(
                Item={
                    "truck_id": truck_id,
                    "status": "ALERTING",
                    "last_alert_ts": now_sec,
                    "last_temp": Decimal(str(temp)),
                }
            )
    elif prev_status == "ALERTING":
        sns.publish(
            TopicArn=SNS_TOPIC_ARN,
            Subject=f"[RESOLVED] Xe {truck_id} đã ổn định nhiệt độ ({temp}°C)",
            Message=f"Nhiệt độ thùng lạnh xe {truck_id} đã trở về mức an toàn ({temp}°C).",
        )
        STATE_TABLE.put_item(
            Item={
                "truck_id": truck_id,
                "status": "NORMAL",
                "last_alert_ts": last_alert_ts,
                "last_temp": Decimal(str(temp)),
            }
        )


def lambda_handler(event, context):
    now_sec = int(time.time())
    ttl_epoch = now_sec + TTL_DAYS * 86400

    with TELEMETRY_TABLE.batch_writer() as batch:
        for record in event["Records"]:
            payload = json.loads(record["body"], parse_float=Decimal)
            payload["ttl"] = ttl_epoch
            batch.put_item(Item=payload)
            evaluate_alert(payload["truck_id"], float(payload["temperature"]), now_sec)

    return {"statusCode": 200, "body": f"Processed {len(event['Records'])} records"}
```

**Bước D: Thêm Trigger**
1. Nhấn **Add trigger** > Chọn **SQS**.
![Thêm Trigger SQS](/aws-project/images/IoTSentinel/2-trien-khai/lambda_trigger_1.png?featherlight=false&width=90pc)

2. Chọn hàng đợi `IoT_Fleet_Queue` vừa tạo.
![Thêm Trigger SQS](/aws-project/images/IoTSentinel/2-trien-khai/lambda_trigger_2.png?featherlight=false&width=90pc)
3. Nhấn **Add**.