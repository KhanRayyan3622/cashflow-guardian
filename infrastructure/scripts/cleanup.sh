#!/bin/bash
# Cashflow Guardian - Cleanup Script
# Removes all deployed resources (use with caution!)

set -e

# Configuration
PROJECT_ID=${PROJECT_ID:-"your-gcp-project-id"}
REGION=${REGION:-"us-central1"}
CONFIRM=${CONFIRM:-"false"}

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
    echo "Usage: PROJECT_ID=your-project-id ./cleanup.sh"
    exit 1
fi

# Confirmation check
if [ "$CONFIRM" != "true" ]; then
    log_warning "This will delete ALL Cashflow Guardian resources!"
    log_warning "This action cannot be undone!"
    echo ""
    echo "To confirm deletion, run:"
    echo "CONFIRM=true PROJECT_ID=$PROJECT_ID ./cleanup.sh"
    exit 1
fi

log_info "🧹 Starting Cashflow Guardian cleanup..."
log_info "Project ID: $PROJECT_ID"
log_info "Region: $REGION"

# Set project
gcloud config set project $PROJECT_ID

# Delete Cloud Run services
log_info "Deleting Cloud Run services..."
gcloud run services delete cashflow-guardian-api --region=$REGION --quiet || log_warning "API service may not exist"
gcloud run services delete cashflow-guardian-frontend --region=$REGION --quiet || log_warning "Frontend service may not exist"

# Delete Cloud Functions
log_info "Deleting Cloud Functions..."
gcloud functions delete collection-workflow --region=$REGION --quiet || log_warning "Function may not exist"

# Delete Cloud Scheduler jobs
log_info "Deleting Cloud Scheduler jobs..."
gcloud scheduler jobs delete daily-collection-workflow --quiet || log_warning "Job may not exist"

# Delete Pub/Sub topics
log_info "Deleting Pub/Sub topics..."
gcloud pubsub topics delete collection-events --quiet || log_warning "Topic may not exist"
gcloud pubsub topics delete document-processing --quiet || log_warning "Topic may not exist"
gcloud pubsub topics delete ml-predictions --quiet || log_warning "Topic may not exist"

# Delete Cloud Storage bucket
log_info "Deleting Cloud Storage bucket..."
BUCKET_NAME="$PROJECT_ID-cashflow-guardian-documents"
gsutil rm -r gs://$BUCKET_NAME || log_warning "Bucket may not exist"

# Delete BigQuery dataset
log_info "Deleting BigQuery dataset..."
bq rm -r -f $PROJECT_ID:cashflow_guardian || log_warning "Dataset may not exist"

# Delete secrets
log_info "Deleting secrets..."
gcloud secrets delete sendgrid-api-key --quiet || log_warning "Secret may not exist"
gcloud secrets delete slack-webhook-url --quiet || log_warning "Secret may not exist"
gcloud secrets delete jwt-secret --quiet || log_warning "Secret may not exist"

# Delete service accounts
log_info "Deleting service accounts..."
gcloud iam service-accounts delete cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com --quiet || log_warning "Service account may not exist"
gcloud iam service-accounts delete cashflow-guardian-connector@$PROJECT_ID.iam.gserviceaccount.com --quiet || log_warning "Service account may not exist"
gcloud iam service-accounts delete cashflow-guardian-ai@$PROJECT_ID.iam.gserviceaccount.com --quiet || log_warning "Service account may not exist"
gcloud iam service-accounts delete cashflow-guardian-document-ai@$PROJECT_ID.iam.gserviceaccount.com --quiet || log_warning "Service account may not exist"

# Delete VPC connector
log_info "Deleting VPC connector..."
gcloud compute networks vpc-access connectors delete cashflow-guardian-connector --region=$REGION --quiet || log_warning "VPC connector may not exist"

# Delete monitoring policies
log_info "Deleting monitoring policies..."
gcloud alpha monitoring policies list --filter="displayName:High Cash at Risk Alert" --format="value(name)" | xargs -r gcloud alpha monitoring policies delete --quiet || log_warning "Policy may not exist"

# Delete log sinks
log_info "Deleting log sinks..."
gcloud logging sinks delete cashflow-guardian-logs --quiet || log_warning "Log sink may not exist"

# Delete Docker images
log_info "Deleting Docker images..."
gcloud container images delete gcr.io/$PROJECT_ID/cashflow-guardian-api:latest --quiet || log_warning "Image may not exist"
gcloud container images delete gcr.io/$PROJECT_ID/cashflow-guardian-frontend:latest --quiet || log_warning "Image may not exist"

# Delete local key files
log_info "Deleting local key files..."
rm -rf keys/ || log_warning "Keys directory may not exist"

# Delete environment file
log_info "Deleting environment file..."
rm -f .env || log_warning "Environment file may not exist"

# Delete temporary files
log_info "Cleaning up temporary files..."
rm -rf functions/collection_workflow/ || log_warning "Functions directory may not exist"

# Display cleanup summary
log_success "🧹 Cleanup completed successfully!"
echo ""
echo "🗑️  Cleanup Summary"
echo "=================="
echo ""
echo "📊 Project ID: $PROJECT_ID"
echo "🌍 Region: $REGION"
echo ""
echo "✅ Deleted Resources:"
echo "   • Cloud Run services (API, Frontend)"
echo "   • Cloud Functions"
echo "   • Cloud Scheduler jobs"
echo "   • Pub/Sub topics"
echo "   • Cloud Storage bucket"
echo "   • BigQuery dataset"
echo "   • Secret Manager secrets"
echo "   • Service accounts"
echo "   • VPC connector"
echo "   • Monitoring policies"
echo "   • Log sinks"
echo "   • Docker images"
echo "   • Local key files"
echo ""
echo "🔗 Useful Links:"
echo "   - Cloud Console: https://console.cloud.google.com?project=$PROJECT_ID"
echo "   - IAM Console: https://console.cloud.google.com/iam-admin?project=$PROJECT_ID"
echo "   - BigQuery Console: https://console.cloud.google.com/bigquery?project=$PROJECT_ID"
echo ""
echo "🚀 All Cashflow Guardian resources have been removed!"
echo ""
echo "📝 Note:"
echo "   • Some resources may take a few minutes to be fully deleted"
echo "   • Check the Cloud Console to verify all resources are removed"
echo "   • You can now redeploy with a clean slate"
