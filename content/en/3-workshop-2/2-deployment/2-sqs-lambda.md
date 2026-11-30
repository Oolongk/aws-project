---
weight: 2
date: "2026-05-13"
title: "Create Amazon SQS & Write AWS Lambda"
chapter: false
pre: "<b>3.2.2. </b>"
---

#### 1. Create Amazon SQS Queue
Amazon SQS acts as the "shock absorber" for the system. When thousands of trucks send data simultaneously, SQS will buffer all of it and hold the messages in the queue for Lambda to process gradually, preventing overload.

1. Search for and open the **Simple Queue Service (SQS)** service.
2. Click **Create queue**.
3. Configure the queue:
   - **Type**: Select **Standard**.
   - **Name**: `IoT_Fleet_Queue`.
4. Keep the default settings and click **Create queue**.
![Create SQS Queue](/aws-project/images/IoTSentinel/2-trien-khai/sqs_create.png?featherlight=false&width=90pc)
5. **Important**: After creation, copy the queue **URL** (in the format `https://sqs...`) for use in the IoT Rule configuration step later.
![Create SQS Queue](/aws-project/images/IoTSentinel/2-trien-khai/sqs_create_2.png?featherlight=false&width=90pc)

> **Resilience:** Under **Dead-letter queue** settings, enable routing to an `SQS DLQ` (`Maximum receives = 3`) to isolate failed payloads instead of retrying indefinitely.

---

#### 2. Write the AWS Lambda Processing Function
This Lambda function is the "brain" of the system. It will automatically trigger when data is in SQS, analyze the temperature, and decide whether to send an alert.

**Step A: Create the Lambda Function**
1. Open the **Lambda** service > Click **Create function**.
2. Select **Author from scratch**:
   - **Function name**: `IoT_Process_Data`.
   - **Runtime**: Select **Python 3.9** or newer.
3. Click **Create function**.
![Grant Lambda permissions](/aws-project/images/IoTSentinel/2-trien-khai/lambda_create.png?featherlight=false&width=90pc)

**Step B: Grant Least-Privilege Permissions to Lambda (AWS Security Standard)**

To allow Lambda to consume records from SQS, write tracking metrics to DynamoDB, and publish alerts via SNS without violating security best practices, we configure an **Inline Policy** strictly scoped according to the **Principle of Least Privilege**:

1. Go to the **Configuration** tab > **Permissions** > Click the **Execution role** name to open the IAM Role interface.
![Lambda Execution Role Configuration](/aws-project/images/IoTSentinel/2-trien-khai/lambda_role_config.png?featherlight=false&width=90pc)

2. Click **Add permissions** > Select **Create inline policy**.
3. Switch to the **JSON** tab, clear the default template, and paste the scoped policy configuration below:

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

![Compose Inline Policy JSON](/aws-project/images/IoTSentinel/2-trien-khai/lambda_role_inline_json.png?featherlight=false&width=90pc)

4. Click **Next**, enter **Policy name**: `IoT_Process_Data_LeastPrivilege`, and click **Create policy**.
![Name and Create Inline Policy](/aws-project/images/IoTSentinel/2-trien-khai/lambda_role_name_policy.png?featherlight=false&width=90pc)

5. Upon creation, your Role is secured with just two tightly scoped policies: `AWSLambdaBasicExecutionRole` and the inline `IoT_Process_Data_LeastPrivilege`, removing any need for overly permissive `*FullAccess` policies.
![Least-Privilege Lambda Role Summary](/aws-project/images/IoTSentinel/2-trien-khai/lambda_role_summary_least_privilege.png?featherlight=false&width=90pc)

> **Enterprise Security Best Practice:** Relying on broad managed policies like `AmazonSQSFullAccess`, `AmazonDynamoDBFullAccess`, and `AmazonSNSFullAccess` is an anti-pattern that violates cloud security governance. Make sure to grant `dynamodb:GetItem` and `dynamodb:PutItem` (plus `dynamodb:BatchWriteItem` for batch writes) for **both `IoT_Fleet_Data` and `IoT_Alert_State`**, while scoping `IoT_Fleet_Queue` and alert topics strictly to align with the **AWS Well-Architected Security Pillar**.

**Step C: Write the Processing Code (30-min Cooldown + 7-day TTL)**
Open **Configuration** > **Environment variables**, add `SNS_TOPIC_ARN` (paste the `TemperatureAlerts` ARN from lesson 3.2.1), then return to the **Code** tab, paste the upgraded code below, and click **Deploy**:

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
COOLDOWN_SECONDS = 1800  # 30-minute cooldown against alert fatigue
TTL_DAYS = 7


def evaluate_alert(truck_id, temp, now_sec):
    """Stateful Deduplication & Cooldown: send at most 1 CRITICAL email per 30 min and 1 RESOLVED email."""
    resp = STATE_TABLE.get_item(Key={"truck_id": truck_id})
    state = resp.get("Item", {})
    prev_status = state.get("status", "NORMAL")
    last_alert_ts = int(state.get("last_alert_ts", 0))

    if temp > TEMP_THRESHOLD:
        if prev_status != "ALERTING" or (now_sec - last_alert_ts) >= COOLDOWN_SECONDS:
            sns.publish(
                TopicArn=SNS_TOPIC_ARN,
                Subject=f"[CRITICAL] Truck {truck_id} exceeded temperature threshold ({temp}°C)",
                Message=(
                    f"Truck {truck_id} recorded {temp}°C (above {TEMP_THRESHOLD}°C threshold). "
                    f"Duplicate alerts are suppressed for {COOLDOWN_SECONDS // 60} minutes."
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
            Subject=f"[RESOLVED] Truck {truck_id} temperature stabilized ({temp}°C)",
            Message=f"Cold cargo temperature for truck {truck_id} has returned to safe range ({temp}°C).",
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

**Step D: Add Trigger**
1. Click **Add trigger** > Select **SQS**.
![Add SQS Trigger](/aws-project/images/IoTSentinel/2-trien-khai/lambda_trigger_1.png?featherlight=false&width=90pc)

2. Select the `IoT_Fleet_Queue` queue just created.
![Add SQS Trigger](/aws-project/images/IoTSentinel/2-trien-khai/lambda_trigger_2.png?featherlight=false&width=90pc)
3. Click **Add**.