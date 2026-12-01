---
weight: 2
date: 2026-03-05
title: "Tạo IAM Role & Kích hoạt AI"
chapter: false
pre: "<b>2.2.2. </b>"
---

Trong AWS, các dịch vụ mặc định bị cách ly và không được phép "nói chuyện" với nhau. Để Lambda có thể gọi AI Bedrock, đọc/ghi file trên S3 và chạy lệnh Athena, chúng ta phải cấp cho nó một "tấm thẻ căn cước" gọi là **IAM Role**.

Bên cạnh đó, chúng ta cũng cần "đánh thức" mô hình **Claude 3 Haiku** trên Amazon Bedrock trước khi đưa vào code.

---

## 1. Kích hoạt Amazon Bedrock (Claude 3 Haiku)

*Tin vui: Từ năm 2026, AWS đã đơn giản hóa tối đa việc cấp quyền mô hình AI bằng cơ chế **Auto-enablement** (Tự động cấp quyền) ở cấp độ tài khoản!*

1. Đăng nhập AWS Console và đảm bảo bạn đang ở Region **N. Virginia (us-east-1)** hoặc **Oregon (us-west-2)**.
2. Truy cập dịch vụ **Amazon Bedrock**.
3. Ở menu bên trái, tìm mục **Playgrounds** và chọn **Chat** (hoặc Text).
4. Bấm vào nút **Select model** -> Chọn nhà cung cấp **Anthropic** -> Chọn **Claude 3 Haiku**.
5. Gõ thử một câu chào (VD: "Hello Claude") và bấm Send. AWS sẽ tự động duyệt và kích hoạt mô hình cho bạn ngay lập tức!

*(Lưu ý nhỏ: Nếu tài khoản của bạn là tài khoản mới tinh và AWS hiện lên một form yêu cầu **Submit use case details**, bạn chỉ cần điền đơn giản: Tên dự án, Website (có thể để link Github), và Mô tả là "Phân tích dữ liệu mạng xã hội cho mục đích học tập" rồi bấm Submit là xong).*

![Test Claude 3 trên Playgrounds](/aws-project/images/youtube/2-Chuan-bi/bedrock-playgrounds-test.png)

---

## 2. Tạo IAM Role cho Ingestor Lambda (Thợ mỏ)

Hàm Ingestor làm nhiệm vụ cào dữ liệu thô và ghi vào Data Lake (S3), đồng thời kiểm tra trạng thái và chống trùng lặp vào DynamoDB. 

Để tuân thủ tuyệt đối nguyên tắc **Least Privilege (Đặc quyền tối thiểu)** theo chuẩn AWS Well-Architected Framework, chúng ta không dùng các quyền `*FullAccess` mà chỉ cấp chính xác các Action và Resource cần thiết.

1. Truy cập **AWS IAM** -> Chọn **Roles** ở menu bên trái -> Nhấp **Create role**.
2. **Trusted entity type:** Chọn **AWS service**.
3. **Use case:** Chọn **Lambda** -> Nhấp **Next**.
![Tạo IngestorRole](/aws-project/images/youtube/2-Chuan-bi/IAM-IngestorRole-Create.png)

4. Tại bước **Add permissions**, thay vì chọn Managed Policy chung chung, hãy chọn **Create inline policy** (hoặc tạo Policy riêng) và dán đoạn JSON phân quyền chặt chẽ sau:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "CloudWatchLogs",
      "Effect": "Allow",
      "Action": [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:PutLogEvents"
      ],
      "Resource": "arn:aws:logs:*:*:*"
    },
    {
      "Sid": "DynamoDBReadWrite",
      "Effect": "Allow",
      "Action": [
        "dynamodb:GetItem",
        "dynamodb:PutItem",
        "dynamodb:UpdateItem",
        "dynamodb:Query"
      ],
      "Resource": "arn:aws:dynamodb:*:*:table/Youtube*"
    },
    {
      "Sid": "S3LakeWrite",
      "Effect": "Allow",
      "Action": [
        "s3:PutObject"
      ],
      "Resource": "arn:aws:s3:::social-sentiment-datalake-*/*"
    },
    {
      "Sid": "SQSReadWrite",
      "Effect": "Allow",
      "Action": [
        "sqs:ReceiveMessage",
        "sqs:DeleteMessage",
        "sqs:GetQueueAttributes",
        "sqs:SendMessage"
      ],
      "Resource": [
        "arn:aws:sqs:*:*:YoutubeVideoQueue",
        "arn:aws:sqs:*:*:CommentBatchQueue"
      ]
    }
  ]
}
```

5. Đặt tên Policy là `IngestorRolePolicy`.
6. Nhấp **Next** -> Đặt tên Role là **`IngestorRole`** -> Nhấp **Create role**.

![Tóm tắt quyền IngestorRole Least Privilege](/aws-project/images/youtube/2-Chuan-bi/IAM-IngestorRole-Summary.png)

---

## 3. Tạo IAM Role cho Transformer Lambda (Trái tim AI)

Hàm Transformer cần quyền nhận thông điệp lô từ hàng đợi `CommentBatchQueue` (SQS Fan-out), gọi mô hình **Claude 3 Haiku** trên Amazon Bedrock để phân tích cảm xúc, và ghi tệp JSON Lines đã dán nhãn vào phân vùng `processed_data/` trên S3.

1. Lặp lại các bước tạo Role (AWS service -> Lambda).
2. Tại bước **Add permissions**, chọn **Create inline policy** và dán đoạn mã chính sách Least Privilege sau:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "CloudWatchLogs",
      "Effect": "Allow",
      "Action": [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:PutLogEvents"
      ],
      "Resource": "arn:aws:logs:*:*:*"
    },
    {
      "Sid": "SQSConsumeBatchQueue",
      "Effect": "Allow",
      "Action": [
        "sqs:ReceiveMessage",
        "sqs:DeleteMessage",
        "sqs:GetQueueAttributes"
      ],
      "Resource": "arn:aws:sqs:*:*:CommentBatchQueue"
    },
    {
      "Sid": "BedrockInvoke",
      "Effect": "Allow",
      "Action": [
        "bedrock:InvokeModel"
      ],
      "Resource": "arn:aws:bedrock:*::foundation-model/*"
    },
    {
      "Sid": "S3LakeReadAndWrite",
      "Effect": "Allow",
      "Action": [
        "s3:GetObject",
        "s3:PutObject"
      ],
      "Resource": "arn:aws:s3:::social-sentiment-datalake-*/*"
    }
  ]
}
```

![Cấu hình quyền TransformerRole Least Privilege](/aws-project/images/youtube/2-Chuan-bi/IAM-TransformerRole-LeastPrivilege.png)

3. Đặt tên Policy là `TransformerRolePolicy`.
4. Nhấp **Next** -> Đặt tên Role là **`TransformerRole`** -> Nhấp **Create role**.

![Tóm tắt quyền TransformerRole](/aws-project/images/youtube/2-Chuan-bi/IAM-TransformerRole-Summary.png)

> **💡 Điểm cốt lõi về Bảo mật Cloud (Security Pillar):**
> 1. **Phạm vi tài nguyên thu hẹp (Resource Scoping):** Lambda chỉ được phép đọc/ghi vào các bucket có tiền tố `social-sentiment-datalake-*` và bảng `Youtube*`, không thể can thiệp sang bất kỳ tài nguyên S3 hay DynamoDB nào khác trong tài khoản.
> 2. **Giới hạn hành động (Action Limiting):** Thay vì quyền `*` (FullAccess), mỗi dịch vụ chỉ được cấp đúng những API cụ thể cần dùng (`s3:GetObject`, `s3:PutObject`, `dynamodb:PutItem`, v.v.), giúp triệt tiêu hoàn toàn rủi ro bảo mật.