---
weight: 4
date: 2026-03-12
title: "Data Processing & LLM Integration with Amazon Bedrock (Transformation Layer)"
chapter: false
pre: "<b>2.4. </b>"
---

At the Transformation layer, 50-comment batches arriving in **`CommentBatchQueue` (SQS Fan-out)** automatically trigger `Transformer_Lambda` in parallel for contextual summarization and sentiment labeling. Natural language processing (NLP) is powered by **Claude 3 Haiku** via **Amazon Bedrock**.

### Goals of this stage:
1. Configure **Claude 3 Haiku** model access on Amazon Bedrock.
2. Set up `Transformer_Lambda` triggered by **SQS Fan-out from `CommentBatchQueue`**.
3. Deploy native **Amazon Bedrock Runtime (`boto3`)** source code with cost optimization and resilient fallback handling.

---

### Step 1: Enable the LLM Model on Amazon Bedrock

Although the core infrastructure runs in Asia, AI inference calls use Cross-Region routing to US East (N. Virginia) `us-east-1` for stable **Claude 3 Haiku** access and quotas.

1. Switch Region on the AWS Console to **US East (N. Virginia) `us-east-1`**.
![Bedrock](/aws-project/images/youtube/4-Xu-ly-AI/Tranform-1.png)
2. Access the **Amazon Bedrock** service -> Select **Model catalog**.
![Bedrock](/aws-project/images/youtube/4-Xu-ly-AI/Bedrock-1.png)
3. Scroll down and find **Claude 3 Haiku** (`anthropic.claude-3-haiku-20240307-v1:0`) and click on it.
![Bedrock](/aws-project/images/youtube/4-Xu-ly-AI/Bedrock-2.png)
4. Scroll down to locate the **Model ID** section and copy it (used in Step 3).
![Bedrock](/aws-project/images/youtube/4-Xu-ly-AI/Bedrock-3.png)

---

### Step 2: Initialize Transformer Lambda & SQS Fan-out Trigger (`CommentBatchQueue`)

This function acts as a parallel AI Worker: each invocation consumes one 50-comment batch from `CommentBatchQueue`, calls **Amazon Bedrock (`Claude 3 Haiku`)**, and writes clean JSON Lines into `processed_data/` on S3.

1. Access **AWS Lambda**, create a new function: `Transformer_Lambda` (Python 3.12), using the `TransformerRole` created in Section 2.2.2.
![Create Transformer_Lambda with TransformerRole](/aws-project/images/youtube/4-Xu-ly-AI/Transformer-Lambda-Create.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-1.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-2.png)

2. **Configure Timeout:** Access the *Configuration* tab -> *General configuration* -> Set Timeout to **5 minutes (`300 seconds`)** (must remain smaller than the `360 seconds` *Visibility timeout* on `CommentBatchQueue`).
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-6.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-7.png)

3. In the *Code* tab, select **+ Add trigger** to configure the **SQS Fan-out Trigger**:
   - **Source:** `SQS`
   - **SQS queue:** Select `CommentBatchQueue`
   - **Batch size:** Set to `1` (processes each 50-comment payload independently in parallel, removing `time.sleep()` loops and avoiding single-invocation 15-minute timeout bottlenecks).
   - Click **Add**.
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-3.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-4.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-5.png)

---

### Step 3: Deploy Transformation Source Code (Amazon Bedrock Claude 3 Haiku)

The code below solves 3 production LLM engineering challenges:
* **Cost Optimization:** Invokes **Amazon Bedrock (`Claude 3 Haiku`)** natively and asks for concise 10–15 word Vietnamese summaries instead of full translations to minimize output tokens.
* **SQS Fan-out Batching:** Consumes 50-comment batches directly from `CommentBatchQueue` without blocking sleep loops.
* **JSON Parsing Fallback:** Provides a deterministic heuristic classifier `smart_classify()` to guarantee pipeline continuity if Bedrock throttling occurs.

Deploy the following code into `Transformer_Lambda` and click **Deploy**:

```python
import json
import os
import time
import boto3

s3 = boto3.client('s3')
bedrock = boto3.client('bedrock-runtime', region_name=os.environ.get('BEDROCK_REGION', 'us-east-1'))

BEDROCK_MODEL_ID = os.environ.get('BEDROCK_MODEL_ID', 'anthropic.claude-3-haiku-20240307-v1:0')


def smart_classify(text):
    """Contextual heuristic classifier for fallback resiliency"""
    txt = text.lower()
    vietnamese_chars = 'àáảãạâầấẩẫậăằắẳẵặèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ'
    if any(c in txt for c in vietnamese_chars):
        lang = 'VI'
    elif any(w in txt.split() for w in ['the', 'is', 'are', 'and', 'it', 'for', 'you', 'this', 'not', 'great', 'game', 'i', 'my']):
        lang = 'EN'
    else:
        lang = 'VI'

    if any(q in txt for q in ['?', 'where', 'how much', 'ở đâu', 'bao nhiêu', 'không bạn', 'cho em hỏi']):
        return lang, 'TRUNG LẬP'

    pos_words = ['thích', 'ngon', 'đẹp', 'mượt', 'tốt', 'hay', 'ok', 'tuyệt', 'đỉnh', 'xịn', 'grateful', 'great', 'love', 'best', 'good']
    neg_words = ['ghét', 'lởm', 'rít', 'phèn', 'ngáo giá', 'tệ', 'kém', 'chán', 'lỗi', 'hỏng', 'đắt', 'nóng', 'sucks', 'bad']

    is_pos = any(w in txt for w in pos_words)
    is_neg = any(w in txt for w in neg_words)

    if is_pos and not is_neg:
        sentiment = 'TÍCH CỰC'
    elif is_neg and not is_pos:
        sentiment = 'TIÊU CỰC'
    else:
        sentiment = 'TRUNG LẬP'

    return lang, sentiment


def analyze_sentiment_batch(comments):
    prompt = f"""You are a data analysis expert.
Read the following YouTube comments and perform:
1. Identify the original language (VI, EN, etc.).
2. Evaluate sentiment (TÍCH CỰC, TIÊU CỰC, TRUNG LẬP).
3. Summarize the main point in Vietnamese (max 15 words).

RETURN ONLY 1 VALID JSON ARRAY. NO MARKDOWN.
Required structure: [{{"id": "...", "language": "...", "vietnamese_summary": "...", "sentiment": "..."}}]

Input data:
{json.dumps(comments, ensure_ascii=False)}
"""

    request_body = json.dumps({
        "anthropic_version": "bedrock-2023-05-31",
        "max_tokens": 2048,
        "temperature": 0.1,
        "messages": [
            {"role": "user", "content": prompt}
        ]
    })

    try:
        response = bedrock.invoke_model(
            modelId=BEDROCK_MODEL_ID,
            contentType="application/json",
            accept="application/json",
            body=request_body
        )
        result = json.loads(response['body'].read().decode('utf-8'))
        ai_text = result['content'][0]['text'].strip()
        s_idx = ai_text.find('[')
        e_idx = ai_text.rfind(']')
        if s_idx != -1 and e_idx != -1:
            items = json.loads(ai_text[s_idx:e_idx + 1])
            return {
                item['id']: {
                    'sentiment': item.get('sentiment', 'TRUNG LẬP').upper(),
                    'language': item.get('language', 'VI').upper(),
                    'vietnamese_text': item.get('vietnamese_summary', '')
                }
                for item in items
            }
    except Exception as e:
        print(f"Bedrock API Exception (falling back to smart_classify): {e}")

    fallback_map = {}
    for item in comments:
        lang, sent = smart_classify(item['text'])
        fallback_map[item['id']] = {
            'sentiment': sent,
            'language': lang,
            'vietnamese_text': item['text'][:50]
        }
    return fallback_map


def lambda_handler(event, context):
    # Each SQS message from CommentBatchQueue contains a 50-comment batch (SQS Fan-out)
    for record in event.get('Records', []):
        batch_msg = json.loads(record['body'])
        vid = batch_msg['video_id']
        bucket_name = batch_msg['bucket']
        date_prefix = batch_msg['date_prefix']
        batch_idx = batch_msg.get('batch_index', 1)
        raw_items = batch_msg.get('items', [])

        if not raw_items:
            continue

        comments_input = [{"id": item['id'], "text": item['textOriginal']} for item in raw_items]
        analysis_map = analyze_sentiment_batch(comments_input)

        processed_items = []
        for item in raw_items:
            analysis = analysis_map.get(item['id'], {})
            processed_items.append({
                "id": item['id'],
                "sentiment": analysis.get('sentiment', 'TRUNG LẬP'),
                "language": analysis.get('language', 'VI'),
                "vietnamese_text": analysis.get('vietnamese_text', item['textOriginal'][:50])
            })

        # Write NDJSON (JSON Lines) to processed_data/ for direct Amazon Athena querying
        new_file_key = f"processed_data/{date_prefix}/comments_{vid}_b{batch_idx}_{int(time.time())}.json"
        s3_body = "\n".join([json.dumps(item, ensure_ascii=False) for item in processed_items])
        s3.put_object(Bucket=bucket_name, Key=new_file_key, Body=s3_body.encode('utf-8'))
        print(f"[SUCCESS] Processed batch saved to: {new_file_key}")

    return {'statusCode': 200, 'body': "Transformation Completed."}
```

---

### Step 4: Pipeline Testing

To verify the entire Ingestion and Transformation flow:
1. Re-trigger `Producer_Lambda` from Chapter 3 using the Test Event.
2. `Ingestor_Lambda` writes raw JSON to `raw_data/` and pushes 50-comment batches into `CommentBatchQueue` to fan out `Transformer_Lambda` invocations in parallel.
3. Monitor **CloudWatch Logs** of `Transformer_Lambda` to verify **Claude 3 Haiku** inference results.
4. Access **Amazon S3**, check the `processed_data/` folder. Labeled JSON Lines files are automatically partitioned by date:

![Processed AI Data stored in S3 processed_data](/aws-project/images/youtube/4-Xu-ly-AI/S3-Processed-Data.png)

The JSON Lines files are immediately accessible by Amazon Athena for serverless SQL querying.
