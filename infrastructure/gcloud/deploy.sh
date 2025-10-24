#!/bin/bash
# Cashflow Guardian - Google Cloud Deployment Script
# Production-grade deployment using gcloud CLI

set -e

# Configuration
PROJECT_ID=${PROJECT_ID:-"your-gcp-project-id"}
REGION=${REGION:-"us-central1"}
ZONE=${ZONE:-"us-central1-a"}
ENVIRONMENT=${ENVIRONMENT:-"production"}
SERVICE_NAME="cashflow-guardian-api"
FRONTEND_SERVICE_NAME="cashflow-guardian-frontend"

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
    echo "Usage: PROJECT_ID=your-project-id ./deploy.sh"
    exit 1
fi

log_info "Starting Cashflow Guardian deployment..."
log_info "Project ID: $PROJECT_ID"
log_info "Region: $REGION"
log_info "Environment: $ENVIRONMENT"

# Set project
log_info "Setting GCP project..."
gcloud config set project $PROJECT_ID

# Enable required APIs
log_info "Enabling required APIs..."
gcloud services enable \
    bigquery.googleapis.com \
    cloudbuild.googleapis.com \
    cloudfunctions.googleapis.com \
    cloudrun.googleapis.com \
    documentai.googleapis.com \
    aiplatform.googleapis.com \
    secretmanager.googleapis.com \
    storage.googleapis.com \
    monitoring.googleapis.com \
    logging.googleapis.com \
    pubsub.googleapis.com \
    cloudscheduler.googleapis.com \
    vpcaccess.googleapis.com

# Create service accounts
log_info "Creating service accounts..."

# API Service Account
gcloud iam service-accounts create cashflow-guardian-api \
    --display-name="Cashflow Guardian API Service Account" \
    --description="Service account for Cashflow Guardian API" \
    || log_warning "Service account cashflow-guardian-api may already exist"

# Connector Service Account
gcloud iam service-accounts create cashflow-guardian-connector \
    --display-name="Cashflow Guardian Connector Service Account" \
    --description="Service account for Fivetran connector" \
    || log_warning "Service account cashflow-guardian-connector may already exist"

# AI Service Account
gcloud iam service-accounts create cashflow-guardian-ai \
    --display-name="Cashflow Guardian AI Service Account" \
    --description="Service account for AI and ML operations" \
    || log_warning "Service account cashflow-guardian-ai may already exist"

# Grant IAM roles to API service account
log_info "Granting IAM roles to API service account..."
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/bigquery.admin"

gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/aiplatform.user"

gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/documentai.apiUser"

gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/secretmanager.secretAccessor"

gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/storage.admin"

gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/logging.logWriter"

gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/monitoring.metricWriter"

# Grant IAM roles to connector service account
log_info "Granting IAM roles to connector service account..."
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-connector@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/bigquery.dataEditor"

gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-connector@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/storage.admin"

# Grant IAM roles to AI service account
log_info "Granting IAM roles to AI service account..."
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-ai@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/aiplatform.user"

gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-ai@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/bigquery.dataEditor"

# Create BigQuery dataset
log_info "Creating BigQuery dataset..."
bq mk --dataset \
    --location=US \
    --description="Dataset for Cashflow Guardian financial intelligence platform" \
    $PROJECT_ID:cashflow_guardian || log_warning "Dataset may already exist"

# Create BigQuery tables
log_info "Creating BigQuery tables..."

# Customers table
bq mk --table \
    --schema="customer_id:STRING,name:STRING,primary_contact_email:STRING,terms_days:INTEGER,last_payment_ts:TIMESTAMP,created_ts:TIMESTAMP" \
    --time_partitioning_field=created_ts \
    --clustering_fields=customer_id \
    $PROJECT_ID:cashflow_guardian.customers || log_warning "Table may already exist"

# Invoices table
bq mk --table \
    --schema="invoice_id:STRING,customer_id:STRING,invoice_number:STRING,issue_date:DATE,due_date:DATE,amount_usd:FLOAT,currency:STRING,status:STRING,source:STRING,parsed_text:STRING,created_ts:TIMESTAMP,updated_ts:TIMESTAMP" \
    --time_partitioning_field=created_ts \
    --clustering_fields=customer_id,status \
    $PROJECT_ID:cashflow_guardian.invoices || log_warning "Table may already exist"

# Payments table
bq mk --table \
    --schema="payment_id:STRING,invoice_id:STRING,amount_usd:FLOAT,payment_date:DATE,payment_method:STRING,created_ts:TIMESTAMP" \
    --time_partitioning_field=created_ts \
    --clustering_fields=invoice_id \
    $PROJECT_ID:cashflow_guardian.payments || log_warning "Table may already exist"

# Invoice risk table
bq mk --table \
    --schema="invoice_id:STRING,late_payment_prob:FLOAT,risk_reason:STRING,model_version:STRING,ts:TIMESTAMP" \
    --time_partitioning_field=ts \
    --clustering_fields=invoice_id \
    $PROJECT_ID:cashflow_guardian.invoice_risk || log_warning "Table may already exist"

# Create Cloud Storage bucket
log_info "Creating Cloud Storage bucket..."
BUCKET_NAME="$PROJECT_ID-cashflow-guardian-documents"
gsutil mb -p $PROJECT_ID -c STANDARD -l US gs://$BUCKET_NAME || log_warning "Bucket may already exist"

# Set bucket permissions
gsutil iam ch allUsers:objectViewer gs://$BUCKET_NAME

# Create VPC Access Connector
log_info "Creating VPC Access Connector..."
gcloud compute networks vpc-access connectors create cashflow-guardian-connector \
    --region=$REGION \
    --range=10.8.0.0/28 \
    --network=default || log_warning "VPC connector may already exist"

# Create secrets
log_info "Creating secrets..."

# SendGrid API key
echo "your-sendgrid-api-key" | gcloud secrets create sendgrid-api-key \
    --data-file=- \
    --replication-policy="automatic" || log_warning "Secret may already exist"

# Slack webhook URL
echo "your-slack-webhook-url" | gcloud secrets create slack-webhook-url \
    --data-file=- \
    --replication-policy="automatic" || log_warning "Secret may already exist"

# JWT secret
echo "your-jwt-secret-key" | gcloud secrets create jwt-secret \
    --data-file=- \
    --replication-policy="automatic" || log_warning "Secret may already exist"

# Build and deploy FastAPI backend
log_info "Building and deploying FastAPI backend..."

# Create Dockerfile for backend if it doesn't exist
if [ ! -f "backend/Dockerfile" ]; then
    cat > backend/Dockerfile << EOF
FROM python:3.9-slim

WORKDIR /app

# Install system dependencies
RUN apt-get update && apt-get install -y \\
    gcc \\
    && rm -rf /var/lib/apt/lists/*

# Copy requirements and install Python dependencies
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Copy application code
COPY . .

# Expose port
EXPOSE 8080

# Run the application
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8080"]
EOF
fi

# Build and push Docker image
log_info "Building Docker image..."
cd backend
gcloud builds submit --tag gcr.io/$PROJECT_ID/$SERVICE_NAME:latest .
cd ..

# Deploy to Cloud Run
log_info "Deploying to Cloud Run..."
gcloud run deploy $SERVICE_NAME \
    --image gcr.io/$PROJECT_ID/$SERVICE_NAME:latest \
    --platform managed \
    --region $REGION \
    --service-account cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com \
    --allow-unauthenticated \
    --memory 4Gi \
    --cpu 2 \
    --min-instances 1 \
    --max-instances 10 \
    --vpc-connector cashflow-guardian-connector \
    --vpc-egress private-ranges-only \
    --set-env-vars "GOOGLE_CLOUD_PROJECT=$PROJECT_ID,BIGQUERY_DATASET=cashflow_guardian,VERTEX_AI_LOCATION=$REGION,DOCUMENT_AI_LOCATION=us,CLOUD_STORAGE_BUCKET=$BUCKET_NAME,ENVIRONMENT=$ENVIRONMENT"

# Build and deploy React frontend
log_info "Building and deploying React frontend..."

# Create Dockerfile for frontend if it doesn't exist
if [ ! -f "frontend/Dockerfile" ]; then
    cat > frontend/Dockerfile << EOF
FROM node:18-alpine as build

WORKDIR /app

# Copy package files
COPY package*.json ./

# Install dependencies
RUN npm ci --only=production

# Copy source code
COPY . .

# Build the app
RUN npm run build

# Production stage
FROM nginx:alpine

# Copy built app
COPY --from=build /app/build /usr/share/nginx/html

# Copy nginx config
COPY nginx.conf /etc/nginx/nginx.conf

# Expose port
EXPOSE 80

CMD ["nginx", "-g", "daemon off;"]
EOF
fi

# Create nginx config for frontend
if [ ! -f "frontend/nginx.conf" ]; then
    cat > frontend/nginx.conf << EOF
events {
    worker_connections 1024;
}

http {
    include /etc/nginx/mime.types;
    default_type application/octet-stream;

    server {
        listen 80;
        server_name _;
        root /usr/share/nginx/html;
        index index.html;

        # Handle React Router
        location / {
            try_files \$uri \$uri/ /index.html;
        }

        # API proxy
        location /api/ {
            proxy_pass https://$SERVICE_NAME-$REGION-$PROJECT_ID.a.run.app/;
            proxy_set_header Host \$host;
            proxy_set_header X-Real-IP \$remote_addr;
            proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto \$scheme;
        }
    }
}
EOF
fi

# Build and push frontend Docker image
log_info "Building frontend Docker image..."
cd frontend
gcloud builds submit --tag gcr.io/$PROJECT_ID/$FRONTEND_SERVICE_NAME:latest .
cd ..

# Deploy frontend to Cloud Run
log_info "Deploying frontend to Cloud Run..."
gcloud run deploy $FRONTEND_SERVICE_NAME \
    --image gcr.io/$PROJECT_ID/$FRONTEND_SERVICE_NAME:latest \
    --platform managed \
    --region $REGION \
    --allow-unauthenticated \
    --memory 1Gi \
    --cpu 1 \
    --min-instances 1 \
    --max-instances 5

# Create Cloud Functions for automation
log_info "Creating Cloud Functions..."

# Collection workflow function
mkdir -p functions/collection_workflow
cat > functions/collection_workflow/main.py << EOF
import functions_framework
import json
from google.cloud import bigquery
from google.cloud import secretmanager
import sendgrid
from sendgrid.helpers.mail import Mail

@functions_framework.cloud_event
def collection_workflow(cloud_event):
    """Cloud Function for collection workflow automation."""
    print("Collection workflow triggered")
    
    # Your collection workflow logic here
    return {"status": "success"}
EOF

cat > functions/collection_workflow/requirements.txt << EOF
functions-framework==3.*
google-cloud-bigquery==3.11.0
google-cloud-secret-manager==2.16.0
sendgrid==6.10.0
EOF

# Deploy collection workflow function
gcloud functions deploy collection-workflow \
    --runtime python39 \
    --trigger-http \
    --allow-unauthenticated \
    --source functions/collection_workflow \
    --entry-point collection_workflow \
    --region $REGION \
    --memory 1Gi \
    --timeout 540s \
    --service-account cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com \
    --set-env-vars GOOGLE_CLOUD_PROJECT=$PROJECT_ID,BIGQUERY_DATASET=cashflow_guardian

# Create Cloud Scheduler job
log_info "Creating Cloud Scheduler job..."
gcloud scheduler jobs create http daily-collection-workflow \
    --schedule="0 9 * * *" \
    --uri="https://$REGION-$PROJECT_ID.cloudfunctions.net/collection-workflow" \
    --http-method=POST \
    --headers="Content-Type=application/json" \
    --message-body='{"action": "daily_collection_workflow"}' \
    --time-zone="America/New_York" \
    || log_warning "Scheduler job may already exist"

# Create monitoring alert
log_info "Creating monitoring alert..."
gcloud alpha monitoring policies create \
    --policy-from-file=- << EOF
{
  "displayName": "High Cash at Risk Alert",
  "conditions": [
    {
      "displayName": "High cash at risk",
      "conditionThreshold": {
        "filter": "resource.type=\"bigquery_dataset\"",
        "duration": "300s",
        "comparison": "COMPARISON_GREATER_THAN",
        "thresholdValue": 100000
      }
    }
  ],
  "combiner": "OR"
}
EOF

# Load sample data
log_info "Loading sample data..."
if [ -f "samples/customers.csv" ]; then
    bq load --autodetect --source_format=CSV \
        $PROJECT_ID:cashflow_guardian.customers samples/customers.csv
fi

if [ -f "samples/invoice_export.csv" ]; then
    bq load --autodetect --source_format=CSV \
        $PROJECT_ID:cashflow_guardian.invoices samples/invoice_export.csv
fi

if [ -f "samples/payments.csv" ]; then
    bq load --autodetect --source_format=CSV \
        $PROJECT_ID:cashflow_guardian.payments samples/payments.csv
fi

# Generate service account keys for Fivetran
log_info "Generating service account keys..."
mkdir -p keys

# API service account key
gcloud iam service-accounts keys create keys/api-key.json \
    --iam-account=cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com

# Connector service account key
gcloud iam service-accounts keys create keys/connector-key.json \
    --iam-account=cashflow-guardian-connector@$PROJECT_ID.iam.gserviceaccount.com

# AI service account key
gcloud iam service-accounts keys create keys/ai-key.json \
    --iam-account=cashflow-guardian-ai@$PROJECT_ID.iam.gserviceaccount.com

# Get deployment URLs
API_URL=$(gcloud run services describe $SERVICE_NAME --region=$REGION --format="value(status.url)")
FRONTEND_URL=$(gcloud run services describe $FRONTEND_SERVICE_NAME --region=$REGION --format="value(status.url)")

# Display deployment summary
log_success "Deployment completed successfully!"
echo ""
echo "🎉 Cashflow Guardian Deployment Summary"
echo "========================================"
echo ""
echo "📊 Project ID: $PROJECT_ID"
echo "🌍 Region: $REGION"
echo "🏷️  Environment: $ENVIRONMENT"
echo ""
echo "🔗 Service URLs:"
echo "   API: $API_URL"
echo "   Frontend: $FRONTEND_URL"
echo ""
echo "📊 BigQuery Dataset: $PROJECT_ID.cashflow_guardian"
echo "🗄️  Cloud Storage: gs://$BUCKET_NAME"
echo ""
echo "🔑 Service Account Keys:"
echo "   API: keys/api-key.json"
echo "   Connector: keys/connector-key.json"
echo "   AI: keys/ai-key.json"
echo ""
echo "📋 Next Steps:"
echo "1. Update your Fivetran connector with keys/connector-key.json"
echo "2. Configure SendGrid and Slack secrets in Secret Manager"
echo "3. Test the API: curl $API_URL/health"
echo "4. Access the frontend: $FRONTEND_URL"
echo "5. Set up your Fivetran connector with the custom connector code"
echo ""
echo "🔗 Useful Links:"
echo "   - Cloud Run Console: https://console.cloud.google.com/run?project=$PROJECT_ID"
echo "   - BigQuery Console: https://console.cloud.google.com/bigquery?project=$PROJECT_ID"
echo "   - Secret Manager: https://console.cloud.google.com/security/secret-manager?project=$PROJECT_ID"
echo "   - Cloud Storage: https://console.cloud.google.com/storage?project=$PROJECT_ID"
echo "   - Vertex AI: https://console.cloud.google.com/vertex-ai?project=$PROJECT_ID"
echo "   - Document AI: https://console.cloud.google.com/document-ai?project=$PROJECT_ID"
echo ""
echo "🚀 Your Cashflow Guardian platform is ready for production!"
