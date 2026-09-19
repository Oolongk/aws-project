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
      "Sid": "DynamoDBWriteFleetData",
      "Effect": "Allow",
      "Action": [
        "dynamodb:PutItem"
      ],
      "Resource": "arn:aws:dynamodb:ap-southeast-1:YOUR_ACCOUNT_ID:table/IoT_Fleet_Data"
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

> **Lưu ý bảo mật (Enterprise Best Practice):** Việc sử dụng các chính sách quyền mở rộng như `AmazonSQSFullAccess`, `AmazonDynamoDBFullAccess`, `AmazonSNSFullAccess` là một lỗi vi phạm an ninh đám mây phổ biến trong môi trường thực tế. Bằng việc cô lập đúng các tài nguyên `IoT_Fleet_Queue`, `IoT_Fleet_Data` và topic cảnh báo, hệ thống đảm bảo tuân thủ nghiêm ngặt tiêu chuẩn **AWS Well-Architected Security Pillar**.



**Bước C: Viết Code xử lý**
Quay lại tab **Code** của Lambda và dán đoạn mã sau (thay thế `YOUR_SNS_TOPIC_ARN` bằng ARN bạn đã copy ở bài 2.1):

```python
import json
import boto3
from decimal import Decimal

dynamodb = boto3.resource('dynamodb')
sns = boto3.client('sns')
table = dynamodb.Table('IoT_Fleet_Data')
SNS_TOPIC_ARN = 'YOUR_SNS_TOPIC_ARN' #YOUR_SNS_TOPIC_ARN

def lambda_handler(event, context):
    for record in event['Records']:
        # 1. Đọc dữ liệu từ SQS
        body = json.loads(record['body'], parse_float=Decimal)
        truck_id = body['truck_id']
        temp = body['temperature']
        
        # 2. Kiểm tra điều kiện nhiệt độ (> 8 độ C)
        if temp > Decimal('8.0'):
            message = f"CẢNH BÁO: Xe {truck_id} có nhiệt độ bất thường: {temp}°C!"
            sns.publish(TopicArn=SNS_TOPIC_ARN, Message=message, Subject="Cảnh báo nhiệt độ vắc-xin")
        
        # 3. Lưu vào DynamoDB
        table.put_item(Item=body)
        
    return {'statusCode': 200, 'body': 'Xử lý thành công'}
```

**Bước D: Thêm Trigger**
1. Nhấn **Add trigger** > Chọn **SQS**.
![Thêm Trigger SQS](/aws-project/images/IoTSentinel/2-trien-khai/lambda_trigger_1.png?featherlight=false&width=90pc)

2. Chọn hàng đợi `IoT_Fleet_Queue` vừa tạo.
![Thêm Trigger SQS](/aws-project/images/IoTSentinel/2-trien-khai/lambda_trigger_2.png?featherlight=false&width=90pc)
3. Nhấn **Add**.