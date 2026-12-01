---
weight: 2
date: "2026-05-13"
title: "Verify Data Flow & Alerts"
chapter: false
pre: "<b>3.3.2. </b>"
---

#### 1. Inspect the DynamoDB Storage

As soon as the Python script is running, data is being pushed through IoT Core, into SQS, and written directly to the database by Lambda.

1. Return to the AWS Console and open **DynamoDB**.
2. Select **Explore items** from the left menu.
3. Select your `IoT_Fleet_Data` table.
4. Click the **Run** (or Scan) button. You will see a stream of records (Items) appear with complete information: `truck_id`, `temperature`, `latitude`, `longitude`, and `timestamp_ms`.

![DynamoDB data](/aws-project/images/IoTSentinel/3-kiem-tra/dynamo_data.png?featherlight=false&width=90pc)

*Data is updated continuously in real-time!*

#### 2. Check Emergency Alert Email

In the simulator source code, the temperature is set to fluctuate randomly. If any truck has a temperature exceeding **8.0°C**, the Lambda function will immediately trigger SNS.

1. Open your personal Email inbox (the Email registered in Lesson 3.2.1).
2. During live AWS execution in the lab, alert emails from AWS SNS (`TemperatureAlerts`) arrive immediately whenever a truck exceeds `8.0°C`:
3. Each email identifies the exact truck ID and current temperature reading *(in the V2 code upgrade in Lesson 3.2.2, subjects are standardized to `[CRITICAL]` / `[RESOLVED]` with a 30-minute Cooldown as verified below)*.

![Alert email](/aws-project/images/IoTSentinel/3-kiem-tra/email_alert.png?featherlight=false&width=90pc)

---

#### 3. Actual Results (Demo & Verification) & 30-Min Cooldown Local Verification

Consolidated verification evidence for Workshop 2 prior to Resource Cleanup (`3.4`):

1. **Local IoT Simulator Terminal (`truck_simulator.py`) streaming live MQTT telemetry:**
![Run Python truck_simulator.py](/aws-project/images/IoTSentinel/3-kiem-tra/run_script.png?featherlight=false&width=90pc)

2. **Live DynamoDB `IoT_Fleet_Data` Storage & Real SNS Alert Email:**
   - Verified end-to-end IoT Core → SQS → Lambda → DynamoDB (`dynamo_data.png`) & SNS email delivery (`email_alert.png`) shown in Sections 1 and 2 above.

3. **Zero-Cost Local Verification Test proving Stateful Cooldown & Auto-Resolution (V2):**
   - To verify the anti-spam deduplication logic in `evaluate_alert()` from Lesson 3.2.2, a local simulation script ran **360 consecutive overheating events (`> 8.0°C`, every 5 seconds across 30 minutes)** for truck `T-100`, followed by a recovery reading at **`5.20°C` (`<= 8.0°C`)**, directly invoking `lambda_handler` / `evaluate_alert()`:
   - **Verified Execution Output:**
     - **360 consecutive overheating events:** Dispatched only **1 `[CRITICAL]` email** on the initial breach (`t = 0s`) and **suppressed all 359 duplicate alerts** inside the 1800-second cooldown window.
     - **Recovery to safe threshold (`5.20°C <= 8°C`):** Automatically dispatched **1 `[RESOLVED]` email** and transitioned `IoT_Alert_State` back to `NORMAL` (**99.4%** alert noise reduction: `2 / 361` emails).
     - Persisted all **361** telemetry items with the 7-day `ttl` epoch attribute.

![WS2 Local Stateful Cooldown Verification Terminal Output](/aws-project/images/IoTSentinel/3-kiem-tra/cooldown_verification_test.png?featherlight=false&width=90pc)

---