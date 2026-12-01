---
weight: 4
date: 2026-03-12
title: "Xử lý Dữ liệu và Tích hợp LLM với Amazon Bedrock (Transformation Layer)"
chapter: false
pre: "<b>2.4. </b>"
---

Tại lớp Transformation, các lô bình luận (50 bình luận/batch) từ **`CommentBatchQueue` (SQS Fan-out)** sẽ tự động kích hoạt hàm `Transformer_Lambda` xử lý song song, tóm tắt và dán nhãn cảm xúc. Lõi xử lý ngôn ngữ tự nhiên (NLP) được đảm nhiệm bởi mô hình **Claude 3 Haiku** thông qua dịch vụ **Amazon Bedrock**.

### Mục tiêu của chặng này:
1. Cấu hình quyền truy cập mô hình **Claude 3 Haiku** trên Amazon Bedrock.
2. Thiết lập hàm `Transformer_Lambda` nhận **SQS Trigger từ `CommentBatchQueue`**.
3. Triển khai mã nguồn gọi **Amazon Bedrock Runtime (`boto3`)** tối ưu hóa chi phí token và xử lý fallback an toàn.

---

### Bước 1: Kích hoạt mô hình LLM trên Amazon Bedrock

Mặc dù hạ tầng dự án nằm ở Châu Á, luồng xử lý AI sẽ được gọi chéo vùng (Cross-Region Inference) sang khu vực US East (N. Virginia) `us-east-1` để gọi **Claude 3 Haiku** ổn định với hạn mức tốt nhất.

1. Chuyển Region trên AWS Console sang **US East (N. Virginia) `us-east-1`**.
![Bedrock](/aws-project/images/youtube/4-Xu-ly-AI/Tranform-1.png)
2. Truy cập dịch vụ **Amazon Bedrock** -> Chọn **Model catalog**.
![Bedrock](/aws-project/images/youtube/4-Xu-ly-AI/Bedrock-1.png)
3. Kéo xuống và tìm **Claude 3 Haiku** (`anthropic.claude-3-haiku-20240307-v1:0`) và bấm vào.
![Bedrock](/aws-project/images/youtube/4-Xu-ly-AI/Bedrock-2.png)
4. Kéo xuống và tìm mục **Model ID** và copy ID đó lại (sẽ dùng ở Bước 3).
![Bedrock](/aws-project/images/youtube/4-Xu-ly-AI/Bedrock-3.png)

---

### Bước 2: Khởi tạo Transformer Lambda và SQS Fan-out Trigger (`CommentBatchQueue`)

Hàm này đóng vai trò là AI Worker, nhận từng batch 50 bình luận từ `CommentBatchQueue`, gọi Amazon Bedrock **Claude 3 Haiku**, và ghi tệp JSON Lines sạch vào `processed_data/` trên S3.

1. Truy cập **AWS Lambda**, tạo hàm mới: `Transformer_Lambda` (Python 3.12), dùng role `TransformerRole` đã tạo ở Mục 2.2.2.
![Khởi tạo Transformer_Lambda gắn role TransformerRole](/aws-project/images/youtube/4-Xu-ly-AI/Transformer-Lambda-Create.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-1.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-2.png)

2. **Cấu hình Timeout:** Truy cập tab *Configuration* -> *General configuration* -> Chỉnh Timeout lên mức **5 phút (`300 seconds`)** (đảm bảo luôn nhỏ hơn *Visibility timeout* `360 seconds` của `CommentBatchQueue`).
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-6.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-7.png)

3. Tại tab *Code*, chọn **+ Add trigger** để cấu hình **SQS Fan-out Trigger**:
   - **Source:** `SQS`
   - **SQS queue:** Chọn `CommentBatchQueue`
   - **Batch size:** Đặt `1` (mỗi invocation xử lý độc lập 1 lô 50 bình luận song song, không cần vòng lặp `time.sleep()` và tránh tuyệt đối nguy cơ timeout 15 phút như mô hình S3 Trigger đơn luồng cũ).
   - Bấm **Add**.
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-3.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-4.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-5.png)

---

### Bước 3: Triển khai mã nguồn Transformation (Amazon Bedrock Claude 3 Haiku)

Mã nguồn dưới đây giải quyết 3 bài toán lớn khi làm việc với LLM trong môi trường Production:
* **Cost Optimization (Tối ưu chi phí):** Gọi trực tiếp **Amazon Bedrock (`Claude 3 Haiku`)**, yêu cầu AI trả về bản tóm tắt ngắn (10-15 từ) thay vì dịch toàn văn để tối thiểu hóa output tokens.
* **SQS Fan-out Batch Processing:** Mỗi invocation chỉ nhận 1 lô 50 bình luận từ `CommentBatchQueue`, xử lý thẳng qua Bedrock không cần `time.sleep()`.
* **JSON Parsing Fallback (Xử lý ngoại lệ an toàn):** Xây dựng bộ phân loại dự phòng `smart_classify()` để đảm bảo pipeline vẫn ổn định nếu gặp lỗi kết nối hoặc giới hạn quota Bedrock.

Triển khai đoạn mã sau vào hàm `Transformer_Lambda` và chọn **Deploy**:

```python
import json
import os
import time
import boto3

s3 = boto3.client('s3')
bedrock = boto3.client('bedrock-runtime', region_name=os.environ.get('BEDROCK_REGION', 'us-east-1'))

BEDROCK_MODEL_ID = os.environ.get('BEDROCK_MODEL_ID', 'anthropic.claude-3-haiku-20240307-v1:0')


def smart_classify(text):
    """Phân loại thông minh dự phòng chuẩn xác theo ngữ cảnh"""
    txt = text.lower()

    # Nhận diện Tiếng Việt chuẩn qua ký tự có dấu
    vietnamese_chars = 'àáảãạâầấẩẫậăằắẳẵặèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ'
    if any(c in txt for c in vietnamese_chars):
        lang = 'VI'
    elif any(w in txt.split() for w in ['the', 'is', 'are', 'and', 'it', 'for', 'you', 'this', 'not', 'great', 'game', 'i', 'my']):
        lang = 'EN'
    else:
        lang = 'VI'

    # Câu hỏi tìm kiếm thông tin -> Mặc định TRUNG LẬP
    if any(q in txt for q in ['?', 'ở đâu', 'mua ở', 'bao nhiêu', 'không bạn', 'ko bạn', 'cho em hỏi', 'cho mình hỏi', 'how much']):
        return lang, 'TRUNG LẬP'

    pos_words = ['thích', 'ngon', 'đẹp', 'mượt', 'tốt', 'hay', 'ok', 'tuyệt', 'đỉnh', 'xịn', 'rẻ', 'hợp lý', 'grateful', 'great', 'love', 'best', 'good', 'super']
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
    prompt = f"""Bạn là chuyên gia phân tích dữ liệu.
Đọc các bình luận YouTube dưới đây và thực hiện:
1. Nhận diện ngôn ngữ gốc (VI, EN, v.v.).
2. Đánh giá cảm xúc (TÍCH CỰC, TIÊU CỰC, TRUNG LẬP).
3. Tóm tắt ý chính bằng Tiếng Việt (tối đa 15 từ). Bỏ qua từ lóng, biểu tượng.

CHỈ TRẢ VỀ DUY NHẤT 1 MẢNG JSON HỢP LỆ. KHÔNG CÓ MARKDOWN.
Cấu trúc bắt buộc: [{{"id": "...", "language": "...", "vietnamese_summary": "...", "sentiment": "..."}}]

Dữ liệu đầu vào:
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
        print(f"Bedrock API Exception (chuyển sang fallback heuristic): {e}")

    # Fallback phân loại thông minh đảm bảo pipeline luôn ổn định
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
    # Mỗi record đến từ SQS CommentBatchQueue chứa tối đa 50 bình luận (SQS Fan-out)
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

        # Lưu NDJSON (mỗi dòng 1 bản ghi) xuống processed_data/ để Amazon Athena truy vấn trực tiếp
        new_file_key = f"processed_data/{date_prefix}/comments_{vid}_b{batch_idx}_{int(time.time())}.json"
        s3_body = "\n".join([json.dumps(item, ensure_ascii=False) for item in processed_items])
        s3.put_object(Bucket=bucket_name, Key=new_file_key, Body=s3_body.encode('utf-8'))
        print(f"[SUCCESS] Processed batch saved to: {new_file_key}")

    return {'statusCode': 200, 'body': "Transformation Completed."}
```

---

### Bước 4: Kiểm thử luồng dữ liệu (Pipeline Testing)

Để xác minh toàn bộ luồng Ingestion và Transformation hoạt động đồng bộ:
1. Kích hoạt lại hàm `Producer_Lambda` từ Chương 3 bằng cách chạy Test Event.
2. `Ingestor_Lambda` ghi JSON thô xuống `raw_data/` và đẩy các lô 50 bình luận vào `CommentBatchQueue` để SQS Fan-out tự động kích hoạt song song `Transformer_Lambda`.
3. Giám sát **CloudWatch Logs** của hàm `Transformer_Lambda` để theo dõi kết quả gọi Bedrock **Claude 3 Haiku**.
4. Truy cập **Amazon S3**, kiểm tra thư mục `processed_data/`. Kết quả phân tích được lưu trữ tự động theo phân vùng ngày tháng:

![Dữ liệu đã qua xử lý AI được ghi vào S3 processed_data](/aws-project/images/youtube/4-Xu-ly-AI/S3-Processed-Data.png)

Tệp JSON được lưu trữ dưới định dạng JSON Lines (NDJSON) chuẩn mực, sẵn sàng cho Amazon Athena truy vấn phân tích tức thời.
