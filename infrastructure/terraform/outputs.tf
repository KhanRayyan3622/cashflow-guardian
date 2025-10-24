# Terraform Outputs for Cashflow Guardian

output "project_id" {
  description = "The GCP project ID"
  value       = var.project_id
}

output "region" {
  description = "The GCP region"
  value       = var.region
}

output "zone" {
  description = "The GCP zone"
  value       = var.zone
}

output "environment" {
  description = "Environment name"
  value       = var.environment
}

# BigQuery
output "bigquery_dataset" {
  description = "BigQuery dataset ID"
  value       = google_bigquery_dataset.cashflow_guardian.dataset_id
}

output "bigquery_tables" {
  description = "BigQuery table IDs"
  value = {
    customers    = google_bigquery_table.customers.table_id
    invoices     = google_bigquery_table.invoices.table_id
    payments     = google_bigquery_table.payments.table_id
    invoice_risk = google_bigquery_table.invoice_risk.table_id
  }
}

# Cloud Run
output "cloud_run_service_url" {
  description = "Cloud Run service URL"
  value       = google_cloud_run_v2_service.cashflow_guardian_api.uri
}

output "cloud_run_service_name" {
  description = "Cloud Run service name"
  value       = google_cloud_run_v2_service.cashflow_guardian_api.name
}

# Cloud Storage
output "storage_bucket_name" {
  description = "Cloud Storage bucket name"
  value       = google_storage_bucket.cashflow_guardian_documents.name
}

output "storage_bucket_url" {
  description = "Cloud Storage bucket URL"
  value       = "gs://${google_storage_bucket.cashflow_guardian_documents.name}"
}

# Document AI
output "document_ai_processor_name" {
  description = "Document AI processor name"
  value       = google_document_ai_processor.invoice_processor.name
}

output "document_ai_processor_id" {
  description = "Document AI processor ID"
  value       = google_document_ai_processor.invoice_processor.id
}

# Vertex AI
output "vertex_ai_featurestore_name" {
  description = "Vertex AI feature store name"
  value       = google_vertex_ai_featurestore.cashflow_guardian_features.name
}

output "vertex_ai_featurestore_id" {
  description = "Vertex AI feature store ID"
  value       = google_vertex_ai_featurestore.cashflow_guardian_features.id
}

# Service Accounts
output "service_accounts" {
  description = "Service account emails"
  value = {
    api        = google_service_account.cashflow_guardian_api.email
    connector  = google_service_account.cashflow_guardian_connector.email
    ai         = google_service_account.cashflow_guardian_ai.email
  }
}

output "service_account_keys" {
  description = "Service account key file paths (if created)"
  value = {
    api_key_path       = var.environment == "development" ? "keys/api-key.json" : null
    connector_key_path = var.environment == "development" ? "keys/connector-key.json" : null
    ai_key_path        = var.environment == "development" ? "keys/ai-key.json" : null
  }
}

# Cloud Functions
output "cloud_functions" {
  description = "Cloud Functions URLs"
  value = {
    collection_workflow = google_cloudfunctions2_function.collection_workflow.url
  }
}

# Cloud Scheduler
output "scheduler_jobs" {
  description = "Cloud Scheduler job names"
  value = {
    daily_collection = google_cloud_scheduler_job.daily_collection_workflow.name
  }
}

# Secrets
output "secrets" {
  description = "Secret Manager secret names"
  value = {
    sendgrid_api_key = google_secret_manager_secret.sendgrid_api_key.secret_id
    slack_webhook   = google_secret_manager_secret.slack_webhook_url.secret_id
    jwt_secret      = google_secret_manager_secret.jwt_secret.secret_id
  }
}

# Monitoring
output "monitoring" {
  description = "Monitoring resources"
  value = {
    alert_policy_name = google_monitoring_alert_policy.high_cash_at_risk.display_name
    log_sink_name    = var.enable_log_export ? "cashflow-guardian-logs" : null
  }
}

# VPC
output "vpc_connector" {
  description = "VPC Access Connector details"
  value = {
    name = google_vpc_access_connector.connector.name
    cidr = var.vpc_connector_cidr
  }
}

# Environment Variables for Application
output "environment_variables" {
  description = "Environment variables for the application"
  value = {
    GOOGLE_CLOUD_PROJECT        = var.project_id
    BIGQUERY_DATASET           = google_bigquery_dataset.cashflow_guardian.dataset_id
    VERTEX_AI_LOCATION         = var.vertex_ai_location
    DOCUMENT_AI_LOCATION       = var.document_ai_location
    DOCUMENT_AI_PROCESSOR_ID   = google_document_ai_processor.invoice_processor.name
    CLOUD_STORAGE_BUCKET       = google_storage_bucket.cashflow_guardian_documents.name
    ENVIRONMENT                = var.environment
    LOG_LEVEL                  = var.log_level
    ALLOWED_ORIGINS            = join(",", var.allowed_origins)
    ALLOWED_HOSTS              = join(",", var.allowed_hosts)
  }
}

# API Endpoints
output "api_endpoints" {
  description = "API endpoints"
  value = {
    base_url     = google_cloud_run_v2_service.cashflow_guardian_api.uri
    health_check = "${google_cloud_run_v2_service.cashflow_guardian_api.uri}/health"
    metrics      = "${google_cloud_run_v2_service.cashflow_guardian_api.uri}/metrics"
    docs         = "${google_cloud_run_v2_service.cashflow_guardian_api.uri}/docs"
  }
}

# Database Connection Strings
output "database_connections" {
  description = "Database connection information"
  value = {
    bigquery_project = var.project_id
    bigquery_dataset = google_bigquery_dataset.cashflow_guardian.dataset_id
    bigquery_location = var.bigquery_location
  }
}

# Security Information
output "security" {
  description = "Security-related outputs"
  value = {
    service_accounts = {
      api        = google_service_account.cashflow_guardian_api.email
      connector  = google_service_account.cashflow_guardian_connector.email
      ai         = google_service_account.cashflow_guardian_ai.email
    }
    encryption_enabled = var.encryption_key != ""
    monitoring_enabled = var.enable_monitoring
    logging_enabled    = var.enable_logging
  }
}

# Cost Information
output "cost_estimation" {
  description = "Estimated monthly costs (approximate)"
  value = {
    cloud_run_instances = var.min_instances
    bigquery_storage    = "Pay per use"
    document_ai_calls   = "Pay per use"
    vertex_ai_usage     = "Pay per use"
    storage_usage       = "Pay per use"
    estimated_monthly   = "Variable based on usage"
  }
}

# Deployment Information
output "deployment_info" {
  description = "Deployment information"
  value = {
    terraform_version = ">= 1.0"
    provider_version  = "~> 5.0"
    deployment_time   = timestamp()
    environment      = var.environment
    region          = var.region
  }
}

# Quick Start Commands
output "quick_start" {
  description = "Quick start commands"
  value = {
    deploy_frontend = "cd frontend && npm run build && gcloud run deploy cashflow-guardian-frontend --source . --region ${var.region}"
    test_api       = "curl ${google_cloud_run_v2_service.cashflow_guardian_api.uri}/health"
    view_logs      = "gcloud logging read 'resource.type=cloud_run_revision' --limit 50"
    check_metrics  = "curl ${google_cloud_run_v2_service.cashflow_guardian_api.uri}/metrics"
  }
}

# Troubleshooting Information
output "troubleshooting" {
  description = "Troubleshooting information"
  value = {
    logs_url        = "https://console.cloud.google.com/logs/query"
    metrics_url     = "https://console.cloud.google.com/monitoring"
    bigquery_url    = "https://console.cloud.google.com/bigquery"
    cloud_run_url   = "https://console.cloud.google.com/run"
    storage_url     = "https://console.cloud.google.com/storage"
    vertex_ai_url   = "https://console.cloud.google.com/vertex-ai"
    document_ai_url = "https://console.cloud.google.com/document-ai"
  }
}
