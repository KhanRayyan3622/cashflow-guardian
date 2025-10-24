-- Cashflow Guardian BigQuery Schema
-- Dataset: cashflow_guardian

-- Create dataset if it doesn't exist
CREATE SCHEMA IF NOT EXISTS `YOUR_PROJECT_ID.cashflow_guardian`
OPTIONS (
  description="Cashflow Guardian financial data warehouse",
  location="US"
);

-- Customers table
CREATE TABLE IF NOT EXISTS `YOUR_PROJECT_ID.cashflow_guardian.customers` (
  customer_id STRING,
  name STRING,
  primary_contact_email STRING,
  terms_days INT64,
  last_payment_ts TIMESTAMP,
  created_ts TIMESTAMP
)
PARTITION BY DATE(created_ts)
CLUSTER BY customer_id;

-- Invoices table
CREATE TABLE IF NOT EXISTS `YOUR_PROJECT_ID.cashflow_guardian.invoices` (
  invoice_id STRING,
  customer_id STRING,
  invoice_number STRING,
  issue_date DATE,
  due_date DATE,
  amount_usd FLOAT64,
  currency STRING,
  status STRING,
  source STRING, -- e.g., 'csv', 'document_ai', 'api'
  parsed_text STRING,
  created_ts TIMESTAMP,
  updated_ts TIMESTAMP
)
PARTITION BY DATE(created_ts)
CLUSTER BY customer_id, status;

-- Payments table
CREATE TABLE IF NOT EXISTS `YOUR_PROJECT_ID.cashflow_guardian.payments` (
  payment_id STRING,
  invoice_id STRING,
  amount_usd FLOAT64,
  payment_date DATE,
  payment_method STRING,
  created_ts TIMESTAMP
)
PARTITION BY DATE(created_ts)
CLUSTER BY invoice_id;

-- Invoice risk predictions table
CREATE TABLE IF NOT EXISTS `YOUR_PROJECT_ID.cashflow_guardian.invoice_risk` (
  invoice_id STRING,
  late_payment_prob FLOAT64,
  risk_reason STRING,
  model_version STRING,
  ts TIMESTAMP
)
PARTITION BY DATE(ts)
CLUSTER BY invoice_id;

-- Invoice features for ML
CREATE TABLE IF NOT EXISTS `YOUR_PROJECT_ID.cashflow_guardian.invoice_features` (
  invoice_id STRING,
  days_overdue INT64,
  invoice_age_days INT64,
  historical_avg_days_to_pay FLOAT64,
  customer_avg_invoice_amount FLOAT64,
  num_prior_late INT64,
  total_paid_to_date FLOAT64,
  late_payment_prob FLOAT64,
  model_version STRING,
  ts TIMESTAMP
)
PARTITION BY DATE(ts)
CLUSTER BY invoice_id;

-- Agent interaction logs
CREATE TABLE IF NOT EXISTS `YOUR_PROJECT_ID.cashflow_guardian.agent_logs` (
  run_id STRING,
  invoice_id STRING,
  action STRING,
  agent_response STRING,
  created_ts TIMESTAMP
)
PARTITION BY DATE(created_ts)
CLUSTER BY run_id;

-- Embeddings table for RAG
CREATE TABLE IF NOT EXISTS `YOUR_PROJECT_ID.cashflow_guardian.embeddings` (
  doc_id STRING,
  text STRING,
  embedding ARRAY<FLOAT64>,
  doc_type STRING, -- 'invoice', 'contract', 'email'
  created_ts TIMESTAMP
)
PARTITION BY DATE(created_ts)
CLUSTER BY doc_id;

-- Document AI parsed invoices
CREATE TABLE IF NOT EXISTS `YOUR_PROJECT_ID.cashflow_guardian.parsed_invoices` (
  invoice_id STRING,
  customer_name STRING,
  supplier_name STRING,
  invoice_number STRING,
  issue_date DATE,
  due_date DATE,
  total_amount FLOAT64,
  currency STRING,
  line_items JSON,
  raw_text STRING,
  confidence_score FLOAT64,
  created_ts TIMESTAMP
)
PARTITION BY DATE(created_ts)
CLUSTER BY invoice_id;

-- Views for analytics

-- High risk invoices view
CREATE OR REPLACE VIEW `YOUR_PROJECT_ID.cashflow_guardian.high_risk_invoices` AS
SELECT 
  i.invoice_id,
  i.customer_id,
  c.name as customer_name,
  i.invoice_number,
  i.amount_usd,
  i.due_date,
  DATE_DIFF(CURRENT_DATE(), i.due_date, DAY) as days_overdue,
  COALESCE(ir.late_payment_prob, 0.0) as late_payment_prob,
  COALESCE(ir.risk_reason, 'No risk data') as risk_reason,
  i.amount_usd * COALESCE(ir.late_payment_prob, 0.0) as cash_at_risk
FROM `YOUR_PROJECT_ID.cashflow_guardian.invoices` i
LEFT JOIN `YOUR_PROJECT_ID.cashflow_guardian.customers` c 
  ON i.customer_id = c.customer_id
LEFT JOIN `YOUR_PROJECT_ID.cashflow_guardian.invoice_risk` ir 
  ON i.invoice_id = ir.invoice_id
WHERE i.status IN ('issued', 'overdue')
  AND COALESCE(ir.late_payment_prob, 0.0) > 0.3
ORDER BY cash_at_risk DESC;

-- Customer payment behavior view
CREATE OR REPLACE VIEW `YOUR_PROJECT_ID.cashflow_guardian.customer_behavior` AS
SELECT 
  c.customer_id,
  c.name,
  COUNT(DISTINCT i.invoice_id) as total_invoices,
  SUM(i.amount_usd) as total_invoiced,
  AVG(DATE_DIFF(p.payment_date, i.due_date, DAY)) as avg_days_to_pay,
  COUNT(CASE WHEN DATE_DIFF(p.payment_date, i.due_date, DAY) > 0 THEN 1 END) as late_payments,
  COUNT(CASE WHEN DATE_DIFF(p.payment_date, i.due_date, DAY) <= 0 THEN 1 END) as on_time_payments
FROM `YOUR_PROJECT_ID.cashflow_guardian.customers` c
LEFT JOIN `YOUR_PROJECT_ID.cashflow_guardian.invoices` i 
  ON c.customer_id = i.customer_id
LEFT JOIN `YOUR_PROJECT_ID.cashflow_guardian.payments` p 
  ON i.invoice_id = p.invoice_id
GROUP BY c.customer_id, c.name;

-- Cash flow forecast view
CREATE OR REPLACE VIEW `YOUR_PROJECT_ID.cashflow_guardian.cash_flow_forecast` AS
SELECT 
  DATE_TRUNC(CURRENT_DATE(), WEEK) as forecast_week,
  SUM(CASE WHEN i.due_date BETWEEN CURRENT_DATE() AND DATE_ADD(CURRENT_DATE(), INTERVAL 7 DAY) 
           THEN i.amount_usd * (1 - COALESCE(ir.late_payment_prob, 0.0)) 
           ELSE 0 END) as expected_cash_7d,
  SUM(CASE WHEN i.due_date BETWEEN DATE_ADD(CURRENT_DATE(), INTERVAL 7 DAY) AND DATE_ADD(CURRENT_DATE(), INTERVAL 30 DAY)
           THEN i.amount_usd * (1 - COALESCE(ir.late_payment_prob, 0.0)) 
           ELSE 0 END) as expected_cash_30d,
  SUM(CASE WHEN i.due_date BETWEEN DATE_ADD(CURRENT_DATE(), INTERVAL 30 DAY) AND DATE_ADD(CURRENT_DATE(), INTERVAL 90 DAY)
           THEN i.amount_usd * (1 - COALESCE(ir.late_payment_prob, 0.0)) 
           ELSE 0 END) as expected_cash_90d
FROM `YOUR_PROJECT_ID.cashflow_guardian.invoices` i
LEFT JOIN `YOUR_PROJECT_ID.cashflow_guardian.invoice_risk` ir 
  ON i.invoice_id = ir.invoice_id
WHERE i.status IN ('issued', 'overdue')
GROUP BY forecast_week;
