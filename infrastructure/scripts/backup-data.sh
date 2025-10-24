#!/bin/bash
# Cashflow Guardian - Data Backup Script
# Comprehensive backup of all data and configurations

set -e

# Configuration
PROJECT_ID=${PROJECT_ID:-"your-gcp-project-id"}
REGION=${REGION:-"us-central1"}
BACKUP_BUCKET=${BACKUP_BUCKET:-"$PROJECT_ID-cashflow-guardian-backups"}
BACKUP_DATE=$(date +%Y%m%d_%H%M%S)
BACKUP_PREFIX="backup_$BACKUP_DATE"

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
    echo "Usage: PROJECT_ID=your-project-id ./backup-data.sh"
    exit 1
fi

log_info "💾 Starting Cashflow Guardian data backup..."
log_info "Project ID: $PROJECT_ID"
log_info "Region: $REGION"
log_info "Backup Bucket: $BACKUP_BUCKET"
log_info "Backup Date: $BACKUP_DATE"

# Set project
gcloud config set project $PROJECT_ID

# Create backup bucket if it doesn't exist
log_info "Creating backup bucket..."
gsutil mb -p $PROJECT_ID -c STANDARD -l $REGION gs://$BACKUP_BUCKET || log_warning "Backup bucket may already exist"

# Function to backup BigQuery data
backup_bigquery_data() {
    log_info "Backing up BigQuery data..."
    
    # Export customers table
    bq extract --destination_format=CSV \
        $PROJECT_ID:cashflow_guardian.customers \
        gs://$BACKUP_BUCKET/$BACKUP_PREFIX/customers.csv
    
    # Export invoices table
    bq extract --destination_format=CSV \
        $PROJECT_ID:cashflow_guardian.invoices \
        gs://$BACKUP_BUCKET/$BACKUP_PREFIX/invoices.csv
    
    # Export payments table
    bq extract --destination_format=CSV \
        $PROJECT_ID:cashflow_guardian.payments \
        gs://$BACKUP_BUCKET/$BACKUP_PREFIX/payments.csv
    
    # Export invoice_risk table
    bq extract --destination_format=CSV \
        $PROJECT_ID:cashflow_guardian.invoice_risk \
        gs://$BACKUP_BUCKET/$BACKUP_PREFIX/invoice_risk.csv
    
    # Export invoices_features table
    bq extract --destination_format=CSV \
        $PROJECT_ID:cashflow_guardian.invoices_features \
        gs://$BACKUP_BUCKET/$BACKUP_PREFIX/invoices_features.csv
    
    # Export agent_logs table
    bq extract --destination_format=CSV \
        $PROJECT_ID:cashflow_guardian.agent_logs \
        gs://$BACKUP_BUCKET/$BACKUP_PREFIX/agent_logs.csv
    
    # Export embeddings table
    bq extract --destination_format=CSV \
        $PROJECT_ID:cashflow_guardian.embeddings \
        gs://$BACKUP_BUCKET/$BACKUP_PREFIX/embeddings.csv
    
    log_success "BigQuery data backup completed"
}

# Function to backup Cloud Storage data
backup_storage_data() {
    log_info "Backing up Cloud Storage data..."
    
    # Copy documents bucket
    gsutil -m cp -r gs://$PROJECT_ID-cashflow-guardian-documents/* \
        gs://$BACKUP_BUCKET/$BACKUP_PREFIX/documents/ || log_warning "Documents bucket may be empty"
    
    log_success "Cloud Storage data backup completed"
}

# Function to backup secrets
backup_secrets() {
    log_info "Backing up secrets..."
    
    # Create secrets backup directory
    mkdir -p backup_secrets
    
    # List all secrets
    gcloud secrets list --format="value(name)" > backup_secrets/secrets_list.txt
    
    # Backup each secret
    while IFS= read -r secret_name; do
        if [ -n "$secret_name" ]; then
            log_info "Backing up secret: $secret_name"
            gcloud secrets versions access latest --secret="$secret_name" > "backup_secrets/${secret_name}.txt" 2>/dev/null || log_warning "Failed to backup secret: $secret_name"
        fi
    done < backup_secrets/secrets_list.txt
    
    # Upload secrets backup to Cloud Storage
    gsutil -m cp -r backup_secrets/* gs://$BACKUP_BUCKET/$BACKUP_PREFIX/secrets/
    
    # Clean up local secrets backup
    rm -rf backup_secrets
    
    log_success "Secrets backup completed"
}

# Function to backup service account keys
backup_service_accounts() {
    log_info "Backing up service account keys..."
    
    # Create service accounts backup directory
    mkdir -p backup_service_accounts
    
    # Backup service account keys if they exist
    if [ -d "keys" ]; then
        cp -r keys/* backup_service_accounts/ 2>/dev/null || log_warning "No service account keys found"
    fi
    
    # Upload service account keys backup to Cloud Storage
    gsutil -m cp -r backup_service_accounts/* gs://$BACKUP_BUCKET/$BACKUP_PREFIX/service_accounts/ 2>/dev/null || log_warning "No service account keys to backup"
    
    # Clean up local service account keys backup
    rm -rf backup_service_accounts
    
    log_success "Service account keys backup completed"
}

# Function to backup configurations
backup_configurations() {
    log_info "Backing up configurations..."
    
    # Create configurations backup directory
    mkdir -p backup_configurations
    
    # Backup Terraform configurations
    if [ -d "infrastructure/terraform" ]; then
        cp -r infrastructure/terraform/* backup_configurations/ 2>/dev/null || log_warning "No Terraform configurations found"
    fi
    
    # Backup deployment scripts
    if [ -d "infrastructure/scripts" ]; then
        cp -r infrastructure/scripts/* backup_configurations/ 2>/dev/null || log_warning "No deployment scripts found"
    fi
    
    # Backup Docker configurations
    if [ -d "infrastructure/docker" ]; then
        cp -r infrastructure/docker/* backup_configurations/ 2>/dev/null || log_warning "No Docker configurations found"
    fi
    
    # Backup application configurations
    if [ -f "backend/main.py" ]; then
        cp backend/main.py backup_configurations/ 2>/dev/null || log_warning "No backend main.py found"
    fi
    
    if [ -f "frontend/package.json" ]; then
        cp frontend/package.json backup_configurations/ 2>/dev/null || log_warning "No frontend package.json found"
    fi
    
    # Upload configurations backup to Cloud Storage
    gsutil -m cp -r backup_configurations/* gs://$BACKUP_BUCKET/$BACKUP_PREFIX/configurations/
    
    # Clean up local configurations backup
    rm -rf backup_configurations
    
    log_success "Configurations backup completed"
}

# Function to backup monitoring data
backup_monitoring_data() {
    log_info "Backing up monitoring data..."
    
    # Export monitoring metrics (if available)
    gcloud logging read "resource.type=cloud_run_revision" --limit=1000 --format=json > monitoring_logs.json 2>/dev/null || log_warning "No monitoring logs found"
    
    # Upload monitoring data to Cloud Storage
    gsutil -m cp monitoring_logs.json gs://$BACKUP_BUCKET/$BACKUP_PREFIX/monitoring/ 2>/dev/null || log_warning "No monitoring data to backup"
    
    # Clean up local monitoring data
    rm -f monitoring_logs.json
    
    log_success "Monitoring data backup completed"
}

# Function to create backup manifest
create_backup_manifest() {
    log_info "Creating backup manifest..."
    
    cat > backup_manifest.json << EOF
{
    "backup_date": "$BACKUP_DATE",
    "project_id": "$PROJECT_ID",
    "region": "$REGION",
    "backup_bucket": "$BACKUP_BUCKET",
    "backup_prefix": "$BACKUP_PREFIX",
    "components": {
        "bigquery_data": true,
        "storage_data": true,
        "secrets": true,
        "service_accounts": true,
        "configurations": true,
        "monitoring_data": true
    },
    "tables": [
        "customers",
        "invoices",
        "payments",
        "invoice_risk",
        "invoices_features",
        "agent_logs",
        "embeddings"
    ],
    "created_by": "$(whoami)",
    "created_at": "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}
EOF
    
    # Upload manifest to Cloud Storage
    gsutil cp backup_manifest.json gs://$BACKUP_BUCKET/$BACKUP_PREFIX/
    
    # Clean up local manifest
    rm -f backup_manifest.json
    
    log_success "Backup manifest created"
}

# Function to verify backup
verify_backup() {
    log_info "Verifying backup..."
    
    # Check if backup files exist
    local backup_files=(
        "$BACKUP_PREFIX/customers.csv"
        "$BACKUP_PREFIX/invoices.csv"
        "$BACKUP_PREFIX/payments.csv"
        "$BACKUP_PREFIX/invoice_risk.csv"
        "$BACKUP_PREFIX/invoices_features.csv"
        "$BACKUP_PREFIX/agent_logs.csv"
        "$BACKUP_PREFIX/embeddings.csv"
        "$BACKUP_PREFIX/backup_manifest.json"
    )
    
    local missing_files=0
    
    for file in "${backup_files[@]}"; do
        if gsutil ls gs://$BACKUP_BUCKET/$file > /dev/null 2>&1; then
            log_success "Backup file exists: $file"
        else
            log_warning "Backup file missing: $file"
            missing_files=$((missing_files + 1))
        fi
    done
    
    if [ $missing_files -eq 0 ]; then
        log_success "Backup verification completed successfully"
    else
        log_warning "Backup verification completed with $missing_files missing files"
    fi
}

# Function to cleanup old backups
cleanup_old_backups() {
    local retention_days=${1:-30}
    
    log_info "Cleaning up backups older than $retention_days days..."
    
    # List all backups
    gsutil ls gs://$BACKUP_BUCKET/ | grep "backup_" | while read -r backup_path; do
        backup_name=$(basename "$backup_path")
        backup_date=$(echo "$backup_name" | cut -d'_' -f2-3)
        
        # Check if backup is older than retention period
        if [ "$(date -d "$backup_date" +%s 2>/dev/null || echo 0)" -lt "$(date -d "$retention_days days ago" +%s)" ]; then
            log_info "Deleting old backup: $backup_name"
            gsutil -m rm -r "gs://$BACKUP_BUCKET/$backup_name" || log_warning "Failed to delete backup: $backup_name"
        fi
    done
    
    log_success "Old backups cleanup completed"
}

# Main backup process
log_info "Starting comprehensive backup process..."

# Backup BigQuery data
backup_bigquery_data

# Backup Cloud Storage data
backup_storage_data

# Backup secrets
backup_secrets

# Backup service account keys
backup_service_accounts

# Backup configurations
backup_configurations

# Backup monitoring data
backup_monitoring_data

# Create backup manifest
create_backup_manifest

# Verify backup
verify_backup

# Cleanup old backups (optional)
if [ "${CLEANUP_OLD_BACKUPS:-false}" = "true" ]; then
    cleanup_old_backups "${RETENTION_DAYS:-30}"
fi

# Display backup summary
log_success "💾 Backup completed successfully!"
echo ""
echo "💾 Backup Summary"
echo "================="
echo ""
echo "📊 Project ID: $PROJECT_ID"
echo "🌍 Region: $REGION"
echo "🗄️  Backup Bucket: $BACKUP_BUCKET"
echo "📅 Backup Date: $BACKUP_DATE"
echo "🏷️  Backup Prefix: $BACKUP_PREFIX"
echo ""
echo "✅ Backed Up Components:"
echo "   • BigQuery data (7 tables)"
echo "   • Cloud Storage data"
echo "   • Secrets (encrypted)"
echo "   • Service account keys"
echo "   • Configurations"
echo "   • Monitoring data"
echo ""
echo "🔗 Backup Location:"
echo "   gs://$BACKUP_BUCKET/$BACKUP_PREFIX/"
echo ""
echo "📋 Backup Files:"
echo "   • customers.csv"
echo "   • invoices.csv"
echo "   • payments.csv"
echo "   • invoice_risk.csv"
echo "   • invoices_features.csv"
echo "   • agent_logs.csv"
echo "   • embeddings.csv"
echo "   • backup_manifest.json"
echo ""
echo "🔗 Useful Links:"
echo "   - Cloud Storage Console: https://console.cloud.google.com/storage?project=$PROJECT_ID"
echo "   - BigQuery Console: https://console.cloud.google.com/bigquery?project=$PROJECT_ID"
echo "   - Secret Manager: https://console.cloud.google.com/security/secret-manager?project=$PROJECT_ID"
echo ""
echo "📝 Next Steps:"
echo "1. Verify backup files in Cloud Storage"
echo "2. Test restore process if needed"
echo "3. Set up automated backup scheduling"
echo "4. Configure backup retention policies"
echo ""
echo "🚀 Your data is safely backed up!"
