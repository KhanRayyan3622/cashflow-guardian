# Cashflow Guardian - Complete Deployment Guide

## 🚀 **PRODUCTION-READY GOOGLE CLOUD DEPLOYMENT**

This guide provides complete instructions for deploying Cashflow Guardian to Google Cloud Platform using both Terraform and gcloud CLI approaches.

---

## 📋 **PREREQUISITES**

### **1. Google Cloud Setup**
```bash
# Install Google Cloud CLI
curl https://sdk.cloud.google.com | bash
exec -l $SHELL

# Authenticate
gcloud auth login
gcloud auth application-default login

# Set project
export PROJECT_ID="your-gcp-project-id"
gcloud config set project $PROJECT_ID
```

### **2. Required Tools**
```bash
# Install Terraform
curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo apt-key add -
sudo apt-add-repository "deb [arch=amd64] https://apt.releases.hashicorp.com $(lsb_release -cs) main"
sudo apt-get update && sudo apt-get install terraform

# Install Docker
sudo apt-get update
sudo apt-get install docker.io
sudo usermod -aG docker $USER

# Install Node.js (for frontend)
curl -fsSL https://deb.nodesource.com/setup_18.x | sudo -E bash -
sudo apt-get install -y nodejs
```

### **3. Environment Variables**
```bash
# Set required environment variables
export PROJECT_ID="your-gcp-project-id"
export REGION="us-central1"
export ZONE="us-central1-a"
export ENVIRONMENT="production"
```

---

## 🏗️ **DEPLOYMENT OPTIONS**

### **Option 1: Terraform Deployment (Recommended)**

#### **Step 1: Initialize Terraform**
```bash
cd infrastructure/terraform
terraform init
```

#### **Step 2: Configure Variables**
```bash
# Copy and edit variables
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars
```

#### **Step 3: Plan Deployment**
```bash
terraform plan
```

#### **Step 4: Deploy Infrastructure**
```bash
terraform apply
```

#### **Step 5: Get Outputs**
```bash
terraform output
```

### **Option 2: gcloud CLI Deployment**

#### **Step 1: Run Deployment Script**
```bash
cd infrastructure/gcloud
chmod +x deploy.sh
./deploy.sh
```

#### **Step 2: Verify Deployment**
```bash
# Check Cloud Run services
gcloud run services list

# Check BigQuery dataset
bq ls

# Check Cloud Storage bucket
gsutil ls
```

---

## 🔧 **SERVICE ACCOUNT SETUP**

### **Automated Setup**
```bash
cd infrastructure/scripts
chmod +x setup-service-accounts.sh
./setup-service-accounts.sh
```

### **Manual Setup**
```bash
# Create service accounts
gcloud iam service-accounts create cashflow-guardian-api \
    --display-name="Cashflow Guardian API Service Account"

gcloud iam service-accounts create cashflow-guardian-connector \
    --display-name="Cashflow Guardian Connector Service Account"

gcloud iam service-accounts create cashflow-guardian-ai \
    --display-name="Cashflow Guardian AI Service Account"

# Grant IAM roles
gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/bigquery.admin"
```

---

## 📊 **DATA SEEDING**

### **Load Sample Data**
```bash
cd infrastructure/scripts
chmod +x seed-data.sh
./seed-data.sh
```

### **Verify Data**
```bash
# Check data in BigQuery
bq query "SELECT COUNT(*) FROM \`$PROJECT_ID.cashflow_guardian.customers\`"
bq query "SELECT COUNT(*) FROM \`$PROJECT_ID.cashflow_guardian.invoices\`"
bq query "SELECT COUNT(*) FROM \`$PROJECT_ID.cashflow_guardian.payments\`"
```

---

## 🚀 **APPLICATION DEPLOYMENT**

### **1. Backend (FastAPI) Deployment**

#### **Build and Deploy**
```bash
# Build Docker image
cd backend
gcloud builds submit --tag gcr.io/$PROJECT_ID/cashflow-guardian-api:latest .

# Deploy to Cloud Run
gcloud run deploy cashflow-guardian-api \
    --image gcr.io/$PROJECT_ID/cashflow-guardian-api:latest \
    --platform managed \
    --region $REGION \
    --service-account cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com \
    --allow-unauthenticated \
    --memory 4Gi \
    --cpu 2 \
    --min-instances 1 \
    --max-instances 10
```

#### **Environment Variables**
```bash
# Set environment variables
gcloud run services update cashflow-guardian-api \
    --region $REGION \
    --set-env-vars "GOOGLE_CLOUD_PROJECT=$PROJECT_ID,BIGQUERY_DATASET=cashflow_guardian,VERTEX_AI_LOCATION=$REGION"
```

### **2. Frontend (React) Deployment**

#### **Build and Deploy**
```bash
# Build Docker image
cd frontend
gcloud builds submit --tag gcr.io/$PROJECT_ID/cashflow-guardian-frontend:latest .

# Deploy to Cloud Run
gcloud run deploy cashflow-guardian-frontend \
    --image gcr.io/$PROJECT_ID/cashflow-guardian-frontend:latest \
    --platform managed \
    --region $REGION \
    --allow-unauthenticated \
    --memory 1Gi \
    --cpu 1 \
    --min-instances 1 \
    --max-instances 5
```

### **3. Cloud Functions Deployment**

#### **Collection Workflow Function**
```bash
# Deploy function
gcloud functions deploy collection-workflow \
    --runtime python39 \
    --trigger-http \
    --allow-unauthenticated \
    --source functions/collection_workflow \
    --entry-point collection_workflow \
    --region $REGION \
    --memory 1Gi \
    --timeout 540s
```

---

## 🔐 **SECURITY CONFIGURATION**

### **1. Secret Manager Setup**
```bash
# Create secrets
echo "your-sendgrid-api-key" | gcloud secrets create sendgrid-api-key --data-file=-
echo "your-slack-webhook-url" | gcloud secrets create slack-webhook-url --data-file=-
echo "your-jwt-secret-key" | gcloud secrets create jwt-secret --data-file=-
```

### **2. IAM Permissions**
```bash
# Grant secret access
gcloud secrets add-iam-policy-binding sendgrid-api-key \
    --member="serviceAccount:cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/secretmanager.secretAccessor"
```

### **3. Network Security**
```bash
# Create VPC connector
gcloud compute networks vpc-access connectors create cashflow-guardian-connector \
    --region $REGION \
    --range 10.8.0.0/28 \
    --network default
```

---

## 📈 **MONITORING SETUP**

### **1. Cloud Monitoring**
```bash
# Create alert policy
gcloud alpha monitoring policies create \
    --policy-from-file=monitoring-policy.json
```

### **2. Logging Configuration**
```bash
# Enable structured logging
gcloud logging sinks create cashflow-guardian-logs \
    bigquery.googleapis.com/projects/$PROJECT_ID/datasets/cashflow_guardian_logs
```

### **3. Performance Monitoring**
```bash
# Set up custom metrics
gcloud monitoring metrics-descriptors create \
    --config-from-file=metrics-descriptor.json
```

---

## 🔄 **AUTOMATION SETUP**

### **1. Cloud Scheduler**
```bash
# Create scheduled job
gcloud scheduler jobs create http daily-collection-workflow \
    --schedule="0 9 * * *" \
    --uri="https://$REGION-$PROJECT_ID.cloudfunctions.net/collection-workflow" \
    --http-method=POST \
    --time-zone="America/New_York"
```

### **2. Pub/Sub Topics**
```bash
# Create topics
gcloud pubsub topics create collection-events
gcloud pubsub topics create document-processing
gcloud pubsub topics create ml-predictions
```

---

## 🧪 **TESTING DEPLOYMENT**

### **1. Health Checks**
```bash
# Test API health
curl https://cashflow-guardian-api-$REGION-$PROJECT_ID.a.run.app/health

# Test frontend
curl https://cashflow-guardian-frontend-$REGION-$PROJECT_ID.a.run.app/
```

### **2. API Testing**
```bash
# Test endpoints
curl -X GET "https://cashflow-guardian-api-$REGION-$PROJECT_ID.a.run.app/api/v1/invoices"
curl -X POST "https://cashflow-guardian-api-$REGION-$PROJECT_ID.a.run.app/api/v1/agent/query" \
    -H "Content-Type: application/json" \
    -d '{"query": "Which invoices are at risk?"}'
```

### **3. Data Verification**
```bash
# Check BigQuery data
bq query "SELECT * FROM \`$PROJECT_ID.cashflow_guardian.invoices\` LIMIT 5"
bq query "SELECT * FROM \`$PROJECT_ID.cashflow_guardian.invoice_risk\` LIMIT 5"
```

---

## 🔧 **CONFIGURATION**

### **1. Environment Variables**
```bash
# Backend environment variables
export GOOGLE_CLOUD_PROJECT=$PROJECT_ID
export BIGQUERY_DATASET=cashflow_guardian
export VERTEX_AI_LOCATION=$REGION
export DOCUMENT_AI_LOCATION=us
export CLOUD_STORAGE_BUCKET=$PROJECT_ID-cashflow-guardian-documents
export ENVIRONMENT=production
export LOG_LEVEL=INFO
```

### **2. Service Account Keys**
```bash
# Generate service account keys
gcloud iam service-accounts keys create keys/api-key.json \
    --iam-account=cashflow-guardian-api@$PROJECT_ID.iam.gserviceaccount.com

# Set environment variable
export GOOGLE_APPLICATION_CREDENTIALS=keys/api-key.json
```

### **3. Database Configuration**
```bash
# BigQuery dataset configuration
bq mk --dataset --location=US $PROJECT_ID:cashflow_guardian

# Create tables
bq mk --table $PROJECT_ID:cashflow_guardian.customers customer_id:STRING,name:STRING,primary_contact_email:STRING,terms_days:INTEGER,created_ts:TIMESTAMP
```

---

## 📊 **MONITORING & OBSERVABILITY**

### **1. Cloud Monitoring Dashboard**
- **URL**: https://console.cloud.google.com/monitoring
- **Metrics**: CPU, Memory, Request Count, Error Rate
- **Alerts**: High error rate, high latency, resource usage

### **2. Cloud Logging**
- **URL**: https://console.cloud.google.com/logs
- **Logs**: Application logs, access logs, error logs
- **Filters**: By service, severity, time range

### **3. BigQuery Analytics**
- **URL**: https://console.cloud.google.com/bigquery
- **Queries**: Data analysis, performance metrics
- **Dashboards**: Business intelligence reports

---

## 🔒 **SECURITY CHECKLIST**

### **✅ Authentication & Authorization**
- [ ] Service accounts configured with least privilege
- [ ] JWT tokens properly configured
- [ ] API endpoints protected with authentication
- [ ] CORS configured for allowed origins

### **✅ Data Security**
- [ ] Encryption at rest enabled
- [ ] Encryption in transit enabled
- [ ] PII data properly masked
- [ ] Audit logging enabled

### **✅ Network Security**
- [ ] VPC connector configured
- [ ] Firewall rules properly set
- [ ] DDoS protection enabled
- [ ] SSL/TLS certificates configured

### **✅ Compliance**
- [ ] GDPR compliance measures
- [ ] SOX compliance for financial data
- [ ] PCI DSS compliance for payments
- [ ] Data retention policies configured

---

## 🚀 **PRODUCTION READINESS**

### **✅ Performance**
- [ ] Auto-scaling configured
- [ ] Load balancing enabled
- [ ] CDN configured for static assets
- [ ] Database query optimization

### **✅ Reliability**
- [ ] Health checks configured
- [ ] Circuit breakers implemented
- [ ] Retry logic for external services
- [ ] Graceful degradation

### **✅ Monitoring**
- [ ] Application metrics collected
- [ ] Business metrics tracked
- [ ] Alerting configured
- [ ] Log aggregation set up

### **✅ Backup & Recovery**
- [ ] Automated backups configured
- [ ] Disaster recovery plan
- [ ] Data replication enabled
- [ ] Recovery time objectives defined

---

## 📞 **SUPPORT & TROUBLESHOOTING**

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

---

## 🎯 **NEXT STEPS**

### **1. Fivetran Connector Setup**
1. Use the generated service account key (`keys/connector-key.json`)
2. Configure the Fivetran connector with the provided code
3. Test data ingestion from your data sources

### **2. AI Model Training**
1. Use the seeded data to train BigQuery ML models
2. Configure Vertex AI for advanced ML operations
3. Set up Document AI for invoice processing

### **3. Production Monitoring**
1. Set up comprehensive monitoring dashboards
2. Configure alerting for critical metrics
3. Implement automated incident response

### **4. Security Hardening**
1. Implement additional security measures
2. Set up compliance monitoring
3. Conduct security audits

---

## 🏆 **DEPLOYMENT SUCCESS**

Your Cashflow Guardian platform is now deployed and ready for production use! 

**Key URLs:**
- **Frontend**: https://cashflow-guardian-frontend-$REGION-$PROJECT_ID.a.run.app
- **API**: https://cashflow-guardian-api-$REGION-$PROJECT_ID.a.run.app
- **BigQuery**: https://console.cloud.google.com/bigquery?project=$PROJECT_ID
- **Monitoring**: https://console.cloud.google.com/monitoring?project=$PROJECT_ID

**Next Steps:**
1. Configure your Fivetran connector
2. Set up external service integrations
3. Train your ML models
4. Configure monitoring and alerting
5. Test end-to-end workflows

**🚀 Your production-ready AI financial intelligence platform is live!**
