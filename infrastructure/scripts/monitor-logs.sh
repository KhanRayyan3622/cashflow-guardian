#!/bin/bash
# Cashflow Guardian - Log Monitoring Script
# Real-time log monitoring for all services

set -e

# Configuration
PROJECT_ID=${PROJECT_ID:-"your-gcp-project-id"}
REGION=${REGION:-"us-central1"}
LOG_LIMIT=${LOG_LIMIT:-"50"}
FOLLOW=${FOLLOW:-"false"}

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
    echo "Usage: PROJECT_ID=your-project-id ./monitor-logs.sh"
    exit 1
fi

log_info "📊 Starting Cashflow Guardian log monitoring..."
log_info "Project ID: $PROJECT_ID"
log_info "Region: $REGION"
log_info "Log Limit: $LOG_LIMIT"
log_info "Follow: $FOLLOW"

# Set project
gcloud config set project $PROJECT_ID

# Function to monitor logs
monitor_logs() {
    local service_name=$1
    local resource_type=$2
    local filter=$3
    
    log_info "Monitoring logs for $service_name..."
    
    if [ "$FOLLOW" = "true" ]; then
        gcloud logging tail "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.service_name,textPayload)"
    else
        gcloud logging read "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.service_name,textPayload)"
    fi
}

# Function to monitor specific log types
monitor_error_logs() {
    log_info "Monitoring error logs..."
    
    local filter="resource.type=cloud_run_revision AND severity>=ERROR"
    
    if [ "$FOLLOW" = "true" ]; then
        gcloud logging tail "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.service_name,textPayload)"
    else
        gcloud logging read "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.service_name,textPayload)"
    fi
}

monitor_warning_logs() {
    log_info "Monitoring warning logs..."
    
    local filter="resource.type=cloud_run_revision AND severity=WARNING"
    
    if [ "$FOLLOW" = "true" ]; then
        gcloud logging tail "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.service_name,textPayload)"
    else
        gcloud logging read "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.service_name,textPayload)"
    fi
}

monitor_info_logs() {
    log_info "Monitoring info logs..."
    
    local filter="resource.type=cloud_run_revision AND severity=INFO"
    
    if [ "$FOLLOW" = "true" ]; then
        gcloud logging tail "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.service_name,textPayload)"
    else
        gcloud logging read "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.service_name,textPayload)"
    fi
}

monitor_debug_logs() {
    log_info "Monitoring debug logs..."
    
    local filter="resource.type=cloud_run_revision AND severity=DEBUG"
    
    if [ "$FOLLOW" = "true" ]; then
        gcloud logging tail "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.service_name,textPayload)"
    else
        gcloud logging read "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.service_name,textPayload)"
    fi
}

# Function to monitor specific services
monitor_api_logs() {
    log_info "Monitoring API logs..."
    
    local filter="resource.type=cloud_run_revision AND resource.labels.service_name=cashflow-guardian-api"
    
    if [ "$FOLLOW" = "true" ]; then
        gcloud logging tail "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,textPayload)"
    else
        gcloud logging read "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,textPayload)"
    fi
}

monitor_frontend_logs() {
    log_info "Monitoring frontend logs..."
    
    local filter="resource.type=cloud_run_revision AND resource.labels.service_name=cashflow-guardian-frontend"
    
    if [ "$FOLLOW" = "true" ]; then
        gcloud logging tail "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,textPayload)"
    else
        gcloud logging read "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,textPayload)"
    fi
}

monitor_function_logs() {
    log_info "Monitoring Cloud Function logs..."
    
    local filter="resource.type=cloud_function"
    
    if [ "$FOLLOW" = "true" ]; then
        gcloud logging tail "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.function_name,textPayload)"
    else
        gcloud logging read "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.function_name,textPayload)"
    fi
}

monitor_bigquery_logs() {
    log_info "Monitoring BigQuery logs..."
    
    local filter="resource.type=bigquery_dataset"
    
    if [ "$FOLLOW" = "true" ]; then
        gcloud logging tail "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,textPayload)"
    else
        gcloud logging read "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,textPayload)"
    fi
}

monitor_storage_logs() {
    log_info "Monitoring Cloud Storage logs..."
    
    local filter="resource.type=gcs_bucket"
    
    if [ "$FOLLOW" = "true" ]; then
        gcloud logging tail "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,textPayload)"
    else
        gcloud logging read "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,textPayload)"
    fi
}

monitor_vertex_ai_logs() {
    log_info "Monitoring Vertex AI logs..."
    
    local filter="resource.type=aiplatform_endpoint"
    
    if [ "$FOLLOW" = "true" ]; then
        gcloud logging tail "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,textPayload)"
    else
        gcloud logging read "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,textPayload)"
    fi
}

monitor_document_ai_logs() {
    log_info "Monitoring Document AI logs..."
    
    local filter="resource.type=document_ai_processor"
    
    if [ "$FOLLOW" = "true" ]; then
        gcloud logging tail "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,textPayload)"
    else
        gcloud logging read "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,textPayload)"
    fi
}

# Function to monitor all logs
monitor_all_logs() {
    log_info "Monitoring all Cashflow Guardian logs..."
    
    local filter="resource.type=cloud_run_revision OR resource.type=cloud_function OR resource.type=bigquery_dataset OR resource.type=gcs_bucket OR resource.type=aiplatform_endpoint OR resource.type=document_ai_processor"
    
    if [ "$FOLLOW" = "true" ]; then
        gcloud logging tail "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.service_name,resource.labels.function_name,textPayload)"
    else
        gcloud logging read "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.service_name,resource.labels.function_name,textPayload)"
    fi
}

# Function to monitor specific time range
monitor_logs_since() {
    local hours=$1
    local filter="resource.type=cloud_run_revision AND timestamp>=\"$(date -d \"$hours hours ago\" -u +%Y-%m-%dT%H:%M:%SZ)\""
    
    log_info "Monitoring logs since $hours hours ago..."
    
    if [ "$FOLLOW" = "true" ]; then
        gcloud logging tail "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.service_name,textPayload)"
    else
        gcloud logging read "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.service_name,textPayload)"
    fi
}

# Function to search for specific text
search_logs() {
    local search_text=$1
    local filter="resource.type=cloud_run_revision AND textPayload:\"$search_text\""
    
    log_info "Searching logs for: $search_text"
    
    if [ "$FOLLOW" = "true" ]; then
        gcloud logging tail "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.service_name,textPayload)"
    else
        gcloud logging read "$filter" --limit=$LOG_LIMIT --format="table(timestamp,severity,resource.labels.service_name,textPayload)"
    fi
}

# Main monitoring logic
case "${1:-all}" in
    "all")
        monitor_all_logs
        ;;
    "errors")
        monitor_error_logs
        ;;
    "warnings")
        monitor_warning_logs
        ;;
    "info")
        monitor_info_logs
        ;;
    "debug")
        monitor_debug_logs
        ;;
    "api")
        monitor_api_logs
        ;;
    "frontend")
        monitor_frontend_logs
        ;;
    "functions")
        monitor_function_logs
        ;;
    "bigquery")
        monitor_bigquery_logs
        ;;
    "storage")
        monitor_storage_logs
        ;;
    "vertex")
        monitor_vertex_ai_logs
        ;;
    "document")
        monitor_document_ai_logs
        ;;
    "since")
        monitor_logs_since "${2:-1}"
        ;;
    "search")
        search_logs "${2:-error}"
        ;;
    *)
        echo "Usage: $0 [all|errors|warnings|info|debug|api|frontend|functions|bigquery|storage|vertex|document|since|search]"
        echo ""
        echo "Examples:"
        echo "  $0 all                    # Monitor all logs"
        echo "  $0 errors                 # Monitor error logs only"
        echo "  $0 api                    # Monitor API logs only"
        echo "  $0 since 2                # Monitor logs since 2 hours ago"
        echo "  $0 search 'payment'       # Search for 'payment' in logs"
        echo "  FOLLOW=true $0 all        # Follow logs in real-time"
        echo ""
        echo "Environment Variables:"
        echo "  PROJECT_ID                # GCP project ID"
        echo "  REGION                   # GCP region"
        echo "  LOG_LIMIT                # Number of log entries to show (default: 50)"
        echo "  FOLLOW                   # Follow logs in real-time (true/false)"
        exit 1
        ;;
esac

# Display summary
log_success "📊 Log monitoring completed!"
echo ""
echo "📊 Log Monitoring Summary"
echo "========================="
echo ""
echo "📊 Project ID: $PROJECT_ID"
echo "🌍 Region: $REGION"
echo "📝 Log Limit: $LOG_LIMIT"
echo "🔄 Follow: $FOLLOW"
echo ""
echo "🔗 Useful Links:"
echo "   - Cloud Logging: https://console.cloud.google.com/logs?project=$PROJECT_ID"
echo "   - Cloud Run Logs: https://console.cloud.google.com/run?project=$PROJECT_ID"
echo "   - Cloud Functions Logs: https://console.cloud.google.com/functions?project=$PROJECT_ID"
echo "   - BigQuery Logs: https://console.cloud.google.com/bigquery?project=$PROJECT_ID"
echo ""
echo "📝 Monitoring Commands:"
echo "   • Monitor all logs: $0 all"
echo "   • Monitor errors: $0 errors"
echo "   • Monitor API logs: $0 api"
echo "   • Follow logs: FOLLOW=true $0 all"
echo "   • Search logs: $0 search 'your-search-term'"
echo ""
echo "🚀 Log monitoring is ready!"
