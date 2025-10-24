# Cashflow Guardian - Infrastructure Scripts

This directory contains all the infrastructure deployment and management scripts for the Cashflow Guardian platform.

## 📁 **Script Overview**

### **Deployment Scripts**
- `deploy.sh` - Complete Google Cloud deployment using gcloud CLI
- `quick-deploy.sh` - Quick deployment for development and testing
- `setup-service-accounts.sh` - Service account creation and IAM configuration
- `seed-data.sh` - Load sample data into BigQuery

### **Management Scripts**
- `health-check.sh` - Comprehensive health check for all services
- `monitor-logs.sh` - Real-time log monitoring and analysis
- `update-secrets.sh` - Update secrets in Google Secret Manager
- `backup-data.sh` - Complete data backup to Cloud Storage
- `restore-data.sh` - Restore data from backup
- `cleanup.sh` - Remove all deployed resources

## 🚀 **Quick Start**

### **1. Prerequisites**
```bash
# Set environment variables
export PROJECT_ID="your-gcp-project-id"
export REGION="us-central1"
export ENVIRONMENT="production"

# Install required tools
gcloud auth login
gcloud auth application-default login
```

### **2. Quick Deployment**
```bash
# One-command deployment
PROJECT_ID=your-project-id ./quick-deploy.sh
```

### **3. Health Check**
```bash
# Check system health
PROJECT_ID=your-project-id ./health-check.sh
```

## 📋 **Detailed Usage**

### **Deployment Scripts**

#### **Complete Deployment**
```bash
# Full production deployment
PROJECT_ID=your-project-id ./deploy.sh
```

#### **Service Account Setup**
```bash
# Create and configure service accounts
PROJECT_ID=your-project-id ./setup-service-accounts.sh
```

#### **Data Seeding**
```bash
# Load sample data
PROJECT_ID=your-project-id ./seed-data.sh
```

### **Management Scripts**

#### **Health Monitoring**
```bash
# Check all services
PROJECT_ID=your-project-id ./health-check.sh

# Check specific service
PROJECT_ID=your-project-id ./health-check.sh api
```

#### **Log Monitoring**
```bash
# Monitor all logs
PROJECT_ID=your-project-id ./monitor-logs.sh all

# Monitor error logs
PROJECT_ID=your-project-id ./monitor-logs.sh errors

# Follow logs in real-time
FOLLOW=true PROJECT_ID=your-project-id ./monitor-logs.sh all
```

#### **Secret Management**
```bash
# Update secrets
SENDGRID_API_KEY=your-key \
SLACK_WEBHOOK_URL=your-webhook \
JWT_SECRET=your-secret \
PROJECT_ID=your-project-id ./update-secrets.sh
```

#### **Data Backup**
```bash
# Backup all data
PROJECT_ID=your-project-id ./backup-data.sh

# Backup with cleanup
CLEANUP_OLD_BACKUPS=true \
RETENTION_DAYS=30 \
PROJECT_ID=your-project-id ./backup-data.sh
```

#### **Data Restore**
```bash
# List available backups
PROJECT_ID=your-project-id ./restore-data.sh

# Restore from specific backup
BACKUP_PREFIX=backup_20241201_120000 \
PROJECT_ID=your-project-id ./restore-data.sh
```

#### **Cleanup**
```bash
# Remove all resources (use with caution!)
CONFIRM=true PROJECT_ID=your-project-id ./cleanup.sh
```

## 🔧 **Configuration**

### **Environment Variables**
```bash
# Required
export PROJECT_ID="your-gcp-project-id"

# Optional
export REGION="us-central1"
export ZONE="us-central1-a"
export ENVIRONMENT="production"
export LOG_LIMIT="50"
export FOLLOW="false"
export CLEANUP_OLD_BACKUPS="false"
export RETENTION_DAYS="30"
```

### **Service Account Keys**
After running `setup-service-accounts.sh`, you'll have:
- `keys/api-key.json` - API service account
- `keys/connector-key.json` - Fivetran connector
- `keys/ai-key.json` - AI operations
- `keys/document-ai-key.json` - Document AI

### **Secrets Configuration**
Update secrets using environment variables:
```bash
export SENDGRID_API_KEY="your-sendgrid-key"
export SLACK_WEBHOOK_URL="your-slack-webhook"
export JWT_SECRET="your-jwt-secret"
export ENCRYPTION_KEY="your-encryption-key"
export DATABASE_PASSWORD="your-db-password"
export OPENAI_API_KEY="your-openai-key"
export TWILIO_ACCOUNT_SID="your-twilio-sid"
export TWILIO_AUTH_TOKEN="your-twilio-token"
export WEBHOOK_URL="your-webhook-url"
export OAUTH_CLIENT_ID="your-oauth-client-id"
export OAUTH_CLIENT_SECRET="your-oauth-client-secret"
```

## 📊 **Monitoring & Observability**

### **Health Checks**
The `health-check.sh` script checks:
- Cloud Run services status
- BigQuery dataset and tables
- Cloud Storage bucket
- Service accounts
- Secrets
- API endpoints
- Frontend accessibility

### **Log Monitoring**
The `monitor-logs.sh` script provides:
- Real-time log streaming
- Log filtering by severity
- Service-specific log monitoring
- Log search functionality
- Historical log analysis

### **Backup & Recovery**
The backup system includes:
- BigQuery data export
- Cloud Storage data copy
- Secrets backup (encrypted)
- Service account keys backup
- Configuration backup
- Monitoring data backup

## 🔒 **Security**

### **Service Account Permissions**
- **API Service Account**: BigQuery Admin, Vertex AI User, Document AI User, Secret Manager Accessor, Storage Admin
- **Connector Service Account**: BigQuery Data Editor, Storage Admin
- **AI Service Account**: Vertex AI User, BigQuery Data Editor, Storage Object Viewer
- **Document AI Service Account**: Document AI API User, Storage Object Viewer, BigQuery Data Editor

### **Secret Management**
- All secrets stored in Google Secret Manager
- Encrypted at rest and in transit
- Access controlled via IAM
- Automatic rotation support

### **Network Security**
- VPC connector for private communication
- Firewall rules for access control
- SSL/TLS encryption for all communications
- CORS configuration for web security

## 🚨 **Troubleshooting**

### **Common Issues**

#### **1. Service Account Permissions**
```bash
# Check service account permissions
gcloud projects get-iam-policy $PROJECT_ID

# Grant missing permissions
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/bigquery.admin"
```

#### **2. BigQuery Access Issues**
```bash
# Check dataset permissions
bq show --format=prettyjson $PROJECT_ID:cashflow_guardian

# Grant dataset access
bq update --source_format=CSV $PROJECT_ID:cashflow_guardian
```

#### **3. Cloud Run Deployment Issues**
```bash
# Check service status
gcloud run services describe cashflow-guardian-api --region=$REGION

# View logs
gcloud logging read "resource.type=cloud_run_revision" --limit=50
```

#### **4. Secret Access Issues**
```bash
# Check secret permissions
gcloud secrets get-iam-policy sendgrid-api-key

# Grant secret access
gcloud secrets add-iam-policy-binding sendgrid-api-key \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/secretmanager.secretAccessor"
```

### **Useful Commands**
```bash
# Check deployment status
gcloud run services list --region=$REGION

# View application logs
gcloud logging read "resource.type=cloud_run_revision" --limit=100

# Check BigQuery data
bq query "SELECT COUNT(*) FROM \`$PROJECT_ID.cashflow_guardian.invoices\`"

# Test API endpoints
curl -X GET "https://cashflow-guardian-api-$REGION-$PROJECT_ID.a.run.app/health"
```

## 📈 **Performance Optimization**

### **Auto-scaling Configuration**
- Cloud Run: 1-10 instances
- CPU target: 70%
- Memory target: 80%
- Request timeout: 30 seconds

### **Caching Strategy**
- Redis for session storage
- CDN for static assets
- BigQuery query result caching
- Application-level caching

### **Database Optimization**
- Partitioned tables by date
- Clustered tables by key fields
- Query optimization
- Index management

## 🔄 **CI/CD Integration**

### **GitHub Actions**
```yaml
name: Deploy Cashflow Guardian
on:
  push:
    branches: [main]
jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v2
      - uses: google-github-actions/setup-gcloud@v0
      - run: ./infrastructure/scripts/quick-deploy.sh
```

### **Automated Testing**
```bash
# Run health checks
./infrastructure/scripts/health-check.sh

# Run integration tests
./infrastructure/scripts/seed-data.sh
./infrastructure/scripts/health-check.sh
```

## 📚 **Additional Resources**

### **Documentation**
- [DEPLOYMENT.md](../DEPLOYMENT.md) - Complete deployment guide
- [ARCHITECTURE.md](../../docs/ARCHITECTURE.md) - System architecture
- [README.md](../../README.md) - Project overview

### **Useful Links**
- [Google Cloud Console](https://console.cloud.google.com)
- [BigQuery Console](https://console.cloud.google.com/bigquery)
- [Cloud Run Console](https://console.cloud.google.com/run)
- [Secret Manager](https://console.cloud.google.com/security/secret-manager)
- [IAM Console](https://console.cloud.google.com/iam-admin)

### **Support**
- Check logs: `./monitor-logs.sh errors`
- Run health check: `./health-check.sh`
- Verify deployment: `gcloud run services list`
- Check BigQuery: `bq ls $PROJECT_ID`

## 🎯 **Best Practices**

### **Deployment**
1. Always test in development first
2. Use environment-specific configurations
3. Monitor deployment logs
4. Verify health checks after deployment

### **Security**
1. Rotate service account keys regularly
2. Use least privilege principle
3. Monitor access logs
4. Keep secrets secure

### **Monitoring**
1. Set up alerting for critical metrics
2. Monitor error rates and latency
3. Track business metrics
4. Regular backup verification

### **Maintenance**
1. Regular security updates
2. Performance monitoring
3. Capacity planning
4. Disaster recovery testing

---

**🚀 Your Cashflow Guardian infrastructure is ready for production!**
