---
weight: 2
date: 2026-03-05
title: "Create IAM Role & Enable AI"
chapter: false
pre: "<b>2.2.2. </b>"
---

In AWS, services are isolated by default and are not permitted to communicate with each other. To allow Lambda to call AI Bedrock, read/write files on S3, and run Athena queries, we must grant it an identity card called an **IAM Role**.

Additionally, we need to "wake up" the **Claude 3 Haiku** model on Amazon Bedrock before using it in code.

---

## 1. Enable Amazon Bedrock (Claude 3 Haiku)

*Good news: Since 2026, AWS has simplified model permission granting to the maximum extent possible through the **Auto-enablement** mechanism at the account level!*

1. Log in to the AWS Console and ensure you are in the **N. Virginia (us-east-1)** or **Oregon (us-west-2)** Region.
2. Access the **Amazon Bedrock** service.
3. In the left menu, find **Playgrounds** and select **Chat** (or Text).
4. Click the **Select model** button -> Select provider **Anthropic** -> Select **Claude 3 Haiku**.
5. Type a test greeting (e.g., "Hello Claude") and click Send. AWS will automatically approve and activate the model for you instantly!

*(Note: If your account is brand new and AWS displays a form requesting **Submit use case details**, simply fill in: Project name, Website (can be a Github link), and Description as "Social media data analysis for educational purposes" then click Submit.)*

![Test Claude 3 on Playgrounds](/aws-project/images/youtube/2-Chuan-bi/bedrock-playgrounds-test.png)

---

## 2. Create IAM Role for Ingestor Lambda

The Ingestor function is responsible for collecting raw data and writing to the Data Lake (S3), while verifying state and deduplicating records in DynamoDB.

To strictly adhere to the **Principle of Least Privilege (PoLP)** under the AWS Well-Architected Security Pillar, we avoid generic `*FullAccess` policies and instead grant only the precise actions and resource scopes required.

1. Access **AWS IAM** -> Select **Roles** in the left menu -> Click **Create role**.
2. **Trusted entity type:** Select **AWS service**.
3. **Use case:** Select **Lambda** -> Click **Next**.
![Create IngestorRole](/aws-project/images/youtube/2-Chuan-bi/IAM-IngestorRole-Create.png)

4. In the **Add permissions** step, select **Create inline policy** and paste the following least-privilege JSON policy:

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

5. Name the Policy `IngestorRolePolicy`.
6. Click **Next** -> Name the Role **`IngestorRole`** -> Click **Create role**.

![IngestorRole Least Privilege Summary](/aws-project/images/youtube/2-Chuan-bi/IAM-IngestorRole-Summary.png)

---

## 3. Create IAM Role for Transformer Lambda

The Transformer function requires permissions to consume 50-comment batches from `CommentBatchQueue` (SQS Fan-out), invoke **Claude 3 Haiku** on Amazon Bedrock for sentiment evaluation, and write labeled JSON lines back into the `processed_data/` partition on S3.

1. Repeat the role creation steps (AWS service -> Lambda).
2. In the **Add permissions** step, select **Create inline policy** and paste the following policy document:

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

![Configure TransformerRole Least Privilege Policy](/aws-project/images/youtube/2-Chuan-bi/IAM-TransformerRole-LeastPrivilege.png)

3. Name the Policy `TransformerRolePolicy`.
4. Click **Next** -> Name the Role **`TransformerRole`** -> Click **Create role**.

![TransformerRole Summary](/aws-project/images/youtube/2-Chuan-bi/IAM-TransformerRole-Summary.png)

> **💡 Core Cloud Security Pillars:**
> 1. **Resource Scoping:** Lambda execution credentials are restricted to target S3 buckets matching `social-sentiment-datalake-*` and DynamoDB tables matching `Youtube*`.
> 2. **Action Limiting:** Rather than granting wildcard administrative privileges, granular APIs are specified (`s3:GetObject`, `s3:PutObject`, `dynamodb:PutItem`, etc.), mitigating data tampering and exposure risks.