#!/bin/bash
set -e

# Cashflow Guardian Demo Data Seeding Script
# This script creates the BigQuery dataset and loads sample data

PROJECT_ID=${PROJECT_ID:-"your-gcp-project-id"}
DATASET="cashflow_guardian"
SAMPLES_DIR="$(pwd)/../../samples"

echo "🚀 Setting up Cashflow Guardian demo data..."
echo "Project ID: $PROJECT_ID"
echo "Dataset: $DATASET"

# Check if PROJECT_ID is set
if [ "$PROJECT_ID" = "your-gcp-project-id" ]; then
    echo "❌ Please set PROJECT_ID environment variable or update the script"
    echo "Usage: PROJECT_ID=your-project-id ./seed_demo.sh"
    exit 1
fi

# Create dataset
echo "📊 Creating BigQuery dataset..."
bq --project_id=$PROJECT_ID mk -f --dataset $DATASET || echo "Dataset already exists"

# Update DDL with actual project ID
echo "🔧 Updating DDL with project ID..."
sed "s/YOUR_PROJECT_ID/$PROJECT_ID/g" "$(pwd)/../bigquery/ddl.sql" > /tmp/ddl_updated.sql

# Execute DDL
echo "🏗️ Creating tables and views..."
bq --project_id=$PROJECT_ID query --use_legacy_sql=false < /tmp/ddl_updated.sql

# Load sample data
echo "📥 Loading sample data..."

# Load customers
echo "Loading customers..."
bq --project_id=$PROJECT_ID load --autodetect --source_format=CSV \
  --skip_leading_rows=1 \
  ${DATASET}.customers ${SAMPLES_DIR}/customers.csv

# Load invoices
echo "Loading invoices..."
bq --project_id=$PROJECT_ID load --autodetect --source_format=CSV \
  --skip_leading_rows=1 \
  ${DATASET}.invoices ${SAMPLES_DIR}/invoice_export.csv

# Load payments
echo "Loading payments..."
bq --project_id=$PROJECT_ID load --autodetect --source_format=CSV \
  --skip_leading_rows=1 \
  ${DATASET}.payments ${SAMPLES_DIR}/payments.csv

# Generate risk predictions (simple rule-based for demo)
echo "🤖 Generating risk predictions..."
bq --project_id=$PROJECT_ID query --use_legacy_sql=false <<EOF
INSERT INTO \`$PROJECT_ID.$DATASET.invoice_risk\`
SELECT 
  invoice_id,
  CASE 
    WHEN DATE_DIFF(CURRENT_DATE(), due_date, DAY) > 30 THEN 0.9
    WHEN DATE_DIFF(CURRENT_DATE(), due_date, DAY) > 15 THEN 0.7
    WHEN DATE_DIFF(CURRENT_DATE(), due_date, DAY) > 0 THEN 0.5
    WHEN DATE_DIFF(due_date, CURRENT_DATE(), DAY) < 7 THEN 0.3
    ELSE 0.1
  END as late_payment_prob,
  CASE 
    WHEN DATE_DIFF(CURRENT_DATE(), due_date, DAY) > 30 THEN 'Invoice is significantly overdue'
    WHEN DATE_DIFF(CURRENT_DATE(), due_date, DAY) > 15 THEN 'Invoice is overdue'
    WHEN DATE_DIFF(CURRENT_DATE(), due_date, DAY) > 0 THEN 'Invoice is past due'
    WHEN DATE_DIFF(due_date, CURRENT_DATE(), DAY) < 7 THEN 'Due soon'
    ELSE 'Low risk'
  END as risk_reason,
  'v1.0' as model_version,
  CURRENT_TIMESTAMP() as ts
FROM \`$PROJECT_ID.$DATASET.invoices\`
WHERE status IN ('issued', 'overdue');
EOF

# Generate invoice features
echo "📈 Generating invoice features..."
bq --project_id=$PROJECT_ID query --use_legacy_sql=false <<EOF
INSERT INTO \`$PROJECT_ID.$DATASET.invoice_features\`
SELECT 
  i.invoice_id,
  GREATEST(0, DATE_DIFF(CURRENT_DATE(), i.due_date, DAY)) as days_overdue,
  DATE_DIFF(CURRENT_DATE(), i.issue_date, DAY) as invoice_age_days,
  COALESCE(cb.avg_days_to_pay, 30) as historical_avg_days_to_pay,
  COALESCE(cb.total_invoiced / NULLIF(cb.total_invoices, 0), i.amount_usd) as customer_avg_invoice_amount,
  COALESCE(cb.late_payments, 0) as num_prior_late,
  COALESCE(SUM(p.amount_usd), 0) as total_paid_to_date,
  ir.late_payment_prob,
  'v1.0' as model_version,
  CURRENT_TIMESTAMP() as ts
FROM \`$PROJECT_ID.$DATASET.invoices\` i
LEFT JOIN \`$PROJECT_ID.$DATASET.invoice_risk\` ir ON i.invoice_id = ir.invoice_id
LEFT JOIN \`$PROJECT_ID.$DATASET.customer_behavior\` cb ON i.customer_id = cb.customer_id
LEFT JOIN \`$PROJECT_ID.$DATASET.payments\` p ON i.invoice_id = p.invoice_id
WHERE i.status IN ('issued', 'overdue')
GROUP BY i.invoice_id, i.customer_id, i.amount_usd, i.issue_date, i.due_date, 
         ir.late_payment_prob, cb.avg_days_to_pay, cb.total_invoiced, 
         cb.total_invoices, cb.late_payments;
EOF

# Create some sample embeddings (mock data for demo)
echo "🧠 Creating sample embeddings..."
bq --project_id=$PROJECT_ID query --use_legacy_sql=false <<EOF
INSERT INTO \`$PROJECT_ID.$DATASET.embeddings\`
SELECT 
  CONCAT('invoice_', i.invoice_id) as doc_id,
  CONCAT('Invoice ', i.invoice_number, ' for ', c.name, ' amount $', i.amount_usd, ' due ', i.due_date) as text,
  [0.1, 0.2, 0.3, 0.4, 0.5] as embedding, -- Mock embedding
  'invoice' as doc_type,
  CURRENT_TIMESTAMP() as created_ts
FROM \`$PROJECT_ID.$DATASET.invoices\` i
LEFT JOIN \`$PROJECT_ID.$DATASET.customers\` c ON i.customer_id = c.customer_id
WHERE i.status IN ('issued', 'overdue')
LIMIT 10;
EOF

# Display summary
echo "✅ Demo data setup complete!"
echo ""
echo "📊 Dataset Summary:"
echo "==================="

# Count records
CUSTOMERS=$(bq --project_id=$PROJECT_ID query --use_legacy_sql=false --format=csv "SELECT COUNT(*) as count FROM \`$PROJECT_ID.$DATASET.customers\`" | tail -n +2)
INVOICES=$(bq --project_id=$PROJECT_ID query --use_legacy_sql=false --format=csv "SELECT COUNT(*) as count FROM \`$PROJECT_ID.$DATASET.invoices\`" | tail -n +2)
PAYMENTS=$(bq --project_id=$PROJECT_ID query --use_legacy_sql=false --format=csv "SELECT COUNT(*) as count FROM \`$PROJECT_ID.$DATASET.payments\`" | tail -n +2)
RISK_PREDICTIONS=$(bq --project_id=$PROJECT_ID query --use_legacy_sql=false --format=csv "SELECT COUNT(*) as count FROM \`$PROJECT_ID.$DATASET.invoice_risk\`" | tail -n +2)

echo "Customers: $CUSTOMERS"
echo "Invoices: $INVOICES"
echo "Payments: $PAYMENTS"
echo "Risk Predictions: $RISK_PREDICTIONS"
echo ""

# Show high risk invoices
echo "🚨 High Risk Invoices:"
echo "======================"
bq --project_id=$PROJECT_ID query --use_legacy_sql=false --format=table <<EOF
SELECT 
  invoice_number,
  customer_name,
  amount_usd,
  due_date,
  days_overdue,
  ROUND(late_payment_prob, 2) as risk_score,
  ROUND(cash_at_risk, 2) as cash_at_risk
FROM \`$PROJECT_ID.$DATASET.high_risk_invoices\`
ORDER BY cash_at_risk DESC
LIMIT 5;
EOF

echo ""
echo "🎯 Next Steps:"
echo "1. Update your React frontend configuration with project ID: $PROJECT_ID"
echo "2. Run the React frontend: cd frontend && npm run dev"
echo "3. Test the FastAPI backend: cd backend && python main.py"
echo "4. Test the Fivetran connector with the sample data"
echo "5. Deploy to Google Cloud: ./infrastructure/scripts/quick-deploy.sh"
echo ""
echo "🔗 BigQuery Console: https://console.cloud.google.com/bigquery?project=$PROJECT_ID"
echo "📊 Dataset: $PROJECT_ID.$DATASET"
