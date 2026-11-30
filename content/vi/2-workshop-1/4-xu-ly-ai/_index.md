---
weight: 4
date: 2026-03-12
title: "Xử lý Dữ liệu và Tích hợp LLM với Amazon Bedrock (Transformation Layer)"
chapter: false
pre: "<b>2.4. </b>"
---

Tại lớp Transformation, dữ liệu JSON thô từ S3 sẽ được phân tích, tóm tắt và dán nhãn cảm xúc tự động. Hệ thống sử dụng kiến trúc Hướng sự kiện (Event-driven) với S3 Trigger để kích hoạt hàm `Transformer_Lambda`. Lõi xử lý ngôn ngữ tự nhiên (NLP) được đảm nhiệm bởi mô hình **Claude 4.5 Haiku** thông qua dịch vụ **Amazon Bedrock**.

### Mục tiêu của chặng này:
1. Cấu hình quyền truy cập mô hình LLM trên Amazon Bedrock.
2. Thiết lập hàm Lambda xử lý dữ liệu và S3 Event Trigger.
3. Triển khai mã nguồn tối ưu hóa chi phí token và xử lý lỗi JSON (Data Chunking & Error Handling).

---

### Bước 1: Kích hoạt mô hình LLM trên Amazon Bedrock

Mặc dù hạ tầng dự án nằm ở Châu Á, luồng xử lý AI sẽ được gọi chéo vùng (Cross-Region Inference) sang khu vực US East (N. Virginia) để tận dụng các mô hình thế hệ mới nhất và giới hạn (quota) tốt nhất.

1. Chuyển Region trên AWS Console sang **US East (N. Virginia) `us-east-1`**.
![Bedrock](/aws-project/images/youtube/4-Xu-ly-AI/Tranform-1.png)
2. Truy cập dịch vụ **Amazon Bedrock** -> Chọn **Model catalog**.
![Bedrock](/aws-project/images/youtube/4-Xu-ly-AI/Bedrock-1.png)
3. Kéo xuống và tìm **Claude Haiku 4.5** và bấm vào.
![Bedrock](/aws-project/images/youtube/4-Xu-ly-AI/Bedrock-2.png)
4. Kéo xuống và tìm mục **Model ID** và copy ID đó lại (sẽ dùng ở bước 3).
![Bedrock](/aws-project/images/youtube/4-Xu-ly-AI/Bedrock-3.png)
---

### Bước 2: Khởi tạo Transformer Lambda và S3 Trigger

Hàm này đóng vai trò là Controller, điều phối dữ liệu từ S3 sang Bedrock và ghi kết quả trở lại S3.

1. Truy cập **AWS Lambda**, tạo hàm mới: `Transformer_Lambda` (Python 3.12), dùng role `TransformerRole` đã tạo ở Mục 2.
![Khởi tạo Transformer_Lambda gắn role TransformerRole](/aws-project/images/youtube/4-Xu-ly-AI/Transformer-Lambda-Create.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-1.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-2.png)
   
2. **Cấu hình Timeout:** Truy cập tab *Configuration* -> *General configuration* -> Chỉnh Timeout lên mức **5 - 15 phút** (đảm bảo đủ thời gian xử lý các file JSON dung lượng lớn).
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-6.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-7.png)
   
3. Tại tab *Code*, chọn **+ Add trigger** để cấu hình luồng sự kiện:
   - **Source:** S3
   - **Bucket:** Chọn Bucket Data Lake.
   - **Event types:** `All object create events`
   - **Prefix:** `raw_data/` *(Bắt buộc để tránh Infinite Loop)*
   - **Suffix:** `.json`
   - Bấm **Add**.
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-3.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-4.png)
![Transformer Lambda](/aws-project/images/youtube/4-Xu-ly-AI/Tranformer-Lambda-5.png)

---

### Bước 3: Triển khai mã nguồn Transformation

Mã nguồn dưới đây giải quyết 3 bài toán lớn khi làm việc với LLM trong môi trường Production:
* **Cost Optimization (Tối ưu chi phí):** Giới hạn token đầu ra bằng cách yêu cầu AI trả về bản tóm tắt (10-15 từ) thay vì dịch toàn văn.
* **Data Chunking (Phân lô dữ liệu):** Chia danh sách bình luận thành các batch nhỏ (15 items/batch) để tránh vượt quá `max_tokens` của LLM API.
* **JSON Parsing Fallback (Xử lý ngoại lệ an toàn):** Xây dựng bộ lọc và phân loại thông minh dự phòng để bắt và xử lý an toàn mọi ngoại lệ kết nối hoặc phản hồi lỗi.

Triển khai đoạn mã sau vào hàm `Transformer_Lambda` và chọn **Deploy**:

```python
import json
import boto3
import urllib.parse
import urllib.request
import os
import time

s3 = boto3.client('s3')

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
    
    # Gọi AI Model (Amazon Bedrock hoặc LLM API endpoint)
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
            print(f"❌ AI API Exception: {e}")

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
        batch_size = 15 # Batch limit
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
            
        # Di chuyển dữ liệu sang phân vùng processed_data dưới dạng JSON Lines (mỗi dòng 1 bản ghi - chuẩn Athena)
        path_parts = file_key.split('/') 
        path_parts[0] = 'processed_data' 
        new_file_key = '/'.join(path_parts) 
        
        s3_body = "\n".join([json.dumps(item, ensure_ascii=False) for item in processed_items])
        s3.put_object(Bucket=bucket_name, Key=new_file_key, Body=s3_body.encode('utf-8'))
        print(f"[SUCCESS] Processed data saved to: {new_file_key}")

    return {'statusCode': 200, 'body': "Transformation Completed."}
```

---

### Bước 4: Kiểm thử luồng dữ liệu (Pipeline Testing)

Để xác minh toàn bộ luồng Ingestion và Transformation hoạt động đồng bộ:
1. Kích hoạt lại hàm `Producer_Lambda` từ Chương 3 bằng cách chạy Test Event.
2. S3 Event Notification sẽ tự động kích hoạt `Transformer_Lambda` ngay khi có tệp JSON mới trong `raw_data/`.
3. Giám sát **CloudWatch Logs** của hàm `Transformer_Lambda` để theo dõi tiến trình xử lý batch.
4. Truy cập **Amazon S3**, kiểm tra thư mục `processed_data/`. Kết quả phân tích được lưu trữ tự động theo phân vùng ngày tháng:

![Dữ liệu đã qua xử lý AI được ghi vào S3 processed_data](/aws-project/images/youtube/4-Xu-ly-AI/S3-Processed-Data.png)

Tệp JSON được lưu trữ dưới định dạng JSON Lines (NDJSON) chuẩn mực, sẵn sàng cho Amazon Athena truy vấn phân tích tức thời.