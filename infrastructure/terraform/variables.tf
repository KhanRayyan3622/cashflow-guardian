# Terraform Variables for Cashflow Guardian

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
  description = "Environment name (production, staging, development)"
  type        = string
  default     = "production"
}

variable "domain_name" {
  description = "Custom domain name for the application"
  type        = string
  default     = ""
}

variable "enable_monitoring" {
  description = "Enable monitoring and alerting"
  type        = bool
  default     = true
}

variable "enable_logging" {
  description = "Enable structured logging"
  type        = bool
  default     = true
}

variable "min_instances" {
  description = "Minimum number of Cloud Run instances"
  type        = number
  default     = 1
}

variable "max_instances" {
  description = "Maximum number of Cloud Run instances"
  type        = number
  default     = 10
}

variable "cpu_limit" {
  description = "CPU limit for Cloud Run containers"
  type        = string
  default     = "2"
}

variable "memory_limit" {
  description = "Memory limit for Cloud Run containers"
  type        = string
  default     = "4Gi"
}

variable "bigquery_location" {
  description = "BigQuery dataset location"
  type        = string
  default     = "US"
}

variable "document_ai_location" {
  description = "Document AI processor location"
  type        = string
  default     = "us"
}

variable "vertex_ai_location" {
  description = "Vertex AI location"
  type        = string
  default     = "us-central1"
}

variable "storage_class" {
  description = "Cloud Storage storage class"
  type        = string
  default     = "STANDARD"
}

variable "retention_days" {
  description = "Data retention period in days"
  type        = number
  default     = 2555  # 7 years
}

variable "backup_enabled" {
  description = "Enable automated backups"
  type        = bool
  default     = true
}

variable "encryption_key" {
  description = "Customer-managed encryption key"
  type        = string
  default     = ""
}

variable "vpc_connector_cidr" {
  description = "CIDR range for VPC connector"
  type        = string
  default     = "10.8.0.0/28"
}

variable "notification_email" {
  description = "Email for monitoring notifications"
  type        = string
  default     = ""
}

variable "slack_webhook_url" {
  description = "Slack webhook URL for notifications"
  type        = string
  default     = ""
  sensitive   = true
}

variable "sendgrid_api_key" {
  description = "SendGrid API key for email notifications"
  type        = string
  default     = ""
  sensitive   = true
}

variable "jwt_secret" {
  description = "JWT secret for authentication"
  type        = string
  default     = ""
  sensitive   = true
}

variable "allowed_origins" {
  description = "Allowed CORS origins"
  type        = list(string)
  default     = ["*"]
}

variable "allowed_hosts" {
  description = "Allowed hosts for the application"
  type        = list(string)
  default     = ["*"]
}

variable "log_level" {
  description = "Logging level"
  type        = string
  default     = "INFO"
  validation {
    condition     = contains(["DEBUG", "INFO", "WARNING", "ERROR", "CRITICAL"], var.log_level)
    error_message = "Log level must be one of: DEBUG, INFO, WARNING, ERROR, CRITICAL."
  }
}

variable "enable_auto_scaling" {
  description = "Enable auto-scaling for Cloud Run"
  type        = bool
  default     = true
}

variable "scaling_target_cpu" {
  description = "Target CPU utilization for auto-scaling"
  type        = number
  default     = 70
}

variable "scaling_target_memory" {
  description = "Target memory utilization for auto-scaling"
  type        = number
  default     = 80
}

variable "enable_cloud_cdn" {
  description = "Enable Cloud CDN for static content"
  type        = bool
  default     = true
}

variable "cdn_cache_ttl" {
  description = "CDN cache TTL in seconds"
  type        = number
  default     = 3600
}

variable "enable_cloud_armor" {
  description = "Enable Cloud Armor for DDoS protection"
  type        = bool
  default     = true
}

variable "enable_cloud_sql" {
  description = "Enable Cloud SQL for additional data storage"
  type        = bool
  default     = false
}

variable "cloud_sql_tier" {
  description = "Cloud SQL instance tier"
  type        = string
  default     = "db-f1-micro"
}

variable "enable_redis" {
  description = "Enable Redis for caching"
  type        = bool
  default     = true
}

variable "redis_memory_size" {
  description = "Redis memory size in GB"
  type        = number
  default     = 1
}

variable "enable_pubsub" {
  description = "Enable Pub/Sub for event processing"
  type        = bool
  default     = true
}

variable "pubsub_topics" {
  description = "List of Pub/Sub topics to create"
  type        = list(string)
  default     = ["collection-events", "document-processing", "ml-predictions"]
}

variable "enable_cloud_scheduler" {
  description = "Enable Cloud Scheduler for automated tasks"
  type        = bool
  default     = true
}

variable "scheduler_jobs" {
  description = "List of scheduled jobs"
  type = list(object({
    name        = string
    schedule    = string
    time_zone   = string
    description = string
  }))
  default = [
    {
      name        = "daily-collection-workflow"
      schedule    = "0 9 * * *"
      time_zone   = "America/New_York"
      description = "Daily collection workflow for overdue invoices"
    },
    {
      name        = "weekly-risk-assessment"
      schedule    = "0 10 * * 1"
      time_zone   = "America/New_York"
      description = "Weekly risk assessment and model retraining"
    }
  ]
}

variable "enable_monitoring_dashboards" {
  description = "Enable monitoring dashboards"
  type        = bool
  default     = true
}

variable "monitoring_retention_days" {
  description = "Monitoring data retention in days"
  type        = number
  default     = 30
}

variable "enable_log_export" {
  description = "Enable log export to BigQuery"
  type        = bool
  default     = true
}

variable "log_export_dataset" {
  description = "BigQuery dataset for log export"
  type        = string
  default     = "cashflow_guardian_logs"
}

variable "enable_security_scanner" {
  description = "Enable security scanner"
  type        = bool
  default     = true
}

variable "security_scanner_schedule" {
  description = "Security scanner schedule"
  type        = string
  default     = "0 2 * * 0"  # Weekly on Sunday at 2 AM
}

variable "enable_backup" {
  description = "Enable automated backups"
  type        = bool
  default     = true
}

variable "backup_schedule" {
  description = "Backup schedule"
  type        = string
  default     = "0 1 * * *"  # Daily at 1 AM
}

variable "backup_retention_days" {
  description = "Backup retention period in days"
  type        = number
  default     = 30
}

variable "enable_disaster_recovery" {
  description = "Enable disaster recovery"
  type        = bool
  default     = true
}

variable "dr_region" {
  description = "Disaster recovery region"
  type        = string
  default     = "us-east1"
}

variable "enable_compliance_monitoring" {
  description = "Enable compliance monitoring"
  type        = bool
  default     = true
}

variable "compliance_frameworks" {
  description = "List of compliance frameworks to monitor"
  type        = list(string)
  default     = ["GDPR", "SOX", "PCI_DSS"]
}

variable "enable_cost_optimization" {
  description = "Enable cost optimization features"
  type        = bool
  default     = true
}

variable "cost_alert_threshold" {
  description = "Cost alert threshold in USD"
  type        = number
  default     = 1000
}

variable "enable_performance_monitoring" {
  description = "Enable performance monitoring"
  type        = bool
  default     = true
}

variable "performance_thresholds" {
  description = "Performance monitoring thresholds"
  type = object({
    response_time_ms = number
    error_rate_percent = number
    cpu_utilization_percent = number
    memory_utilization_percent = number
  })
  default = {
    response_time_ms = 1000
    error_rate_percent = 5
    cpu_utilization_percent = 80
    memory_utilization_percent = 80
  }
}
