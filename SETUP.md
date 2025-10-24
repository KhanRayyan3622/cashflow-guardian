# Cashflow Guardian - Production Setup Guide

## 🚀 **QUICK START (10 minutes)**

### **Prerequisites**
- Google Cloud Project with billing enabled
- Python 3.9+
- Node.js 18+
- Google Cloud CLI (`gcloud`)
- BigQuery CLI (`bq`)
- Docker (optional)

### **1. Clone and Setup**
```bash
git clone https://github.com/KhanRayyan3622/cashflow-guardian
cd cashflow_guardian
pip install -r requirements.txt
cd frontend && npm install && cd ..
```

### **2. Configure Google Cloud**
```bash
export PROJECT_ID="your-gcp-project-id"
export REGION="us-central1"
gcloud config set project $PROJECT_ID
gcloud auth login
gcloud auth application-default login
```

### **3. Deploy Everything (One Command)**
```bash
./infrastructure/scripts/quick-deploy.sh
```

### **4. Access Your Application**
- **Frontend**: https://cashflow-guardian-frontend-$REGION-$PROJECT_ID.a.run.app
- **API**: https://cashflow-guardian-api-$REGION-$PROJECT_ID.a.run.app
- **BigQuery**: https://console.cloud.google.com/bigquery?project=$PROJECT_ID

## 📋 **DETAILED SETUP**

### **Step 1: Google Cloud Setup**

#### **Enable Required APIs**
```bash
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
```

#### **Create Service Accounts**
```bash
# Automated service account setup
./infrastructure/scripts/setup-service-accounts.sh
```

### **Step 2: BigQuery Setup**

#### **Create Dataset and Tables**
```bash
# Automated BigQuery setup
./infrastructure/scripts/seed-data.sh
```

### **Step 3: Fivetran Connector Setup**

#### **Install Fivetran Connector SDK**
```bash
pip install fivetran-connector-sdk
```

#### **Test Connector Locally**
```bash
cd connector
python -c "from connector import CashflowConnector; print('Connector ready')"
```

#### **Deploy to Fivetran**
1. Create new connector in Fivetran dashboard
2. Upload `connector/connector.py`
3. Use service account key: `keys/connector-key.json`
4. Configure with your GCP project details
5. Test connection

### **Step 4: Vertex AI Setup**

#### **Enable Vertex AI**
```bash
gcloud services enable aiplatform.googleapis.com
```

#### **Create Embeddings**
```bash
cd vertex
python embedding_pipeline.py
```

#### **Configure Agent**
1. Go to Vertex AI Console
2. Create new Agent
3. Upload prompts from `vertex/agent_prompts.md`
4. Configure tools (BigQuery, Vector Store, Email)

### **Step 5: Cloud Functions Setup**

#### **Deploy Collection Workflow**
```bash
# Automated Cloud Function deployment
./infrastructure/scripts/quick-deploy.sh
```

#### **Configure Secrets**
```bash
# Update secrets
SENDGRID_API_KEY=your-key \
SLACK_WEBHOOK_URL=your-webhook \
JWT_SECRET=your-secret \
./infrastructure/scripts/update-secrets.sh
```

### **Step 6: React Frontend**

#### **Local Development**
```bash
cd frontend
npm install
npm run dev
```

#### **Production Deployment**
```bash
# Automated frontend deployment
./infrastructure/scripts/quick-deploy.sh
```

## ⚙️ **CONFIGURATION**

### **Environment Variables**
```bash
export PROJECT_ID="your-gcp-project-id"
export REGION="us-central1"
export ZONE="us-central1-a"
export ENVIRONMENT="production"
export BIGQUERY_DATASET="cashflow_guardian"
export VERTEX_AI_LOCATION="us-central1"
export DOCUMENT_AI_LOCATION="us"
export LOG_LEVEL="INFO"
```

### **BigQuery Configuration**
- **Dataset**: `cashflow_guardian`
- **Tables**: `customers`, `invoices`, `payments`, `invoice_risk`, `invoices_features`, `agent_logs`, `embeddings`
- **Partitioning**: By `created_ts` and `ts` fields
- **Clustering**: By `customer_id`, `invoice_id`, `status`

### **Fivetran Configuration**
```json
{
  "source_type": "csv",
  "csv_path": "./samples",
  "destination": "bigquery",
  "project_id": "your-gcp-project-id",
  "dataset": "cashflow_guardian",
  "service_account_key": "keys/connector-key.json"
}
```

## 🧪 **TESTING**

### **Run Health Checks**
```bash
# Comprehensive health check
./infrastructure/scripts/health-check.sh

# Check specific service
./infrastructure/scripts/health-check.sh api
```

### **Test Connector**
```bash
cd connector
python -m pytest tests/ -v
```

### **Test Frontend**
```bash
cd frontend
npm test
```

### **Test API**
```bash
# Test API endpoints
curl https://cashflow-guardian-api-$REGION-$PROJECT_ID.a.run.app/health
curl https://cashflow-guardian-api-$REGION-$PROJECT_ID.a.run.app/api/v1/invoices
```

## 🔧 **TROUBLESHOOTING**

### **Common Issues**

#### **BigQuery Permission Errors**
```bash
# Grant BigQuery permissions
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/bigquery.admin"
```

#### **Vertex AI Not Available**
```bash
# Enable Vertex AI API
gcloud services enable aiplatform.googleapis.com

# Check quotas
gcloud compute project-info describe --project=$PROJECT_ID
```

#### **Cloud Run Deployment Fails**
```bash
# Check service logs
gcloud logging read "resource.type=cloud_run_revision" --limit=50

# Redeploy with verbose output
gcloud run services update cashflow-guardian-api --region=$REGION --verbosity=debug
```

#### **Frontend Won't Start**
```bash
# Check dependencies
cd frontend
npm install

# Check environment variables
echo $PROJECT_ID
```

### **Debug Mode**
```bash
# Enable debug logging
export DEBUG=1
export LOG_LEVEL=DEBUG

# Run with verbose output
./infrastructure/scripts/monitor-logs.sh debug
```

## 🚀 **PRODUCTION DEPLOYMENT**

### **Security Checklist**
- [ ] Enable Cloud Security Command Center
- [ ] Configure VPC and firewall rules
- [ ] Set up Cloud Armor for DDoS protection
- [ ] Enable audit logging
- [ ] Configure backup and disaster recovery
- [ ] Set up monitoring and alerting

### **Monitoring Setup**
- [ ] Enable Cloud Monitoring
- [ ] Set up alerting policies
- [ ] Configure log aggregation
- [ ] Set up performance monitoring
- [ ] Configure business metrics tracking

### **Scaling Configuration**
- [ ] Configure auto-scaling for Cloud Run
- [ ] Set up load balancing
- [ ] Configure CDN for static assets
- [ ] Set up database connection pooling
- [ ] Configure caching strategies

## 📊 **MONITORING & OBSERVABILITY**

### **Health Monitoring**
```bash
# Real-time health check
./infrastructure/scripts/health-check.sh

# Monitor logs
./infrastructure/scripts/monitor-logs.sh all

# Follow logs in real-time
FOLLOW=true ./infrastructure/scripts/monitor-logs.sh all
```

### **Performance Monitoring**
- **Cloud Run Metrics**: CPU, Memory, Request Count, Error Rate
- **BigQuery Metrics**: Query Performance, Storage Usage
- **Vertex AI Metrics**: Model Performance, API Calls
- **Business Metrics**: Cash Flow, Risk Scores, Payment Rates

### **Alerting**
- **High Error Rate**: > 5% error rate
- **High Latency**: > 1000ms response time
- **Resource Usage**: > 80% CPU/Memory
- **Business Alerts**: High-risk invoices, Payment delays

## 🔄 **BACKUP & RECOVERY**

### **Automated Backup**
```bash
# Create backup
./infrastructure/scripts/backup-data.sh

# Backup with cleanup
CLEANUP_OLD_BACKUPS=true RETENTION_DAYS=30 ./infrastructure/scripts/backup-data.sh
```

### **Data Recovery**
```bash
# List available backups
./infrastructure/scripts/restore-data.sh

# Restore from specific backup
BACKUP_PREFIX=backup_20241201_120000 ./infrastructure/scripts/restore-data.sh
```

## 🛠️ **MAINTENANCE**

### **Regular Tasks**
- **Daily**: Monitor health checks and logs
- **Weekly**: Review performance metrics and alerts
- **Monthly**: Update dependencies and security patches
- **Quarterly**: Review and optimize costs

### **Updates**
```bash
# Update dependencies
pip install -r requirements.txt --upgrade
cd frontend && npm update && cd ..

# Redeploy services
./infrastructure/scripts/quick-deploy.sh
```

### **Cleanup**
```bash
# Remove all resources (use with caution!)
CONFIRM=true ./infrastructure/scripts/cleanup.sh
```

## 📚 **SUPPORT**

### **Documentation**
- [Architecture Guide](docs/ARCHITECTURE.md)
- [Deployment Guide](DEPLOYMENT.md)
- [Infrastructure Scripts](infrastructure/scripts/README.md)

### **Community**
- GitHub Issues: Report bugs and feature requests
- Discussions: Ask questions and share ideas
- Wiki: Community-contributed documentation

### **Professional Support**
- Email: support@cashflow-guardian.com
- Slack: #cashflow-guardian
- LinkedIn: Cashflow Guardian Community

## 📄 **LICENSE**

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

---

**🏆 Built for AI Accelerate: Unlocking New Frontiers** 🚀
