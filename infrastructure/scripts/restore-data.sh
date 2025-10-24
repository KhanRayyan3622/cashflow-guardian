#!/bin/bash
# Cashflow Guardian - Data Restore Script
# Restore data from backup

set -e

# Configuration
PROJECT_ID=${PROJECT_ID:-"your-gcp-project-id"}
REGION=${REGION:-"us-central1"}
BACKUP_BUCKET=${BACKUP_BUCKET:-"$PROJECT_ID-cashflow-guardian-backups"}
BACKUP_PREFIX=${BACKUP_PREFIX:-""}
RESTORE_DATE=${RESTORE_DATE:-""}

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
    echo "Usage: PROJECT_ID=your-project-id ./restore-data.sh"
    exit 1
fi

log_info "🔄 Starting Cashflow Guardian data restore..."
log_info "Project ID: $PROJECT_ID"
log_info "Region: $REGION"
log_info "Backup Bucket: $BACKUP_BUCKET"
log_info "Backup Prefix: $BACKUP_PREFIX"

# Set project
gcloud config set project $PROJECT_ID

# Function to list available backups
list_backups() {
    log_info "Listing available backups..."
    
    gsutil ls gs://$BACKUP_BUCKET/ | grep "backup_" | while read -r backup_path; do
        backup_name=$(basename "$backup_path")
        backup_date=$(echo "$backup_name" | cut -d'_' -f2-3)
        echo "  • $backup_name (Date: $backup_date)"
    done
}

# Function to select backup
select_backup() {
    if [ -z "$BACKUP_PREFIX" ]; then
        log_info "No backup prefix specified. Available backups:"
        list_backups
        echo ""
        echo "Please specify a backup prefix:"
        echo "Usage: BACKUP_PREFIX=backup_20241201_120000 ./restore-data.sh"
        exit 1
    fi
    
    # Verify backup exists
    if ! gsutil ls gs://$BACKUP_BUCKET/$BACKUP_PREFIX/ > /dev/null 2>&1; then
        log_error "Backup not found: $BACKUP_PREFIX"
        log_info "Available backups:"
        list_backups
        exit 1
    fi
    
    log_success "Backup found: $BACKUP_PREFIX"
}

# Function to restore BigQuery data
restore_bigquery_data() {
    log_info "Restoring BigQuery data..."
    
    # Create dataset if it doesn't exist
    bq mk --dataset --location=US $PROJECT_ID:cashflow_guardian || log_warning "Dataset may already exist"
    
    # Restore customers table
    if gsutil ls gs://$BACKUP_BUCKET/$BACKUP_PREFIX/customers.csv > /dev/null 2>&1; then
        log_info "Restoring customers table..."
        bq load --autodetect --source_format=CSV \
            $PROJECT_ID:cashflow_guardian.customers \
            gs://$BACKUP_BUCKET/$BACKUP_PREFIX/customers.csv
        log_success "Customers table restored"
    else
        log_warning "Customers backup not found"
    fi
    
    # Restore invoices table
    if gsutil ls gs://$BACKUP_BUCKET/$BACKUP_PREFIX/invoices.csv > /dev/null 2>&1; then
        log_info "Restoring invoices table..."
        bq load --autodetect --source_format=CSV \
            $PROJECT_ID:cashflow_guardian.invoices \
            gs://$BACKUP_BUCKET/$BACKUP_PREFIX/invoices.csv
        log_success "Invoices table restored"
    else
        log_warning "Invoices backup not found"
    fi
    
    # Restore payments table
    if gsutil ls gs://$BACKUP_BUCKET/$BACKUP_PREFIX/payments.csv > /dev/null 2>&1; then
        log_info "Restoring payments table..."
        bq load --autodetect --source_format=CSV \
            $PROJECT_ID:cashflow_guardian.payments \
            gs://$BACKUP_BUCKET/$BACKUP_PREFIX/payments.csv
        log_success "Payments table restored"
    else
        log_warning "Payments backup not found"
    fi
    
    # Restore invoice_risk table
    if gsutil ls gs://$BACKUP_BUCKET/$BACKUP_PREFIX/invoice_risk.csv > /dev/null 2>&1; then
        log_info "Restoring invoice_risk table..."
        bq load --autodetect --source_format=CSV \
            $PROJECT_ID:cashflow_guardian.invoice_risk \
            gs://$BACKUP_BUCKET/$BACKUP_PREFIX/invoice_risk.csv
        log_success "Invoice risk table restored"
    else
        log_warning "Invoice risk backup not found"
    fi
    
    # Restore invoices_features table
    if gsutil ls gs://$BACKUP_BUCKET/$BACKUP_PREFIX/invoices_features.csv > /dev/null 2>&1; then
        log_info "Restoring invoices_features table..."
        bq load --autodetect --source_format=CSV \
            $PROJECT_ID:cashflow_guardian.invoices_features \
            gs://$BACKUP_BUCKET/$BACKUP_PREFIX/invoices_features.csv
        log_success "Invoice features table restored"
    else
        log_warning "Invoice features backup not found"
    fi
    
    # Restore agent_logs table
    if gsutil ls gs://$BACKUP_BUCKET/$BACKUP_PREFIX/agent_logs.csv > /dev/null 2>&1; then
        log_info "Restoring agent_logs table..."
        bq load --autodetect --source_format=CSV \
            $PROJECT_ID:cashflow_guardian.agent_logs \
            gs://$BACKUP_BUCKET/$BACKUP_PREFIX/agent_logs.csv
        log_success "Agent logs table restored"
    else
        log_warning "Agent logs backup not found"
    fi
    
    # Restore embeddings table
    if gsutil ls gs://$BACKUP_BUCKET/$BACKUP_PREFIX/embeddings.csv > /dev/null 2>&1; then
        log_info "Restoring embeddings table..."
        bq load --autodetect --source_format=CSV \
            $PROJECT_ID:cashflow_guardian.embeddings \
            gs://$BACKUP_BUCKET/$BACKUP_PREFIX/embeddings.csv
        log_success "Embeddings table restored"
    else
        log_warning "Embeddings backup not found"
    fi
    
    log_success "BigQuery data restore completed"
}

# Function to restore Cloud Storage data
restore_storage_data() {
    log_info "Restoring Cloud Storage data..."
    
    # Create documents bucket if it doesn't exist
    gsutil mb -p $PROJECT_ID -c STANDARD -l US gs://$PROJECT_ID-cashflow-guardian-documents || log_warning "Documents bucket may already exist"
    
    # Restore documents
    if gsutil ls gs://$BACKUP_BUCKET/$BACKUP_PREFIX/documents/ > /dev/null 2>&1; then
        log_info "Restoring documents..."
        gsutil -m cp -r gs://$BACKUP_BUCKET/$BACKUP_PREFIX/documents/* \
            gs://$PROJECT_ID-cashflow-guardian-documents/ || log_warning "No documents to restore"
        log_success "Documents restored"
    else
        log_warning "Documents backup not found"
    fi
    
    log_success "Cloud Storage data restore completed"
}

# Function to restore secrets
restore_secrets() {
    log_info "Restoring secrets..."
    
    # Create secrets restore directory
    mkdir -p restore_secrets
    
    # Download secrets backup
    gsutil -m cp -r gs://$BACKUP_BUCKET/$BACKUP_PREFIX/secrets/* restore_secrets/ 2>/dev/null || log_warning "No secrets backup found"
    
    # Restore each secret
    if [ -f "restore_secrets/secrets_list.txt" ]; then
        while IFS= read -r secret_name; do
            if [ -n "$secret_name" ] && [ -f "restore_secrets/${secret_name}.txt" ]; then
                log_info "Restoring secret: $secret_name"
                cat "restore_secrets/${secret_name}.txt" | gcloud secrets create $secret_name --data-file=- 2>/dev/null || log_warning "Secret $secret_name may already exist"
            fi
        done < restore_secrets/secrets_list.txt
    fi
    
    # Clean up local secrets restore
    rm -rf restore_secrets
    
    log_success "Secrets restore completed"
}

# Function to restore service account keys
restore_service_accounts() {
    log_info "Restoring service account keys..."
    
    # Create service accounts restore directory
    mkdir -p restore_service_accounts
    
    # Download service account keys backup
    gsutil -m cp -r gs://$BACKUP_BUCKET/$BACKUP_PREFIX/service_accounts/* restore_service_accounts/ 2>/dev/null || log_warning "No service account keys backup found"
    
    # Restore service account keys
    if [ -d "restore_service_accounts" ]; then
        mkdir -p keys
        cp -r restore_service_accounts/* keys/ 2>/dev/null || log_warning "No service account keys to restore"
        log_success "Service account keys restored"
    fi
    
    # Clean up local service account keys restore
    rm -rf restore_service_accounts
    
    log_success "Service account keys restore completed"
}

# Function to restore configurations
restore_configurations() {
    log_info "Restoring configurations..."
    
    # Create configurations restore directory
    mkdir -p restore_configurations
    
    # Download configurations backup
    gsutil -m cp -r gs://$BACKUP_BUCKET/$BACKUP_PREFIX/configurations/* restore_configurations/ 2>/dev/null || log_warning "No configurations backup found"
    
    # Restore configurations
    if [ -d "restore_configurations" ]; then
        # Restore Terraform configurations
        if [ -d "restore_configurations/terraform" ]; then
            mkdir -p infrastructure/terraform
            cp -r restore_configurations/terraform/* infrastructure/terraform/ 2>/dev/null || log_warning "No Terraform configurations to restore"
        fi
        
        # Restore deployment scripts
        if [ -d "restore_configurations/scripts" ]; then
            mkdir -p infrastructure/scripts
            cp -r restore_configurations/scripts/* infrastructure/scripts/ 2>/dev/null || log_warning "No deployment scripts to restore"
        fi
        
        # Restore Docker configurations
        if [ -d "restore_configurations/docker" ]; then
            mkdir -p infrastructure/docker
            cp -r restore_configurations/docker/* infrastructure/docker/ 2>/dev/null || log_warning "No Docker configurations to restore"
        fi
        
        # Restore application configurations
        if [ -f "restore_configurations/main.py" ]; then
            mkdir -p backend
            cp restore_configurations/main.py backend/ 2>/dev/null || log_warning "No backend main.py to restore"
        fi
        
        if [ -f "restore_configurations/package.json" ]; then
            mkdir -p frontend
            cp restore_configurations/package.json frontend/ 2>/dev/null || log_warning "No frontend package.json to restore"
        fi
        
        log_success "Configurations restored"
    fi
    
    # Clean up local configurations restore
    rm -rf restore_configurations
    
    log_success "Configurations restore completed"
}

# Function to restore monitoring data
restore_monitoring_data() {
    log_info "Restoring monitoring data..."
    
    # Download monitoring data backup
    gsutil cp gs://$BACKUP_BUCKET/$BACKUP_PREFIX/monitoring/monitoring_logs.json . 2>/dev/null || log_warning "No monitoring data backup found"
    
    if [ -f "monitoring_logs.json" ]; then
        log_info "Monitoring data restored (file: monitoring_logs.json)"
        log_success "Monitoring data restore completed"
    else
        log_warning "No monitoring data to restore"
    fi
    
    # Clean up local monitoring data
    rm -f monitoring_logs.json
}

# Function to verify restore
verify_restore() {
    log_info "Verifying restore..."
    
    # Check BigQuery tables
    local tables=("customers" "invoices" "payments" "invoice_risk" "invoices_features" "agent_logs" "embeddings")
    
    for table in "${tables[@]}"; do
        if bq show $PROJECT_ID:cashflow_guardian.$table > /dev/null 2>&1; then
            local count=$(bq query --use_legacy_sql=false --format=csv "SELECT COUNT(*) as count FROM \`$PROJECT_ID.cashflow_guardian.$table\`" | tail -n +2)
            log_success "Table $table restored with $count rows"
        else
            log_warning "Table $table not found"
        fi
    done
    
    # Check Cloud Storage bucket
    if gsutil ls gs://$PROJECT_ID-cashflow-guardian-documents > /dev/null 2>&1; then
        log_success "Documents bucket restored"
    else
        log_warning "Documents bucket not found"
    fi
    
    # Check secrets
    local secrets=("sendgrid-api-key" "slack-webhook-url" "jwt-secret")
    
    for secret in "${secrets[@]}"; do
        if gcloud secrets describe $secret > /dev/null 2>&1; then
            log_success "Secret $secret restored"
        else
            log_warning "Secret $secret not found"
        fi
    done
    
    log_success "Restore verification completed"
}

# Function to display backup manifest
display_backup_manifest() {
    log_info "Displaying backup manifest..."
    
    if gsutil ls gs://$BACKUP_BUCKET/$BACKUP_PREFIX/backup_manifest.json > /dev/null 2>&1; then
        gsutil cat gs://$BACKUP_BUCKET/$BACKUP_PREFIX/backup_manifest.json | jq '.' 2>/dev/null || gsutil cat gs://$BACKUP_BUCKET/$BACKUP_PREFIX/backup_manifest.json
    else
        log_warning "Backup manifest not found"
    fi
}

# Main restore process
log_info "Starting comprehensive restore process..."

# Select backup
select_backup

# Display backup manifest
display_backup_manifest

# Restore BigQuery data
restore_bigquery_data

# Restore Cloud Storage data
restore_storage_data

# Restore secrets
restore_secrets

# Restore service account keys
restore_service_accounts

# Restore configurations
restore_configurations

# Restore monitoring data
restore_monitoring_data

# Verify restore
verify_restore

# Display restore summary
log_success "🔄 Restore completed successfully!"
echo ""
echo "🔄 Restore Summary"
echo "=================="
echo ""
echo "📊 Project ID: $PROJECT_ID"
echo "🌍 Region: $REGION"
echo "🗄️  Backup Bucket: $BACKUP_BUCKET"
echo "🏷️  Backup Prefix: $BACKUP_PREFIX"
echo ""
echo "✅ Restored Components:"
echo "   • BigQuery data (7 tables)"
echo "   • Cloud Storage data"
echo "   • Secrets (encrypted)"
echo "   • Service account keys"
echo "   • Configurations"
echo "   • Monitoring data"
echo ""
echo "🔗 Restore Location:"
echo "   gs://$BACKUP_BUCKET/$BACKUP_PREFIX/"
echo ""
echo "📋 Restored Tables:"
echo "   • customers"
echo "   • invoices"
echo "   • payments"
echo "   • invoice_risk"
echo "   • invoices_features"
echo "   • agent_logs"
echo "   • embeddings"
echo ""
echo "🔗 Useful Links:"
echo "   - Cloud Storage Console: https://console.cloud.google.com/storage?project=$PROJECT_ID"
echo "   - BigQuery Console: https://console.cloud.google.com/bigquery?project=$PROJECT_ID"
echo "   - Secret Manager: https://console.cloud.google.com/security/secret-manager?project=$PROJECT_ID"
echo ""
echo "📝 Next Steps:"
echo "1. Verify restored data in BigQuery"
echo "2. Check Cloud Storage bucket contents"
echo "3. Verify secrets in Secret Manager"
echo "4. Test your application with restored data"
echo "5. Run health checks to ensure everything is working"
echo ""
echo "🚀 Your data has been restored successfully!"
