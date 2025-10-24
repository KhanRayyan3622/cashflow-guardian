# Cashflow Guardian - Google Cloud Infrastructure
# Production-grade Terraform configuration for complete deployment

terraform {
  required_version = ">= 1.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 5.0"
    }
  }
}

# Configure the Google Cloud Provider
provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
}

provider "google-beta" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
}

# Variables
variable "project_id" {
  description = "The GCP project ID"
  type        = string
}

variable "region" {
  description = "The GCP region"
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "The GCP zone"
  type        = string
  default     = "us-central1-a"
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "production"
}

# Enable required APIs
resource "google_project_service" "required_apis" {
  for_each = toset([
    "bigquery.googleapis.com",
    "cloudbuild.googleapis.com",
    "cloudfunctions.googleapis.com",
    "cloudrun.googleapis.com",
    "documentai.googleapis.com",
    "aiplatform.googleapis.com",
    "secretmanager.googleapis.com",
    "storage.googleapis.com",
    "monitoring.googleapis.com",
    "logging.googleapis.com",
    "pubsub.googleapis.com",
    "cloudscheduler.googleapis.com"
  ])

  service = each.value
  project = var.project_id

  disable_on_destroy = false
}

# Service Accounts
resource "google_service_account" "cashflow_guardian_api" {
  account_id   = "cashflow-guardian-api"
  display_name = "Cashflow Guardian API Service Account"
  description  = "Service account for Cashflow Guardian API"
}

resource "google_service_account" "cashflow_guardian_connector" {
  account_id   = "cashflow-guardian-connector"
  display_name = "Cashflow Guardian Connector Service Account"
  description  = "Service account for Fivetran connector"
}

resource "google_service_account" "cashflow_guardian_ai" {
  account_id   = "cashflow-guardian-ai"
  display_name = "Cashflow Guardian AI Service Account"
  description  = "Service account for AI and ML operations"
}

# IAM Roles for API Service Account
resource "google_project_iam_member" "api_bigquery_admin" {
  project = var.project_id
  role    = "roles/bigquery.admin"
  member  = "serviceAccount:${google_service_account.cashflow_guardian_api.email}"
}

resource "google_project_iam_member" "api_vertex_ai_user" {
  project = var.project_id
  role    = "roles/aiplatform.user"
  member  = "serviceAccount:${google_service_account.cashflow_guardian_api.email}"
}

resource "google_project_iam_member" "api_document_ai_user" {
  project = var.project_id
  role    = "roles/documentai.apiUser"
  member  = "serviceAccount:${google_service_account.cashflow_guardian_api.email}"
}

resource "google_project_iam_member" "api_secret_manager_accessor" {
  project = var.project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:${google_service_account.cashflow_guardian_api.email}"
}

resource "google_project_iam_member" "api_storage_admin" {
  project = var.project_id
  role    = "roles/storage.admin"
  member  = "serviceAccount:${google_service_account.cashflow_guardian_api.email}"
}

resource "google_project_iam_member" "api_logging_writer" {
  project = var.project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.cashflow_guardian_api.email}"
}

resource "google_project_iam_member" "api_monitoring_writer" {
  project = var.project_id
  role    = "roles/monitoring.metricWriter"
  member  = "serviceAccount:${google_service_account.cashflow_guardian_api.email}"
}

# IAM Roles for Connector Service Account
resource "google_project_iam_member" "connector_bigquery_data_editor" {
  project = var.project_id
  role    = "roles/bigquery.dataEditor"
  member  = "serviceAccount:${google_service_account.cashflow_guardian_connector.email}"
}

resource "google_project_iam_member" "connector_storage_admin" {
  project = var.project_id
  role    = "roles/storage.admin"
  member  = "serviceAccount:${google_service_account.cashflow_guardian_connector.email}"
}

# IAM Roles for AI Service Account
resource "google_project_iam_member" "ai_vertex_ai_user" {
  project = var.project_id
  role    = "roles/aiplatform.user"
  member  = "serviceAccount:${google_service_account.cashflow_guardian_ai.email}"
}

resource "google_project_iam_member" "ai_bigquery_data_editor" {
  project = var.project_id
  role    = "roles/bigquery.dataEditor"
  member  = "serviceAccount:${google_service_account.cashflow_guardian_ai.email}"
}

# BigQuery Dataset
resource "google_bigquery_dataset" "cashflow_guardian" {
  dataset_id    = "cashflow_guardian"
  friendly_name = "Cashflow Guardian Dataset"
  description   = "Dataset for Cashflow Guardian financial intelligence platform"
  location      = "US"

  depends_on = [google_project_service.required_apis]
}

# BigQuery Tables
resource "google_bigquery_table" "customers" {
  dataset_id = google_bigquery_dataset.cashflow_guardian.dataset_id
  table_id   = "customers"

  schema = jsonencode([
    {
      name = "customer_id"
      type = "STRING"
      mode = "REQUIRED"
    },
    {
      name = "name"
      type = "STRING"
      mode = "REQUIRED"
    },
    {
      name = "primary_contact_email"
      type = "STRING"
      mode = "REQUIRED"
    },
    {
      name = "terms_days"
      type = "INTEGER"
      mode = "REQUIRED"
    },
    {
      name = "last_payment_ts"
      type = "TIMESTAMP"
      mode = "NULLABLE"
    },
    {
      name = "created_ts"
      type = "TIMESTAMP"
      mode = "REQUIRED"
    }
  ])

  time_partitioning {
    type = "DAY"
    field = "created_ts"
  }

  clustering = ["customer_id"]
}

resource "google_bigquery_table" "invoices" {
  dataset_id = google_bigquery_dataset.cashflow_guardian.dataset_id
  table_id   = "invoices"

  schema = jsonencode([
    {
      name = "invoice_id"
      type = "STRING"
      mode = "REQUIRED"
    },
    {
      name = "customer_id"
      type = "STRING"
      mode = "REQUIRED"
    },
    {
      name = "invoice_number"
      type = "STRING"
      mode = "REQUIRED"
    },
    {
      name = "issue_date"
      type = "DATE"
      mode = "REQUIRED"
    },
    {
      name = "due_date"
      type = "DATE"
      mode = "REQUIRED"
    },
    {
      name = "amount_usd"
      type = "FLOAT"
      mode = "REQUIRED"
    },
    {
      name = "currency"
      type = "STRING"
      mode = "REQUIRED"
    },
    {
      name = "status"
      type = "STRING"
      mode = "REQUIRED"
    },
    {
      name = "source"
      type = "STRING"
      mode = "REQUIRED"
    },
    {
      name = "parsed_text"
      type = "STRING"
      mode = "NULLABLE"
    },
    {
      name = "created_ts"
      type = "TIMESTAMP"
      mode = "REQUIRED"
    },
    {
      name = "updated_ts"
      type = "TIMESTAMP"
      mode = "REQUIRED"
    }
  ])

  time_partitioning {
    type = "DAY"
    field = "created_ts"
  }

  clustering = ["customer_id", "status"]
}

resource "google_bigquery_table" "payments" {
  dataset_id = google_bigquery_dataset.cashflow_guardian.dataset_id
  table_id   = "payments"

  schema = jsonencode([
    {
      name = "payment_id"
      type = "STRING"
      mode = "REQUIRED"
    },
    {
      name = "invoice_id"
      type = "STRING"
      mode = "REQUIRED"
    },
    {
      name = "amount_usd"
      type = "FLOAT"
      mode = "REQUIRED"
    },
    {
      name = "payment_date"
      type = "DATE"
      mode = "REQUIRED"
    },
    {
      name = "payment_method"
      type = "STRING"
      mode = "REQUIRED"
    },
    {
      name = "created_ts"
      type = "TIMESTAMP"
      mode = "REQUIRED"
    }
  ])

  time_partitioning {
    type = "DAY"
    field = "created_ts"
  }

  clustering = ["invoice_id"]
}

resource "google_bigquery_table" "invoice_risk" {
  dataset_id = google_bigquery_dataset.cashflow_guardian.dataset_id
  table_id   = "invoice_risk"

  schema = jsonencode([
    {
      name = "invoice_id"
      type = "STRING"
      mode = "REQUIRED"
    },
    {
      name = "late_payment_prob"
      type = "FLOAT"
      mode = "REQUIRED"
    },
    {
      name = "risk_reason"
      type = "STRING"
      mode = "REQUIRED"
    },
    {
      name = "model_version"
      type = "STRING"
      mode = "REQUIRED"
    },
    {
      name = "ts"
      type = "TIMESTAMP"
      mode = "REQUIRED"
    }
  ])

  time_partitioning {
    type = "DAY"
    field = "ts"
  }

  clustering = ["invoice_id"]
}

# Cloud Storage Bucket for documents
resource "google_storage_bucket" "cashflow_guardian_documents" {
  name          = "${var.project_id}-cashflow-guardian-documents"
  location      = "US"
  force_destroy = false

  uniform_bucket_level_access = true

  lifecycle_rule {
    condition {
      age = 365
    }
    action {
      type = "Delete"
    }
  }

  versioning {
    enabled = true
  }

  cors {
    origin          = ["*"]
    method          = ["GET", "HEAD", "PUT", "POST", "DELETE"]
    response_header = ["*"]
    max_age_seconds = 3600
  }
}

# Document AI Processor
resource "google_document_ai_processor" "invoice_processor" {
  location     = "us"
  display_name = "Cashflow Guardian Invoice Processor"
  type         = "INVOICE_PROCESSOR"

  depends_on = [google_project_service.required_apis]
}

# Vertex AI Feature Store
resource "google_vertex_ai_featurestore" "cashflow_guardian_features" {
  name     = "cashflow_guardian_features"
  region   = var.region
  labels = {
    environment = var.environment
  }

  online_serving_config {
    fixed_node_count = 1
  }

  depends_on = [google_project_service.required_apis]
}

# Vertex AI Feature Store Entity Type
resource "google_vertex_ai_featurestore_entitytype" "customer_features" {
  name     = "customer_features"
  region   = var.region
  featurestore = google_vertex_ai_featurestore.cashflow_guardian_features.id
  description  = "Customer features for ML models"
  labels = {
    environment = var.environment
  }
}

# Secrets for external services
resource "google_secret_manager_secret" "sendgrid_api_key" {
  secret_id = "sendgrid-api-key"

  replication {
    auto {}
  }

  depends_on = [google_project_service.required_apis]
}

resource "google_secret_manager_secret" "slack_webhook_url" {
  secret_id = "slack-webhook-url"

  replication {
    auto {}
  }

  depends_on = [google_project_service.required_apis]
}

resource "google_secret_manager_secret" "jwt_secret" {
  secret_id = "jwt-secret"

  replication {
    auto {}
  }

  depends_on = [google_project_service.required_apis]
}

# Cloud Run Service for FastAPI
resource "google_cloud_run_v2_service" "cashflow_guardian_api" {
  name     = "cashflow-guardian-api"
  location = var.region

  template {
    service_account = google_service_account.cashflow_guardian_api.email

    containers {
      image = "gcr.io/${var.project_id}/cashflow-guardian-api:latest"

      ports {
        container_port = 8080
      }

      env {
        name  = "GOOGLE_CLOUD_PROJECT"
        value = var.project_id
      }

      env {
        name  = "BIGQUERY_DATASET"
        value = google_bigquery_dataset.cashflow_guardian.dataset_id
      }

      env {
        name  = "VERTEX_AI_LOCATION"
        value = var.region
      }

      env {
        name  = "DOCUMENT_AI_LOCATION"
        value = "us"
      }

      env {
        name  = "DOCUMENT_AI_PROCESSOR_ID"
        value = google_document_ai_processor.invoice_processor.name
      }

      env {
        name  = "CLOUD_STORAGE_BUCKET"
        value = google_storage_bucket.cashflow_guardian_documents.name
      }

      env {
        name  = "ENVIRONMENT"
        value = var.environment
      }

      resources {
        limits = {
          cpu    = "2"
          memory = "4Gi"
        }
      }
    }

    scaling {
      min_instance_count = 1
      max_instance_count = 10
    }

    vpc_access {
      connector = google_vpc_access_connector.connector.name
      egress    = "PRIVATE_RANGES_ONLY"
    }
  }

  traffic {
    percent = 100
    type    = "TRAFFIC_TARGET_ALLOCATION_TYPE_LATEST"
  }

  depends_on = [
    google_project_service.required_apis,
    google_vpc_access_connector.connector
  ]
}

# VPC Access Connector for Cloud Run
resource "google_vpc_access_connector" "connector" {
  name          = "cashflow-guardian-connector"
  ip_cidr_range = "10.8.0.0/28"
  network       = "default"
  region        = var.region

  depends_on = [google_project_service.required_apis]
}

# Cloud Run IAM
resource "google_cloud_run_service_iam_member" "api_invoker" {
  location = google_cloud_run_v2_service.cashflow_guardian_api.location
  service  = google_cloud_run_v2_service.cashflow_guardian_api.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

# Cloud Functions for automation
resource "google_cloudfunctions2_function" "collection_workflow" {
  name        = "collection-workflow"
  location    = var.region
  description = "Automated collection workflow for overdue invoices"

  build_config {
    runtime     = "python39"
    entry_point = "main"
    source {
      storage_source {
        bucket = google_storage_bucket.cashflow_guardian_documents.name
        object = "functions/collection_workflow.zip"
      }
    }
  }

  service_config {
    max_instance_count    = 10
    available_memory      = "1Gi"
    timeout_seconds       = 540
    service_account_email = google_service_account.cashflow_guardian_api.email

    environment_variables = {
      GOOGLE_CLOUD_PROJECT = var.project_id
      BIGQUERY_DATASET     = google_bigquery_dataset.cashflow_guardian.dataset_id
    }
  }

  depends_on = [google_project_service.required_apis]
}

# Cloud Scheduler for automated tasks
resource "google_cloud_scheduler_job" "daily_collection_workflow" {
  name        = "daily-collection-workflow"
  description = "Daily collection workflow for overdue invoices"
  schedule    = "0 9 * * *"
  time_zone   = "America/New_York"

  http_target {
    http_method = "POST"
    uri         = "https://${var.region}-${var.project_id}.cloudfunctions.net/collection-workflow"

    headers = {
      "Content-Type" = "application/json"
    }

    body = base64encode(jsonencode({
      action = "daily_collection_workflow"
    }))
  }

  depends_on = [google_cloudfunctions2_function.collection_workflow]
}

# Monitoring and Alerting
resource "google_monitoring_alert_policy" "high_cash_at_risk" {
  display_name = "High Cash at Risk Alert"
  combiner     = "OR"
  conditions {
    display_name = "High cash at risk"
    condition_threshold {
      filter          = "resource.type=\"bigquery_dataset\""
      duration        = "300s"
      comparison      = "COMPARISON_GREATER_THAN"
      threshold_value = 100000
    }
  }

  notification_channels = []
}

# Outputs
output "project_id" {
  value = var.project_id
}

output "region" {
  value = var.region
}

output "bigquery_dataset" {
  value = google_bigquery_dataset.cashflow_guardian.dataset_id
}

output "cloud_run_url" {
  value = google_cloud_run_v2_service.cashflow_guardian_api.uri
}

output "storage_bucket" {
  value = google_storage_bucket.cashflow_guardian_documents.name
}

output "document_ai_processor" {
  value = google_document_ai_processor.invoice_processor.name
}

output "service_accounts" {
  value = {
    api        = google_service_account.cashflow_guardian_api.email
    connector  = google_service_account.cashflow_guardian_connector.email
    ai         = google_service_account.cashflow_guardian_ai.email
  }
}
