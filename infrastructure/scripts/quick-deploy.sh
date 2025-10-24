#!/bin/bash
# Cashflow Guardian - Quick Deployment Script
# One-command deployment for development and testing

set -e

# Configuration
PROJECT_ID=${PROJECT_ID:-"your-gcp-project-id"}
REGION=${REGION:-"us-central1"}
ENVIRONMENT=${ENVIRONMENT:-"development"}
QUICK_DEPLOY=${QUICK_DEPLOY:-"true"}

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
    echo "Usage: PROJECT_ID=your-project-id ./quick-deploy.sh"
    exit 1
fi

log_info "🚀 Starting Cashflow Guardian Quick Deployment..."
log_info "Project ID: $PROJECT_ID"
log_info "Region: $REGION"
log_info "Environment: $ENVIRONMENT"

# Set project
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
    cloudscheduler.googleapis.com

# Create service accounts
log_info "Setting up service accounts..."
./infrastructure/scripts/setup-service-accounts.sh

# Create BigQuery dataset and tables
log_info "Creating BigQuery dataset and tables..."
bq mk --dataset --location=US $PROJECT_ID:cashflow_guardian || log_warning "Dataset may already exist"

# Create tables with schema
bq mk --table \
    --schema="customer_id:STRING,name:STRING,primary_contact_email:STRING,terms_days:INTEGER,last_payment_ts:TIMESTAMP,created_ts:TIMESTAMP" \
    $PROJECT_ID:cashflow_guardian.customers || log_warning "Table may already exist"

bq mk --table \
    --schema="invoice_id:STRING,customer_id:STRING,invoice_number:STRING,issue_date:DATE,due_date:DATE,amount_usd:FLOAT,currency:STRING,status:STRING,source:STRING,parsed_text:STRING,created_ts:TIMESTAMP,updated_ts:TIMESTAMP" \
    $PROJECT_ID:cashflow_guardian.invoices || log_warning "Table may already exist"

bq mk --table \
    --schema="payment_id:STRING,invoice_id:STRING,amount_usd:FLOAT,payment_date:DATE,payment_method:STRING,created_ts:TIMESTAMP" \
    $PROJECT_ID:cashflow_guardian.payments || log_warning "Table may already exist"

bq mk --table \
    --schema="invoice_id:STRING,late_payment_prob:FLOAT,risk_reason:STRING,model_version:STRING,ts:TIMESTAMP" \
    $PROJECT_ID:cashflow_guardian.invoice_risk || log_warning "Table may already exist"

# Create Cloud Storage bucket
log_info "Creating Cloud Storage bucket..."
BUCKET_NAME="$PROJECT_ID-cashflow-guardian-documents"
gsutil mb -p $PROJECT_ID -c STANDARD -l US gs://$BUCKET_NAME || log_warning "Bucket may already exist"

# Load sample data
log_info "Loading sample data..."
./infrastructure/scripts/seed-data.sh

# Build and deploy backend
log_info "Building and deploying backend..."
cd backend

# Create Dockerfile if it doesn't exist
if [ ! -f "Dockerfile" ]; then
    cat > Dockerfile << EOF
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
gcloud builds submit --tag gcr.io/$PROJECT_ID/cashflow-guardian-api:latest .

# Deploy to Cloud Run
gcloud run deploy cashflow-guardian-api \
    --image gcr.io/$PROJECT_ID/cashflow-guardian-api:latest \
    --platform managed \
    --region $REGION \
    --service-account cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com \
    --allow-unauthenticated \
    --memory 2Gi \
    --cpu 1 \
    --min-instances 0 \
    --max-instances 5 \
    --set-env-vars "GOOGLE_CLOUD_PROJECT=$PROJECT_ID,BIGQUERY_DATASET=cashflow_guardian,VERTEX_AI_LOCATION=$REGION,DOCUMENT_AI_LOCATION=us,CLOUD_STORAGE_BUCKET=$BUCKET_NAME,ENVIRONMENT=$ENVIRONMENT"

cd ..

# Build and deploy frontend
log_info "Building and deploying frontend..."
cd frontend

# Create Dockerfile if it doesn't exist
if [ ! -f "Dockerfile" ]; then
    cat > Dockerfile << EOF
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

# Create nginx config if it doesn't exist
if [ ! -f "nginx.conf" ]; then
    cat > nginx.conf << EOF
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
            proxy_pass https://cashflow-guardian-api-$REGION-$PROJECT_ID.a.run.app/;
            proxy_set_header Host \$host;
            proxy_set_header X-Real-IP \$remote_addr;
            proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto \$scheme;
        }
    }
}
EOF
fi

# Build and push Docker image
gcloud builds submit --tag gcr.io/$PROJECT_ID/cashflow-guardian-frontend:latest .

# Deploy to Cloud Run
gcloud run deploy cashflow-guardian-frontend \
    --image gcr.io/$PROJECT_ID/cashflow-guardian-frontend:latest \
    --platform managed \
    --region $REGION \
    --allow-unauthenticated \
    --memory 1Gi \
    --cpu 1 \
    --min-instances 0 \
    --max-instances 3

cd ..

# Create Cloud Function for automation
log_info "Creating Cloud Function..."
mkdir -p functions/collection_workflow

cat > functions/collection_workflow/main.py << EOF
import functions_framework
import json
from google.cloud import bigquery
from google.cloud import secretmanager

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
EOF

# Deploy Cloud Function
gcloud functions deploy collection-workflow \
    --runtime python39 \
    --trigger-http \
    --allow-unauthenticated \
    --source functions/collection_workflow \
    --entry-point collection_workflow \
    --region $REGION \
    --memory 512Mi \
    --timeout 540s \
    --service-account cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com \
    --set-env-vars "GOOGLE_CLOUD_PROJECT=$PROJECT_ID,BIGQUERY_DATASET=cashflow_guardian"

# Create secrets
log_info "Creating secrets..."
echo "your-sendgrid-api-key" | gcloud secrets create sendgrid-api-key --data-file=- || log_warning "Secret may already exist"
echo "your-slack-webhook-url" | gcloud secrets create slack-webhook-url --data-file=- || log_warning "Secret may already exist"
echo "your-jwt-secret-key" | gcloud secrets create jwt-secret --data-file=- || log_warning "Secret may already exist"

# Get deployment URLs
API_URL=$(gcloud run services describe cashflow-guardian-api --region=$REGION --format="value(status.url)")
FRONTEND_URL=$(gcloud run services describe cashflow-guardian-frontend --region=$REGION --format="value(status.url)")

# Test deployment
log_info "Testing deployment..."
sleep 30

# Test API health
if curl -f "$API_URL/health" > /dev/null 2>&1; then
    log_success "API health check passed"
else
    log_warning "API health check failed"
fi

# Test frontend
if curl -f "$FRONTEND_URL" > /dev/null 2>&1; then
    log_success "Frontend health check passed"
else
    log_warning "Frontend health check failed"
fi

# Display deployment summary
log_success "🎉 Quick deployment completed successfully!"
echo ""
echo "🚀 Cashflow Guardian Quick Deployment Summary"
echo "============================================="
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
echo "📋 Quick Test Commands:"
echo "   curl $API_URL/health"
echo "   curl $API_URL/api/v1/invoices"
echo "   curl $FRONTEND_URL"
echo ""
echo "🔗 Useful Links:"
echo "   - Cloud Run Console: https://console.cloud.google.com/run?project=$PROJECT_ID"
echo "   - BigQuery Console: https://console.cloud.google.com/bigquery?project=$PROJECT_ID"
echo "   - Secret Manager: https://console.cloud.google.com/security/secret-manager?project=$PROJECT_ID"
echo ""
echo "🚀 Your Cashflow Guardian platform is ready for development and testing!"
echo ""
echo "📝 Next Steps:"
echo "1. Configure your Fivetran connector with keys/connector-key.json"
echo "2. Set up external service integrations (SendGrid, Slack)"
echo "3. Test the API endpoints"
echo "4. Access the frontend at $FRONTEND_URL"
echo "5. Start developing your custom features"
