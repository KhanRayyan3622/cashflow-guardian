#!/bin/bash
# Cashflow Guardian - Service Account Setup Script
# Creates and configures service accounts with proper IAM roles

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
    echo "Usage: PROJECT_ID=your-project-id ./setup-service-accounts.sh"
    exit 1
fi

log_info "Setting up service accounts for Cashflow Guardian..."
log_info "Project ID: $PROJECT_ID"
log_info "Region: $REGION"
log_info "Environment: $ENVIRONMENT"

# Set project
gcloud config set project $PROJECT_ID

# Create service accounts
log_info "Creating service accounts..."

# API Service Account
log_info "Creating cashflow-guardian-api service account..."
gcloud iam service-accounts create cashflow-guardian-api \
    --display-name="Cashflow Guardian API Service Account" \
    --description="Service account for Cashflow Guardian API operations" \
    || log_warning "Service account cashflow-guardian-api may already exist"

# Connector Service Account
log_info "Creating cashflow-guardian-connector service account..."
gcloud iam service-accounts create cashflow-guardian-connector \
    --display-name="Cashflow Guardian Connector Service Account" \
    --description="Service account for Fivetran connector operations" \
    || log_warning "Service account cashflow-guardian-connector may already exist"

# AI Service Account
log_info "Creating cashflow-guardian-ai service account..."
gcloud iam service-accounts create cashflow-guardian-ai \
    --display-name="Cashflow Guardian AI Service Account" \
    --description="Service account for AI and ML operations" \
    || log_warning "Service account cashflow-guardian-ai may already exist"

# Document AI Service Account
log_info "Creating cashflow-guardian-document-ai service account..."
gcloud iam service-accounts create cashflow-guardian-document-ai \
    --display-name="Cashflow Guardian Document AI Service Account" \
    --description="Service account for Document AI operations" \
    || log_warning "Service account cashflow-guardian-document-ai may already exist"

# Grant IAM roles to API service account
log_info "Granting IAM roles to API service account..."

# BigQuery roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/bigquery.admin"

# Vertex AI roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/aiplatform.user"

# Document AI roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/documentai.apiUser"

# Secret Manager roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/secretmanager.secretAccessor"

# Storage roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/storage.admin"

# Logging roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/logging.logWriter"

# Monitoring roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/monitoring.metricWriter"

# Cloud Run roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/run.invoker"

# Pub/Sub roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/pubsub.publisher"

gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/pubsub.subscriber"

# Grant IAM roles to connector service account
log_info "Granting IAM roles to connector service account..."

# BigQuery data roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-connector@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/bigquery.dataEditor"

gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-connector@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/bigquery.jobUser"

# Storage roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-connector@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/storage.admin"

# Grant IAM roles to AI service account
log_info "Granting IAM roles to AI service account..."

# Vertex AI roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-ai@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/aiplatform.user"

# BigQuery roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-ai@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/bigquery.dataEditor"

gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-ai@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/bigquery.jobUser"

# Storage roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-ai@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/storage.objectViewer"

# Grant IAM roles to Document AI service account
log_info "Granting IAM roles to Document AI service account..."

# Document AI roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-document-ai@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/documentai.apiUser"

# Storage roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-document-ai@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/storage.objectViewer"

# BigQuery roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-document-ai@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/bigquery.dataEditor"

# Create service account keys
log_info "Creating service account keys..."

# Create keys directory
mkdir -p keys

# API service account key
log_info "Creating API service account key..."
gcloud iam service-accounts keys create keys/api-key.json \
    --iam-account=cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com

# Connector service account key
log_info "Creating connector service account key..."
gcloud iam service-accounts keys create keys/connector-key.json \
    --iam-account=cashflow-guardian-connector@$PROJECT_ID.iam.gserviceaccount.com

# AI service account key
log_info "Creating AI service account key..."
gcloud iam service-accounts keys create keys/ai-key.json \
    --iam-account=cashflow-guardian-ai@$PROJECT_ID.iam.gserviceaccount.com

# Document AI service account key
log_info "Creating Document AI service account key..."
gcloud iam service-accounts keys create keys/document-ai-key.json \
    --iam-account=cashflow-guardian-document-ai@$PROJECT_ID.iam.gserviceaccount.com

# Set proper permissions on key files
chmod 600 keys/*.json

# Create environment file for local development
log_info "Creating environment file..."
cat > .env << EOF
# Cashflow Guardian Environment Variables
GOOGLE_CLOUD_PROJECT=$PROJECT_ID
BIGQUERY_DATASET=cashflow_guardian
VERTEX_AI_LOCATION=$REGION
DOCUMENT_AI_LOCATION=us
CLOUD_STORAGE_BUCKET=$PROJECT_ID-cashflow-guardian-documents
ENVIRONMENT=$ENVIRONMENT
LOG_LEVEL=INFO

# Service Account Key Paths
API_SERVICE_ACCOUNT_KEY=keys/api-key.json
CONNECTOR_SERVICE_ACCOUNT_KEY=keys/connector-key.json
AI_SERVICE_ACCOUNT_KEY=keys/ai-key.json
DOCUMENT_AI_SERVICE_ACCOUNT_KEY=keys/document-ai-key.json

# API Configuration
API_HOST=0.0.0.0
API_PORT=8080
ALLOWED_ORIGINS=http://localhost:3000,http://localhost:80
ALLOWED_HOSTS=localhost,127.0.0.1

# Database Configuration
DATABASE_URL=bigquery://$PROJECT_ID/cashflow_guardian

# Security
JWT_SECRET=your-jwt-secret-key-change-this-in-production
ENCRYPTION_KEY=your-encryption-key-change-this-in-production

# External Services
SENDGRID_API_KEY=your-sendgrid-api-key
SLACK_WEBHOOK_URL=your-slack-webhook-url
EOF

# Create service account summary
log_info "Creating service account summary..."
cat > keys/service-accounts-summary.txt << EOF
Cashflow Guardian Service Accounts Summary
==========================================

Project ID: $PROJECT_ID
Region: $REGION
Environment: $ENVIRONMENT
Created: $(date)

Service Accounts:
================

1. cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com
   - Purpose: API operations and Cloud Run service
   - Key file: keys/api-key.json
   - Roles: BigQuery Admin, Vertex AI User, Document AI User, Secret Manager Accessor, Storage Admin, Logging Writer, Monitoring Writer, Cloud Run Invoker, Pub/Sub Publisher/Subscriber

2. cashflow-guardian-connector@$PROJECT_ID.iam.gserviceaccount.com
   - Purpose: Fivetran connector operations
   - Key file: keys/connector-key.json
   - Roles: BigQuery Data Editor, BigQuery Job User, Storage Admin

3. cashflow-guardian-ai@$PROJECT_ID.iam.gserviceaccount.com
   - Purpose: AI and ML operations
   - Key file: keys/ai-key.json
   - Roles: Vertex AI User, BigQuery Data Editor, BigQuery Job User, Storage Object Viewer

4. cashflow-guardian-document-ai@$PROJECT_ID.iam.gserviceaccount.com
   - Purpose: Document AI operations
   - Key file: keys/document-ai-key.json
   - Roles: Document AI API User, Storage Object Viewer, BigQuery Data Editor

Usage Instructions:
==================

1. For Fivetran Connector:
   - Use keys/connector-key.json
   - Configure in Fivetran connector settings

2. For API Development:
   - Use keys/api-key.json
   - Set GOOGLE_APPLICATION_CREDENTIALS=keys/api-key.json

3. For AI Operations:
   - Use keys/ai-key.json
   - Set GOOGLE_APPLICATION_CREDENTIALS=keys/ai-key.json

4. For Document AI:
   - Use keys/document-ai-key.json
   - Set GOOGLE_APPLICATION_CREDENTIALS=keys/document-ai-key.json

Security Notes:
==============

- Keep all key files secure and never commit them to version control
- Rotate keys regularly (recommended: every 90 days)
- Use least privilege principle - only grant necessary permissions
- Monitor service account usage in Cloud Console

Next Steps:
===========

1. Configure your Fivetran connector with keys/connector-key.json
2. Set up your application with the appropriate service account key
3. Test the service accounts with your application
4. Monitor usage and rotate keys as needed

EOF

# Display summary
log_success "Service account setup completed successfully!"
echo ""
echo "🔑 Service Account Summary"
echo "========================="
echo ""
echo "📊 Project ID: $PROJECT_ID"
echo "🌍 Region: $REGION"
echo "🏷️  Environment: $ENVIRONMENT"
echo ""
echo "🔑 Service Accounts Created:"
echo "   • cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com"
echo "   • cashflow-guardian-connector@$PROJECT_ID.iam.gserviceaccount.com"
echo "   • cashflow-guardian-ai@$PROJECT_ID.iam.gserviceaccount.com"
echo "   • cashflow-guardian-document-ai@$PROJECT_ID.iam.gserviceaccount.com"
echo ""
echo "📁 Key Files Created:"
echo "   • keys/api-key.json"
echo "   • keys/connector-key.json"
echo "   • keys/ai-key.json"
echo "   • keys/document-ai-key.json"
echo ""
echo "📋 Next Steps:"
echo "1. Configure your Fivetran connector with keys/connector-key.json"
echo "2. Set up your application with the appropriate service account key"
echo "3. Test the service accounts with your application"
echo "4. Monitor usage and rotate keys as needed"
echo ""
echo "🔗 Useful Links:"
echo "   - IAM Console: https://console.cloud.google.com/iam-admin?project=$PROJECT_ID"
echo "   - Service Accounts: https://console.cloud.google.com/iam-admin/serviceaccounts?project=$PROJECT_ID"
echo "   - IAM Roles: https://console.cloud.google.com/iam-admin/roles?project=$PROJECT_ID"
echo ""
echo "🚀 Service accounts are ready for use!"
