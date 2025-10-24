#!/bin/bash
# Cashflow Guardian - Health Check Script
# Comprehensive health check for all deployed services

set -e

# Configuration
PROJECT_ID=${PROJECT_ID:-"your-gcp-project-id"}
REGION=${REGION:-"us-central1"}
ENVIRONMENT=${ENVIRONMENT:-"production"}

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
    echo "Usage: PROJECT_ID=your-project-id ./health-check.sh"
    exit 1
fi

log_info "🔍 Starting Cashflow Guardian Health Check..."
log_info "Project ID: $PROJECT_ID"
log_info "Region: $REGION"
log_info "Environment: $ENVIRONMENT"

# Set project
gcloud config set project $PROJECT_ID

# Health check results
HEALTH_STATUS="HEALTHY"
ISSUES=0

# Function to check service health
check_service() {
    local service_name=$1
    local url=$2
    local expected_status=$3
    
    log_info "Checking $service_name..."
    
    if curl -f -s "$url" > /dev/null 2>&1; then
        log_success "$service_name is healthy"
        return 0
    else
        log_error "$service_name is unhealthy"
        HEALTH_STATUS="UNHEALTHY"
        ISSUES=$((ISSUES + 1))
        return 1
    fi
}

# Function to check BigQuery data
check_bigquery_data() {
    local table_name=$1
    local expected_min_rows=$2
    
    log_info "Checking BigQuery table: $table_name..."
    
    local count=$(bq query --use_legacy_sql=false --format=csv "SELECT COUNT(*) as count FROM \`$PROJECT_ID.cashflow_guardian.$table_name\`" | tail -n +2)
    
    if [ "$count" -ge "$expected_min_rows" ]; then
        log_success "$table_name has $count rows (expected: $expected_min_rows+)"
        return 0
    else
        log_warning "$table_name has $count rows (expected: $expected_min_rows+)"
        return 1
    fi
}

# Function to check Cloud Run service
check_cloud_run() {
    local service_name=$1
    local region=$2
    
    log_info "Checking Cloud Run service: $service_name..."
    
    local status=$(gcloud run services describe $service_name --region=$region --format="value(status.conditions[0].status)" 2>/dev/null || echo "NOT_FOUND")
    
    if [ "$status" = "True" ]; then
        log_success "$service_name is running"
        return 0
    else
        log_error "$service_name is not running (status: $status)"
        HEALTH_STATUS="UNHEALTHY"
        ISSUES=$((ISSUES + 1))
        return 1
    fi
}

# Function to check Cloud Function
check_cloud_function() {
    local function_name=$1
    local region=$2
    
    log_info "Checking Cloud Function: $function_name..."
    
    local status=$(gcloud functions describe $function_name --region=$region --format="value(status.state)" 2>/dev/null || echo "NOT_FOUND")
    
    if [ "$status" = "ACTIVE" ]; then
        log_success "$function_name is active"
        return 0
    else
        log_error "$function_name is not active (status: $status)"
        HEALTH_STATUS="UNHEALTHY"
        ISSUES=$((ISSUES + 1))
        return 1
    fi
}

# Function to check BigQuery dataset
check_bigquery_dataset() {
    log_info "Checking BigQuery dataset..."
    
    if bq show $PROJECT_ID:cashflow_guardian > /dev/null 2>&1; then
        log_success "BigQuery dataset exists"
        return 0
    else
        log_error "BigQuery dataset not found"
        HEALTH_STATUS="UNHEALTHY"
        ISSUES=$((ISSUES + 1))
        return 1
    fi
}

# Function to check Cloud Storage bucket
check_storage_bucket() {
    local bucket_name=$1
    
    log_info "Checking Cloud Storage bucket: $bucket_name..."
    
    if gsutil ls gs://$bucket_name > /dev/null 2>&1; then
        log_success "Storage bucket exists"
        return 0
    else
        log_error "Storage bucket not found"
        HEALTH_STATUS="UNHEALTHY"
        ISSUES=$((ISSUES + 1))
        return 1
    fi
}

# Function to check service accounts
check_service_accounts() {
    log_info "Checking service accounts..."
    
    local accounts=("cashflow-guardian-api" "cashflow-guardian-connector" "cashflow-guardian-ai" "cashflow-guardian-document-ai")
    local all_exist=true
    
    for account in "${accounts[@]}"; do
        if gcloud iam service-accounts describe $account@$PROJECT_ID.iam.gserviceaccount.com > /dev/null 2>&1; then
            log_success "Service account $account exists"
        else
            log_error "Service account $account not found"
            all_exist=false
            HEALTH_STATUS="UNHEALTHY"
            ISSUES=$((ISSUES + 1))
        fi
    done
    
    if [ "$all_exist" = true ]; then
        return 0
    else
        return 1
    fi
}

# Function to check secrets
check_secrets() {
    log_info "Checking secrets..."
    
    local secrets=("sendgrid-api-key" "slack-webhook-url" "jwt-secret")
    local all_exist=true
    
    for secret in "${secrets[@]}"; do
        if gcloud secrets describe $secret > /dev/null 2>&1; then
            log_success "Secret $secret exists"
        else
            log_error "Secret $secret not found"
            all_exist=false
            HEALTH_STATUS="UNHEALTHY"
            ISSUES=$((ISSUES + 1))
        fi
    done
    
    if [ "$all_exist" = true ]; then
        return 0
    else
        return 1
    fi
}

# Function to check API endpoints
check_api_endpoints() {
    local api_url=$1
    
    log_info "Checking API endpoints..."
    
    # Health endpoint
    if curl -f -s "$api_url/health" > /dev/null 2>&1; then
        log_success "Health endpoint is responding"
    else
        log_error "Health endpoint is not responding"
        HEALTH_STATUS="UNHEALTHY"
        ISSUES=$((ISSUES + 1))
    fi
    
    # Invoices endpoint
    if curl -f -s "$api_url/api/v1/invoices" > /dev/null 2>&1; then
        log_success "Invoices endpoint is responding"
    else
        log_error "Invoices endpoint is not responding"
        HEALTH_STATUS="UNHEALTHY"
        ISSUES=$((ISSUES + 1))
    fi
    
    # Agent endpoint
    if curl -f -s "$api_url/api/v1/agent/query" -X POST -H "Content-Type: application/json" -d '{"query":"test"}' > /dev/null 2>&1; then
        log_success "Agent endpoint is responding"
    else
        log_error "Agent endpoint is not responding"
        HEALTH_STATUS="UNHEALTHY"
        ISSUES=$((ISSUES + 1))
    fi
}

# Get service URLs
API_URL=$(gcloud run services describe cashflow-guardian-api --region=$REGION --format="value(status.url)" 2>/dev/null || echo "")
FRONTEND_URL=$(gcloud run services describe cashflow-guardian-frontend --region=$REGION --format="value(status.url)" 2>/dev/null || echo "")
BUCKET_NAME="$PROJECT_ID-cashflow-guardian-documents"

# Run health checks
echo ""
log_info "🔍 Running comprehensive health checks..."
echo ""

# Check Cloud Run services
check_cloud_run "cashflow-guardian-api" "$REGION"
check_cloud_run "cashflow-guardian-frontend" "$REGION"

# Check Cloud Function
check_cloud_function "collection-workflow" "$REGION"

# Check BigQuery dataset
check_bigquery_dataset

# Check BigQuery tables and data
if [ "$HEALTH_STATUS" = "HEALTHY" ]; then
    check_bigquery_data "customers" 1
    check_bigquery_data "invoices" 1
    check_bigquery_data "payments" 0
    check_bigquery_data "invoice_risk" 1
fi

# Check Cloud Storage bucket
check_storage_bucket "$BUCKET_NAME"

# Check service accounts
check_service_accounts

# Check secrets
check_secrets

# Check API endpoints
if [ -n "$API_URL" ]; then
    check_api_endpoints "$API_URL"
else
    log_error "API URL not found"
    HEALTH_STATUS="UNHEALTHY"
    ISSUES=$((ISSUES + 1))
fi

# Check frontend
if [ -n "$FRONTEND_URL" ]; then
    check_service "Frontend" "$FRONTEND_URL"
else
    log_error "Frontend URL not found"
    HEALTH_STATUS="UNHEALTHY"
    ISSUES=$((ISSUES + 1))
fi

# Display health check summary
echo ""
log_info "🔍 Health Check Summary"
echo "========================"
echo ""

if [ "$HEALTH_STATUS" = "HEALTHY" ]; then
    log_success "🎉 All systems are healthy!"
    echo ""
    echo "✅ Status: $HEALTH_STATUS"
    echo "📊 Issues Found: $ISSUES"
    echo ""
    echo "🔗 Service URLs:"
    echo "   API: $API_URL"
    echo "   Frontend: $FRONTEND_URL"
    echo ""
    echo "📊 BigQuery Dataset: $PROJECT_ID.cashflow_guardian"
    echo "🗄️  Cloud Storage: gs://$BUCKET_NAME"
    echo ""
    echo "🚀 Your Cashflow Guardian platform is running smoothly!"
else
    log_error "⚠️  Some systems are unhealthy!"
    echo ""
    echo "❌ Status: $HEALTH_STATUS"
    echo "📊 Issues Found: $ISSUES"
    echo ""
    echo "🔧 Troubleshooting Steps:"
    echo "1. Check Cloud Run service logs:"
    echo "   gcloud logging read 'resource.type=cloud_run_revision' --limit=50"
    echo ""
    echo "2. Check BigQuery dataset:"
    echo "   bq ls $PROJECT_ID"
    echo ""
    echo "3. Check service accounts:"
    echo "   gcloud iam service-accounts list"
    echo ""
    echo "4. Check secrets:"
    echo "   gcloud secrets list"
    echo ""
    echo "5. Redeploy if necessary:"
    echo "   ./infrastructure/scripts/quick-deploy.sh"
fi

# Display useful links
echo ""
echo "🔗 Useful Links:"
echo "   - Cloud Run Console: https://console.cloud.google.com/run?project=$PROJECT_ID"
echo "   - BigQuery Console: https://console.cloud.google.com/bigquery?project=$PROJECT_ID"
echo "   - Cloud Storage Console: https://console.cloud.google.com/storage?project=$PROJECT_ID"
echo "   - IAM Console: https://console.cloud.google.com/iam-admin?project=$PROJECT_ID"
echo "   - Secret Manager: https://console.cloud.google.com/security/secret-manager?project=$PROJECT_ID"
echo "   - Monitoring: https://console.cloud.google.com/monitoring?project=$PROJECT_ID"
echo "   - Logging: https://console.cloud.google.com/logs?project=$PROJECT_ID"
echo ""

# Exit with appropriate code
if [ "$HEALTH_STATUS" = "HEALTHY" ]; then
    exit 0
else
    exit 1
fi
