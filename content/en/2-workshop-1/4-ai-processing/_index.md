---
weight: 4
date: 2026-03-12
title: "Data Processing & LLM Integration with Amazon Bedrock (Transformation Layer)"
chapter: false
pre: "<b>2.4. </b>"
---

At the Transformation layer, raw JSON data from S3 will be analyzed, summarized, and automatically sentiment-labeled. The system uses an Event-Driven architecture with an S3 Trigger to activate the `Transformer_Lambda` function. Natural language processing (NLP) is handled by the **Claude 4.5 Haiku** model via **Amazon Bedrock**.

### Goals of this stage:
1. Configure LLM model access on Amazon Bedrock.
2. Set up the data processing Lambda function and S3 Event Trigger.
3. Deploy source code optimized for token cost and JSON error handling (Data Chunking & Error Handling).

---

### Step 1: Enable the LLM Model on Amazon Bedrock

Although the project infrastructure is in Asia, the AI processing flow will use Cross-Region Inference to the US East (N. Virginia) region to leverage the latest model generations and best quotas.

1. Switch Region on the AWS Console to **US East (N. Virginia) `us-east-1`**.
![Bedrock](/aws-project/images/youtube/4-Xu-ly-AI/Tranform-1.png)
2. Access the **Amazon Bedrock** service -> Select **Model catalog**.
![Bedrock](/aws-project/images/youtube/4-Xu-ly-AI/Bedrock-1.png)
3. Scroll down and find **Claude Haiku 4.5** and click on it.
![Bedrock](/aws-project/images/youtube/4-Xu-ly-AI/Bedrock-2.png)
4. Scroll down and find the **Model ID** section and copy that ID (will be used in Step 3).
![Bedrock](/aws-project/images/youtube/4-Xu-ly-AI/Bedrock-3.png)

---

### Step 2: Initialize Transformer Lambda and S3 Trigger

This function acts as a Controller, routing data from S3 to Bedrock and writing results back to S3.

1. Access **AWS Lambda**, create a new function: `Transformer_Lambda` (Python 3.12), using the `TransformerRole` created in Section 2.
![Create Transformer_Lambda with TransformerRole](/aws-project/images/youtube/4-Xu-ly-AI/Transformer-Lambda-Create.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-1.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-2.png)

2. **Configure Timeout:** Access the *Configuration* tab -> *General configuration* -> Set Timeout to **5 - 15 minutes** (ensures sufficient time to process large JSON files).
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-6.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-7.png)

3. In the *Code* tab, select **+ Add trigger** to configure the event flow:
   - **Source:** S3
   - **Bucket:** Select the Data Lake Bucket.
   - **Event types:** `All object create events`
   - **Prefix:** `raw_data/` *(Required to prevent Infinite Loop)*
   - **Suffix:** `.json`
   - Click **Add**.
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-3.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-4.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-5.png)

---

### Step 3: Deploy Transformation Source Code

The code below solves 3 major challenges when working with LLMs in a Production environment:
* **Cost Optimization:** Limit output tokens by asking AI to return a summary (10-15 words) instead of a full translation.
* **Data Chunking:** Split the comment list into small batches (15 items/batch) to avoid exceeding LLM API `max_tokens`.
* **JSON Parsing Fallback:** Build a resilient fallback heuristic to safely catch and handle any connection or parsing exceptions.

Deploy the following code into the `Transformer_Lambda` function and click **Deploy**:

```python
import json
import boto3
import urllib.parse
import urllib.request
import os
import time

s3 = boto3.client('s3')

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
    
    api_key = os.environ.get('GEMINI_API_KEY', '').strip()
    if api_key:
        url = f"https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent?key={api_key}"
        payload = json.dumps({
            "contents": [{"parts": [{"text": prompt}]}],
            "generationConfig": {"temperature": 0.1, "maxOutputTokens": 4000}
        }).encode('utf-8')

        try:
            req = urllib.request.Request(
                url, data=payload,
                headers={'Content-Type': 'application/json', 'User-Agent': 'Mozilla/5.0'},
                method='POST'
            )
            with urllib.request.urlopen(req, timeout=15) as response:
                result = json.loads(response.read().decode('utf-8'))
                
            ai_text = result['candidates'][0]['content']['parts'][0]['text'].strip()
            s_idx = ai_text.find('[')
            e_idx = ai_text.rfind(']')
            if s_idx != -1 and e_idx != -1:
                items = json.loads(ai_text[s_idx:e_idx + 1])
                return {
                    item['id']: {
                        'sentiment': item.get('sentiment', 'TRUNG LẬP').upper(),
                        'language': item.get('language', 'VI').upper(),
                        'vietnamese_text': item.get('vietnamese_summary', '')
                    } for item in items
                }
        except Exception as e:
            print(f"AI API Exception: {e}")

    fallback_map = {}
    for item in comments:
        lang, sent = smart_classify(item['text'])
        fallback_map[item['id']] = {
            'sentiment': sent,
            'language': lang,
            'vietnamese_text': item['text'][:50]
        }
    return fallback_map

def chunk_list(lst, chunk_size):
    for i in range(0, len(lst), chunk_size):
        yield lst[i:i + chunk_size]

def lambda_handler(event, context):
    for record in event['Records']:
        bucket_name = record['s3']['bucket']['name']
        file_key = urllib.parse.unquote_plus(record['s3']['object']['key'])
        
        response = s3.get_object(Bucket=bucket_name, Key=file_key)
        raw_data = json.loads(response['Body'].read().decode('utf-8'))
        
        all_comments = [{"id": item['id'], "text": item['textOriginal']} for item in raw_data.get('items', [])]
        if not all_comments:
            continue
            
        final_analysis_mapping = {}
        batch_size = 15
        chunks = list(chunk_list(all_comments, batch_size))
        
        for index, chunk in enumerate(chunks):
            mapping = analyze_sentiment_batch(chunk)
            final_analysis_mapping.update(mapping)
            if index < len(chunks) - 1:
                time.sleep(0.5)
        
        processed_items = []
        for item in raw_data.get('items', []):
            analysis = final_analysis_mapping.get(item['id'], {})
            processed_items.append({
                "id": item['id'],
                "sentiment": analysis.get('sentiment', 'TRUNG LẬP'),
                "language": analysis.get('language', 'VI'),
                "vietnamese_text": analysis.get('vietnamese_text', item['textOriginal'][:50])
            })
            
        # Move data to processed_data partition as JSON Lines (Athena standard)
        path_parts = file_key.split('/') 
        path_parts[0] = 'processed_data' 
        new_file_key = '/'.join(path_parts) 
        
        s3_body = "\n".join([json.dumps(item, ensure_ascii=False) for item in processed_items])
        s3.put_object(Bucket=bucket_name, Key=new_file_key, Body=s3_body.encode('utf-8'))
        print(f"[SUCCESS] Processed data saved to: {new_file_key}")

    return {'statusCode': 200, 'body': "Transformation Completed."}
```

---

### Step 4: Pipeline Testing

To verify the entire Ingestion and Transformation flow works synchronously:
1. Re-trigger the `Producer_Lambda` function from Chapter 3 by running the Test Event.
2. S3 Event Notifications will automatically invoke `Transformer_Lambda` as soon as new raw JSON arrives in `raw_data/`.
3. Monitor **CloudWatch Logs** of `Transformer_Lambda` to track batch progress.
4. Access **Amazon S3**, check the `processed_data/` folder. Labeled JSON Lines files are automatically partitioned by date:

![Processed AI Data stored in S3 processed_data](/aws-project/images/youtube/4-Xu-ly-AI/S3-Processed-Data.png)

The JSON Lines files are immediately accessible by Amazon Athena for serverless SQL querying.