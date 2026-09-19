---
weight: 5
date: 2026-03-14
title: "Data Visualization: Amazon Athena and AWS QuickSight"
chapter: false
pre: "<b>2.5. </b>"
---

The final step of the Data Pipeline architecture is the Presentation Layer. Instead of building complex ETL flows to load data into a traditional Database, the system uses **Amazon Athena** to query JSON files directly on S3 using SQL (Schema-on-read architecture). The data is then pushed into the SPICE memory of **Amazon QuickSight** to build a BI Dashboard.

### Goals of this stage:
1. Define the data schema using Amazon Athena (UI Query Editor v3).
2. Configure unified IAM Security permissions for QuickSight.
3. Build a user sentiment monitoring Dashboard.

---

### Step 1: Initialize Schema with Amazon Athena

Amazon Athena allows direct reading of raw data on S3 without operating a server (Serverless SQL).

1. Access the **Amazon Athena** service on the AWS Console.
2. **Configure Output Location (Required):**
   - From the left menu, select **Query editor**
   - On the Editor v3 screen, look to the right and select the **Query Settings** tab -> Click **Manage**.
   - In the *Query result location* field, specify an S3 path for storing query logs (the athena_result folder created in section 2). Click **Save**.
![Athena](/aws-project/images/youtube/4-Xu-ly-AI/Athena-0.png)
![Athena](/aws-project/images/youtube/4-Xu-ly-AI/Athena-1.png)
![Athena](/aws-project/images/youtube/4-Xu-ly-AI/Athena-2.png)
![Athena](/aws-project/images/youtube/4-Xu-ly-AI/Athena-3.png)

1. Return to the **Editor** tab, run the following DDL command to create the database:
   ```sql
   CREATE DATABASE IF NOT EXISTS sentiment_db;
   ```
2. Select the `sentiment_db` database just created in the left *Database* panel.
3. Run the following SQL command to define the table, mapping directly to the processed data folder on S3:
   ```sql
   CREATE EXTERNAL TABLE IF NOT EXISTS youtube_comments (
     `id` string,
     `language` string,
     `vietnamese_text` string,
     `sentiment` string
   )
   ROW FORMAT SERDE 'org.openx.data.jsonserde.JsonSerDe'
   LOCATION 's3://<your-bucket>/processed_data/';
   ```
   *(Note: Replace `<your-bucket>` with the actual Data Lake Bucket name of the project.)*
4. Run a test query to confirm data was loaded successfully:
   ```sql
   SELECT * FROM youtube_comments LIMIT 10;
   ```

![Athena Query Results on YouTube Comments](/aws-project/images/youtube/4-Xu-ly-AI/Athena-Query-Results.png)

> **Query Performance Note:** Execution completed in only **442 ms** scanning just **3.60 KB** of data, highlighting the exceptional cost efficiency of time-partitioned Data Lakes paired with Serverless Schema-on-Read SQL.

---

### Step 2: Build Normalized View

Instead of exposing the raw table (`youtube_comments`) to QuickSight, we will create a **View**. This layer renames columns to be business-user-friendly and filters out unclassified records to conserve SPICE capacity.

In the Athena Editor tab, run the following SQL command:

```sql
CREATE OR REPLACE VIEW vw_youtube_sentiment AS
SELECT 
    id AS comment_id,
    UPPER(language) AS source_language,
    vietnamese_text AS translated_summary,
    UPPER(sentiment) AS sentiment_label
FROM sentiment_db.youtube_comments
WHERE sentiment IS NOT NULL 
  AND sentiment != 'UNKNOWN'
  AND sentiment != 'UNDEFINED';
```
Now, QuickSight will only work with this clean `vw_youtube_sentiment` View.

---

### Step 3: Grant S3 Access to QuickSight

This is an important security configuration step. QuickSight requires administrators to explicitly grant Write permissions to the Athena Workgroup to prevent `AccessDenied` errors when loading charts.

1. Access the **QuickSight** service. *(Register a Standard/Enterprise account if this is your first time accessing it.)*
2. On the main interface, click the Avatar icon (top right corner) -> Select **Manage QuickSight**.
3. In the left navigation menu, select **Security & permissions** (or **AWS Resources**).
4. Configure access permissions (IAM Policies):
   - Check **Amazon Athena**. Click *Next* on the popup that appears.
   - Check **Amazon S3**. A list of Buckets will appear.
   - **IMPORTANT STEP:** Find and check your Data Lake Bucket to grant Read permission. You must also check the **Write permission for Athena Workgroup** box in the adjacent column so QuickSight has permission to write query result logs.
5. Click **Save** (or **Update**).
![QuickSight](/aws-project/images/youtube/4-Xu-ly-AI/Quicksight-1.png)
![QuickSight](/aws-project/images/youtube/4-Xu-ly-AI/Quicksight-2.png)
![QuickSight](/aws-project/images/youtube/4-Xu-ly-AI/Quicksight-3.png)
![QuickSight](/aws-project/images/youtube/4-Xu-ly-AI/Quicksight-4.png)
![QuickSight](/aws-project/images/youtube/4-Xu-ly-AI/Quicksight-5.png)

---

### Step 4: Load Data into SPICE Engine

SPICE (Super-fast, Parallel, In-memory Calculation Engine) is QuickSight's cache memory. Loading data into SPICE speeds up chart response times and reduces the cost of scanning data directly on S3 through Athena.

1. Return to the QuickSight homepage, select the **Datasets** tab (left menu) -> Click **New dataset**.
2. Select Data Source: **Athena**.
3. Enter the data source name: `YoutubeSentiment_Source` -> Click **Create data source**.
4. In the schema selection panel:
   - **Catalog:** `AwsDataCatalog`
   - **Database:** `sentiment_db`
   - **Table:** Select View `vw_youtube_sentiment`
   - Click **Select**.
5. Select **Import to SPICE for quicker analytics** -> Click **Visualize**.

---

### Step 5: Build Comprehensive BI Dashboard

Below is the complete QuickSight BI Dashboard constructed directly from the live pipeline data:

![Comprehensive Sentiment Analysis Dashboard on Amazon QuickSight](/aws-project/images/youtube/Quicksight-Dashboard-Full.png)

On the Analysis screen, we configure 3 core visuals:

1. **Sentiment Distribution Overview (Donut Chart):**
   - *Purpose:* Visual breakdown of POSITIVE, NEGATIVE, and NEUTRAL community responses.
   - *Configuration:* Drag `sentiment_label` to **Group/Color**, `comment_id` to **Value** (Count).
![Dashboard Sentiment](/aws-project/images/youtube/4-Xu-ly-AI/Quicksight-Dashboard-1.png)

2. **Language Classification (Donut Chart):**
   - *Purpose:* Real-time monitoring of language diversity across crawled YouTube videos (VI, EN, ID, TL).
   - *Configuration:* Drag `source_language` to **Group/Color**, `comment_id` to **Value**.
![Dashboard Language](/aws-project/images/youtube/4-Xu-ly-AI/Quicksight-Dashboard-4.png)

3. **Detailed Audit Table (Table):**
   - *Purpose:* Granular verification table presenting original comment text, translated summaries, and AI-assigned sentiment classifications.
   - *Configuration:* Drag and drop `translated_summary`, `source_language`, `sentiment_label`, and `comment_id` into the Table columns.
![Detailed Audit Table](/aws-project/images/youtube/4-Xu-ly-AI/Quicksight-Dashboard-3.png)

---

### Project Summary

At this point, the entire lifecycle of the Serverless Data Pipeline system is complete. The infrastructure is built in strict adherence to modern data engineering principles:
- **Decoupled Architecture:** Uses SQS to isolate risk between the collection layer and processing layer.
- **Cost Optimization:** Applies Chunking and Prompt Engineering to minimize LLM tokens; uses SPICE and Schema-on-read instead of expensive Data Warehouses.
- **Scalability:** Lambda, S3, and Athena automatically scale with input JSON file volume without infrastructure intervention.

The system is production-ready to automatically process thousands of comments per day at near-zero cost within the AWS Free Tier.