#!/bin/bash
set -e

# Cashflow Guardian GCP Deployment Script
# Deploys all components to Google Cloud Platform

echo "🚀 Deploying Cashflow Guardian to Google Cloud Platform..."
echo "========================================================"

PROJECT_ID=${PROJECT_ID:-"your-gcp-project-id"}
REGION=${REGION:-"us-central1"}
LOCATION=${LOCATION:-"us"}

# Check if PROJECT_ID is set
if [ "$PROJECT_ID" = "your-gcp-project-id" ]; then
    echo "❌ Please set PROJECT_ID environment variable"
    echo "Usage: PROJECT_ID=your-project-id ./deploy_to_gcp.sh"
    exit 1
fi

echo "📊 Project ID: $PROJECT_ID"
echo "📊 Region: $REGION"
echo "📊 Location: $LOCATION"
echo ""

# Set project
echo "🔧 Setting GCP project..."
gcloud config set project $PROJECT_ID

# Enable required APIs
echo "🔧 Enabling required APIs..."
gcloud services enable \
    bigquery.googleapis.com \
    storage.googleapis.com \
    documentai.googleapis.com \
    aiplatform.googleapis.com \
    cloudfunctions.googleapis.com \
    cloudscheduler.googleapis.com \
    secretmanager.googleapis.com \
    run.googleapis.com

# Create BigQuery dataset
echo "📊 Creating BigQuery dataset..."
bq --project_id=$PROJECT_ID mk -f --dataset cashflow_guardian || echo "Dataset already exists"

# Update DDL with actual project ID
echo "🏗️ Creating BigQuery tables..."
sed "s/YOUR_PROJECT_ID/$PROJECT_ID/g" gcp/bigquery/ddl.sql > /tmp/ddl_updated.sql
bq --project_id=$PROJECT_ID query --use_legacy_sql=false < /tmp/ddl_updated.sql

# Load sample data
echo "📥 Loading sample data..."
./gcp/scripts/seed_demo.sh

# Create Cloud Storage bucket
echo "🗄️ Creating Cloud Storage bucket..."
BUCKET_NAME="cashflow-guardian-$PROJECT_ID"
gsutil mb gs://$BUCKET_NAME || echo "Bucket already exists"

# Create secrets in Secret Manager
echo "🔐 Creating secrets..."
echo "your-sendgrid-api-key" | gcloud secrets create sendgrid-api-key --data-file=- || echo "Secret already exists"
echo "your-slack-webhook-url" | gcloud secrets create slack-webhook-url --data-file=- || echo "Secret already exists"

# Deploy Cloud Functions
echo "⚡ Deploying Cloud Functions..."

# Email function
cd functions/send_email
gcloud functions deploy send-collection-email \
    --runtime python39 \
    --trigger-http \
    --allow-unauthenticated \
    --set-env-vars PROJECT_ID=$PROJECT_ID \
    --region $REGION \
    --source . \
    --entry-point main

cd ../..

# Deploy Streamlit app to Cloud Run
echo "🌐 Deploying Streamlit app to Cloud Run..."

# Create Dockerfile for Streamlit app
cat > demo/streamlit_app/Dockerfile << EOF
FROM python:3.9-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install -r requirements.txt

COPY . .

EXPOSE 8080

CMD ["streamlit", "run", "app.py", "--server.port=8080", "--server.address=0.0.0.0"]
EOF

# Deploy to Cloud Run
cd demo/streamlit_app
gcloud run deploy cashflow-guardian-dashboard \
    --source . \
    --platform managed \
    --region $REGION \
    --allow-unauthenticated \
    --set-env-vars PROJECT_ID=$PROJECT_ID

cd ../..

# Create Cloud Scheduler job for automated tasks
echo "⏰ Creating Cloud Scheduler job..."
gcloud scheduler jobs create http daily-risk-assessment \
    --schedule="0 9 * * *" \
    --uri="https://$REGION-$PROJECT_ID.cloudfunctions.net/send-collection-email" \
    --http-method=POST \
    --headers="Content-Type=application/json" \
    --message-body='{"action": "daily_risk_assessment"}' \
    --time-zone="America/New_York" \
    || echo "Scheduler job already exists"

# Create IAM roles for service accounts
echo "🔑 Setting up IAM roles..."

# Create service account for Cloud Functions
gcloud iam service-accounts create cashflow-guardian-functions \
    --display-name="Cashflow Guardian Functions" \
    --description="Service account for Cashflow Guardian Cloud Functions" \
    || echo "Service account already exists"

# Grant necessary permissions
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-functions@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/bigquery.dataEditor"

gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-functions@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/secretmanager.secretAccessor"

gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-functions@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/aiplatform.user"

# Create service account for Fivetran connector
gcloud iam service-accounts create cashflow-guardian-connector \
    --display-name="Cashflow Guardian Connector" \
    --description="Service account for Fivetran connector" \
    || echo "Service account already exists"

# Grant connector permissions
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-connector@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/bigquery.dataEditor"

gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-connector@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/storage.objectAdmin"

# Create service account key for Fivetran
echo "🔑 Creating service account key for Fivetran..."
gcloud iam service-accounts keys create fivetran-key.json \
    --iam-account=cashflow-guardian-connector@$PROJECT_ID.iam.gserviceaccount.com

echo "✅ Service account key created: fivetran-key.json"
echo "   Use this key when configuring your Fivetran connector"

# Run smoke test
echo "🧪 Running smoke test..."
./scripts/run_smoke_test.sh

# Display deployment summary
echo ""
echo "🎉 Deployment Complete!"
echo "======================"
echo ""
echo "📊 BigQuery Dataset: $PROJECT_ID.cashflow_guardian"
echo "🗄️ Cloud Storage: gs://$BUCKET_NAME"
echo "⚡ Cloud Functions:"
echo "   - send-collection-email: https://$REGION-$PROJECT_ID.cloudfunctions.net/send-collection-email"
echo "🌐 Cloud Run:"
echo "   - cashflow-guardian-dashboard: https://cashflow-guardian-dashboard-[hash]-uc.a.run.app"
echo "⏰ Cloud Scheduler: daily-risk-assessment"
echo ""
echo "🔑 Service Accounts:"
echo "   - cashflow-guardian-functions@$PROJECT_ID.iam.gserviceaccount.com"
echo "   - cashflow-guardian-connector@$PROJECT_ID.iam.gserviceaccount.com"
echo ""
echo "📋 Next Steps:"
echo "1. Configure Fivetran connector with fivetran-key.json"
echo "2. Update SendGrid and Slack secrets in Secret Manager"
echo "3. Test the Cloud Run dashboard"
echo "4. Set up your Fivetran connector with the custom connector code"
echo "5. Run the embedding pipeline: python vertex/embedding_pipeline.py"
echo ""
echo "🔗 Useful Links:"
echo "   - BigQuery Console: https://console.cloud.google.com/bigquery?project=$PROJECT_ID"
echo "   - Cloud Run Console: https://console.cloud.google.com/run?project=$PROJECT_ID"
echo "   - Cloud Functions Console: https://console.cloud.google.com/functions?project=$PROJECT_ID"
echo "   - Secret Manager: https://console.cloud.google.com/security/secret-manager?project=$PROJECT_ID"
