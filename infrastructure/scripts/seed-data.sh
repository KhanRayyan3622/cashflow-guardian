#!/bin/bash
# Cashflow Guardian - Data Seeding Script
# Loads sample data into BigQuery for testing and development

set -e

# Configuration
PROJECT_ID=${PROJECT_ID:-"your-gcp-project-id"}
DATASET=${DATASET:-"cashflow_guardian"}
SAMPLES_DIR=${SAMPLES_DIR:-"$(pwd)/../samples"}

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Logging functions
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Check if PROJECT_ID is set
if [ "$PROJECT_ID" = "your-gcp-project-id" ]; then
    log_error "Please set PROJECT_ID environment variable"
    echo "Usage: PROJECT_ID=your-project-id ./seed-data.sh"
    exit 1
fi

log_info "Seeding Cashflow Guardian data..."
log_info "Project ID: $PROJECT_ID"
log_info "Dataset: $DATASET"
log_info "Samples Directory: $SAMPLES_DIR"

# Set project
gcloud config set project $PROJECT_ID

# Check if samples directory exists
if [ ! -d "$SAMPLES_DIR" ]; then
    log_error "Samples directory not found: $SAMPLES_DIR"
    exit 1
fi

# Create dataset if it doesn't exist
log_info "Creating BigQuery dataset..."
bq mk --dataset \
    --location=US \
    --description="Dataset for Cashflow Guardian financial intelligence platform" \
    $PROJECT_ID:$DATASET || log_warning "Dataset may already exist"

# Load customers data
if [ -f "$SAMPLES_DIR/customers.csv" ]; then
    log_info "Loading customers data..."
    bq load --autodetect --source_format=CSV \
        --skip_leading_rows=1 \
        $PROJECT_ID:$DATASET.customers $SAMPLES_DIR/customers.csv
    log_success "Customers data loaded successfully"
else
    log_warning "customers.csv not found in $SAMPLES_DIR"
fi

# Load invoices data
if [ -f "$SAMPLES_DIR/invoice_export.csv" ]; then
    log_info "Loading invoices data..."
    bq load --autodetect --source_format=CSV \
        --skip_leading_rows=1 \
        $PROJECT_ID:$DATASET.invoices $SAMPLES_DIR/invoice_export.csv
    log_success "Invoices data loaded successfully"
else
    log_warning "invoice_export.csv not found in $SAMPLES_DIR"
fi

# Load payments data
if [ -f "$SAMPLES_DIR/payments.csv" ]; then
    log_info "Loading payments data..."
    bq load --autodetect --source_format=CSV \
        --skip_leading_rows=1 \
        $PROJECT_ID:$DATASET.payments $SAMPLES_DIR/payments.csv
    log_success "Payments data loaded successfully"
else
    log_warning "payments.csv not found in $SAMPLES_DIR"
fi

# Create sample invoice risk data
log_info "Creating sample invoice risk data..."
bq query --use_legacy_sql=false << EOF
INSERT INTO \`$PROJECT_ID.$DATASET.invoice_risk\`
SELECT 
    invoice_id,
    CASE 
        WHEN DATE_DIFF(CURRENT_DATE(), due_date, DAY) > 30 THEN 0.9
        WHEN DATE_DIFF(CURRENT_DATE(), due_date, DAY) > 15 THEN 0.7
        WHEN DATE_DIFF(CURRENT_DATE(), due_date, DAY) > 0 THEN 0.5
        ELSE 0.2
    END as late_payment_prob,
    CASE 
        WHEN DATE_DIFF(CURRENT_DATE(), due_date, DAY) > 30 THEN 'Overdue by more than 30 days'
        WHEN DATE_DIFF(CURRENT_DATE(), due_date, DAY) > 15 THEN 'Overdue by more than 15 days'
        WHEN DATE_DIFF(CURRENT_DATE(), due_date, DAY) > 0 THEN 'Recently overdue'
        ELSE 'Not yet due'
    END as risk_reason,
    'v1.0' as model_version,
    CURRENT_TIMESTAMP() as ts
FROM \`$PROJECT_ID.$DATASET.invoices\`
WHERE status = 'issued'
EOF

log_success "Invoice risk data created successfully"

# Create sample features data
log_info "Creating sample features data..."
bq query --use_legacy_sql=false << EOF
CREATE OR REPLACE TABLE \`$PROJECT_ID.$DATASET.invoices_features\` AS
SELECT 
    i.invoice_id,
    DATE_DIFF(CURRENT_DATE(), i.due_date, DAY) as days_overdue,
    DATE_DIFF(CURRENT_DATE(), i.issue_date, DAY) as invoice_age_days,
    COALESCE(c.avg_days_to_pay, 30) as historical_avg_days_to_pay,
    COALESCE(c.avg_invoice_amount, i.amount_usd) as customer_avg_invoice_amount,
    COALESCE(c.num_prior_late, 0) as num_prior_late,
    COALESCE(p.total_paid, 0) as total_paid_to_date,
    ir.late_payment_prob,
    'v1.0' as model_version,
    CURRENT_TIMESTAMP() as ts
FROM \`$PROJECT_ID.$DATASET.invoices\` i
LEFT JOIN \`$PROJECT_ID.$DATASET.invoice_risk\` ir ON i.invoice_id = ir.invoice_id
LEFT JOIN (
    SELECT 
        customer_id,
        AVG(DATE_DIFF(payment_date, issue_date, DAY)) as avg_days_to_pay,
        AVG(amount_usd) as avg_invoice_amount,
        COUNT(CASE WHEN DATE_DIFF(payment_date, due_date, DAY) > 0 THEN 1 END) as num_prior_late
    FROM \`$PROJECT_ID.$DATASET.invoices\` i
    LEFT JOIN \`$PROJECT_ID.$DATASET.payments\` p ON i.invoice_id = p.invoice_id
    GROUP BY customer_id
) c ON i.customer_id = c.customer_id
LEFT JOIN (
    SELECT 
        invoice_id,
        SUM(amount_usd) as total_paid
    FROM \`$PROJECT_ID.$DATASET.payments\`
    GROUP BY invoice_id
) p ON i.invoice_id = p.invoice_id
EOF

log_success "Invoice features data created successfully"

# Create sample agent logs
log_info "Creating sample agent logs..."
bq query --use_legacy_sql=false << EOF
INSERT INTO \`$PROJECT_ID.$DATASET.agent_logs\`
SELECT 
    CONCAT('run_', FORMAT_TIMESTAMP('%Y%m%d_%H%M%S', CURRENT_TIMESTAMP()), '_', ROW_NUMBER() OVER()) as run_id,
    i.invoice_id,
    'risk_assessment' as action,
    CONCAT('Assessed risk for invoice ', i.invoice_number, ' - Risk score: ', ir.late_payment_prob) as agent_response,
    CURRENT_TIMESTAMP() as created_ts
FROM \`$PROJECT_ID.$DATASET.invoices\` i
LEFT JOIN \`$PROJECT_ID.$DATASET.invoice_risk\` ir ON i.invoice_id = ir.invoice_id
WHERE i.status = 'issued'
LIMIT 10
EOF

log_success "Agent logs created successfully"

# Create sample embeddings data
log_info "Creating sample embeddings data..."
bq query --use_legacy_sql=false << EOF
INSERT INTO \`$PROJECT_ID.$DATASET.embeddings\`
SELECT 
    CONCAT('doc_', i.invoice_id) as doc_id,
    CONCAT('Invoice ', i.invoice_number, ' for ', c.name, ' - Amount: $', i.amount_usd, ' - Due: ', i.due_date) as text,
    ARRAY[0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0] as embedding,
    CURRENT_TIMESTAMP() as created_ts
FROM \`$PROJECT_ID.$DATASET.invoices\` i
LEFT JOIN \`$PROJECT_ID.$DATASET.customers\` c ON i.customer_id = c.customer_id
WHERE i.status = 'issued'
LIMIT 5
EOF

log_success "Embeddings data created successfully"

# Verify data loading
log_info "Verifying data loading..."

# Check customers count
CUSTOMERS_COUNT=$(bq query --use_legacy_sql=false --format=csv "SELECT COUNT(*) as count FROM \`$PROJECT_ID.$DATASET.customers\`" | tail -n +2)
log_info "Customers loaded: $CUSTOMERS_COUNT"

# Check invoices count
INVOICES_COUNT=$(bq query --use_legacy_sql=false --format=csv "SELECT COUNT(*) as count FROM \`$PROJECT_ID.$DATASET.invoices\`" | tail -n +2)
log_info "Invoices loaded: $INVOICES_COUNT"

# Check payments count
PAYMENTS_COUNT=$(bq query --use_legacy_sql=false --format=csv "SELECT COUNT(*) as count FROM \`$PROJECT_ID.$DATASET.payments\`" | tail -n +2)
log_info "Payments loaded: $PAYMENTS_COUNT"

# Check invoice risk count
RISK_COUNT=$(bq query --use_legacy_sql=false --format=csv "SELECT COUNT(*) as count FROM \`$PROJECT_ID.$DATASET.invoice_risk\`" | tail -n +2)
log_info "Invoice risk records: $RISK_COUNT"

# Check features count
FEATURES_COUNT=$(bq query --use_legacy_sql=false --format=csv "SELECT COUNT(*) as count FROM \`$PROJECT_ID.$DATASET.invoices_features\`" | tail -n +2)
log_info "Invoice features records: $FEATURES_COUNT"

# Check agent logs count
LOGS_COUNT=$(bq query --use_legacy_sql=false --format=csv "SELECT COUNT(*) as count FROM \`$PROJECT_ID.$DATASET.agent_logs\`" | tail -n +2)
log_info "Agent logs records: $LOGS_COUNT"

# Check embeddings count
EMBEDDINGS_COUNT=$(bq query --use_legacy_sql=false --format=csv "SELECT COUNT(*) as count FROM \`$PROJECT_ID.$DATASET.embeddings\`" | tail -n +2)
log_info "Embeddings records: $EMBEDDINGS_COUNT"

# Create summary report
log_info "Creating data summary report..."
bq query --use_legacy_sql=false << EOF
SELECT 
    'customers' as table_name,
    COUNT(*) as record_count,
    'Customer data' as description
FROM \`$PROJECT_ID.$DATASET.customers\`
UNION ALL
SELECT 
    'invoices' as table_name,
    COUNT(*) as record_count,
    'Invoice data' as description
FROM \`$PROJECT_ID.$DATASET.invoices\`
UNION ALL
SELECT 
    'payments' as table_name,
    COUNT(*) as record_count,
    'Payment data' as description
FROM \`$PROJECT_ID.$DATASET.payments\`
UNION ALL
SELECT 
    'invoice_risk' as table_name,
    COUNT(*) as record_count,
    'Risk assessment data' as description
FROM \`$PROJECT_ID.$DATASET.invoice_risk\`
UNION ALL
SELECT 
    'invoices_features' as table_name,
    COUNT(*) as record_count,
    'ML features data' as description
FROM \`$PROJECT_ID.$DATASET.invoices_features\`
UNION ALL
SELECT 
    'agent_logs' as table_name,
    COUNT(*) as record_count,
    'AI agent logs' as description
FROM \`$PROJECT_ID.$DATASET.agent_logs\`
UNION ALL
SELECT 
    'embeddings' as table_name,
    COUNT(*) as record_count,
    'Vector embeddings' as description
FROM \`$PROJECT_ID.$DATASET.embeddings\`
ORDER BY table_name
EOF

# Display summary
log_success "Data seeding completed successfully!"
echo ""
echo "📊 Data Seeding Summary"
echo "======================="
echo ""
echo "📊 Project ID: $PROJECT_ID"
echo "🗄️  Dataset: $DATASET"
echo "📁 Samples Directory: $SAMPLES_DIR"
echo ""
echo "📈 Data Loaded:"
echo "   • Customers: $CUSTOMERS_COUNT records"
echo "   • Invoices: $INVOICES_COUNT records"
echo "   • Payments: $PAYMENTS_COUNT records"
echo "   • Invoice Risk: $RISK_COUNT records"
echo "   • Invoice Features: $FEATURES_COUNT records"
echo "   • Agent Logs: $LOGS_COUNT records"
echo "   • Embeddings: $EMBEDDINGS_COUNT records"
echo ""
echo "🔗 Useful Links:"
echo "   - BigQuery Console: https://console.cloud.google.com/bigquery?project=$PROJECT_ID"
echo "   - Dataset: https://console.cloud.google.com/bigquery?project=$PROJECT_ID&d=$DATASET"
echo ""
echo "📋 Next Steps:"
echo "1. Verify data in BigQuery Console"
echo "2. Test your application with the seeded data"
echo "3. Run ML model training with the features data"
echo "4. Test AI agent with the sample data"
echo ""
echo "🚀 Sample data is ready for testing!"
