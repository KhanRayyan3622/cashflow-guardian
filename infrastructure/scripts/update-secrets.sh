#!/bin/bash
# Cashflow Guardian - Update Secrets Script
# Updates secrets in Google Secret Manager

set -e

# Configuration
PROJECT_ID=${PROJECT_ID:-"your-gcp-project-id"}
REGION=${REGION:-"us-central1"}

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
    echo "Usage: PROJECT_ID=your-project-id ./update-secrets.sh"
    exit 1
fi

log_info "🔐 Updating Cashflow Guardian secrets..."
log_info "Project ID: $PROJECT_ID"
log_info "Region: $REGION"

# Set project
gcloud config set project $PROJECT_ID

# Function to update secret
update_secret() {
    local secret_name=$1
    local secret_value=$2
    local description=$3
    
    log_info "Updating secret: $secret_name"
    
    if [ -z "$secret_value" ]; then
        log_warning "No value provided for $secret_name, skipping..."
        return 0
    fi
    
    # Create secret if it doesn't exist
    if ! gcloud secrets describe $secret_name > /dev/null 2>&1; then
        log_info "Creating new secret: $secret_name"
        echo "$secret_value" | gcloud secrets create $secret_name --data-file=-
    else
        log_info "Updating existing secret: $secret_name"
        echo "$secret_value" | gcloud secrets versions add $secret_name --data-file=-
    fi
    
    log_success "Secret $secret_name updated successfully"
}

# Update SendGrid API key
if [ -n "$SENDGRID_API_KEY" ]; then
    update_secret "sendgrid-api-key" "$SENDGRID_API_KEY" "SendGrid API key for email notifications"
else
    log_warning "SENDGRID_API_KEY not set, skipping SendGrid configuration"
fi

# Update Slack webhook URL
if [ -n "$SLACK_WEBHOOK_URL" ]; then
    update_secret "slack-webhook-url" "$SLACK_WEBHOOK_URL" "Slack webhook URL for notifications"
else
    log_warning "SLACK_WEBHOOK_URL not set, skipping Slack configuration"
fi

# Update JWT secret
if [ -n "$JWT_SECRET" ]; then
    update_secret "jwt-secret" "$JWT_SECRET" "JWT secret for authentication"
else
    log_warning "JWT_SECRET not set, skipping JWT configuration"
fi

# Update encryption key
if [ -n "$ENCRYPTION_KEY" ]; then
    update_secret "encryption-key" "$ENCRYPTION_KEY" "Encryption key for sensitive data"
else
    log_warning "ENCRYPTION_KEY not set, skipping encryption configuration"
fi

# Update database password
if [ -n "$DATABASE_PASSWORD" ]; then
    update_secret "database-password" "$DATABASE_PASSWORD" "Database password for connections"
else
    log_warning "DATABASE_PASSWORD not set, skipping database configuration"
fi

# Update API keys for external services
if [ -n "$OPENAI_API_KEY" ]; then
    update_secret "openai-api-key" "$OPENAI_API_KEY" "OpenAI API key for AI operations"
else
    log_warning "OPENAI_API_KEY not set, skipping OpenAI configuration"
fi

if [ -n "$TWILIO_ACCOUNT_SID" ]; then
    update_secret "twilio-account-sid" "$TWILIO_ACCOUNT_SID" "Twilio account SID for SMS notifications"
else
    log_warning "TWILIO_ACCOUNT_SID not set, skipping Twilio configuration"
fi

if [ -n "$TWILIO_AUTH_TOKEN" ]; then
    update_secret "twilio-auth-token" "$TWILIO_AUTH_TOKEN" "Twilio auth token for SMS notifications"
else
    log_warning "TWILIO_AUTH_TOKEN not set, skipping Twilio configuration"
fi

# Update webhook URLs
if [ -n "$WEBHOOK_URL" ]; then
    update_secret "webhook-url" "$WEBHOOK_URL" "Webhook URL for external integrations"
else
    log_warning "WEBHOOK_URL not set, skipping webhook configuration"
fi

# Update OAuth credentials
if [ -n "$OAUTH_CLIENT_ID" ]; then
    update_secret "oauth-client-id" "$OAUTH_CLIENT_ID" "OAuth client ID for authentication"
else
    log_warning "OAUTH_CLIENT_ID not set, skipping OAuth configuration"
fi

if [ -n "$OAUTH_CLIENT_SECRET" ]; then
    update_secret "oauth-client-secret" "$OAUTH_CLIENT_SECRET" "OAuth client secret for authentication"
else
    log_warning "OAUTH_CLIENT_SECRET not set, skipping OAuth configuration"
fi

# List all secrets
log_info "Listing all secrets..."
gcloud secrets list

# Display summary
log_success "🔐 Secrets update completed successfully!"
echo ""
echo "🔐 Secrets Update Summary"
echo "========================="
echo ""
echo "📊 Project ID: $PROJECT_ID"
echo "🌍 Region: $REGION"
echo ""
echo "✅ Updated Secrets:"
echo "   • sendgrid-api-key (if SENDGRID_API_KEY provided)"
echo "   • slack-webhook-url (if SLACK_WEBHOOK_URL provided)"
echo "   • jwt-secret (if JWT_SECRET provided)"
echo "   • encryption-key (if ENCRYPTION_KEY provided)"
echo "   • database-password (if DATABASE_PASSWORD provided)"
echo "   • openai-api-key (if OPENAI_API_KEY provided)"
echo "   • twilio-account-sid (if TWILIO_ACCOUNT_SID provided)"
echo "   • twilio-auth-token (if TWILIO_AUTH_TOKEN provided)"
echo "   • webhook-url (if WEBHOOK_URL provided)"
echo "   • oauth-client-id (if OAUTH_CLIENT_ID provided)"
echo "   • oauth-client-secret (if OAUTH_CLIENT_SECRET provided)"
echo ""
echo "🔗 Useful Links:"
echo "   - Secret Manager: https://console.cloud.google.com/security/secret-manager?project=$PROJECT_ID"
echo "   - IAM Console: https://console.cloud.google.com/iam-admin?project=$PROJECT_ID"
echo ""
echo "📝 Next Steps:"
echo "1. Verify secrets in Secret Manager console"
echo "2. Test your application with the updated secrets"
echo "3. Monitor for any authentication issues"
echo "4. Update your application configuration if needed"
echo ""
echo "🚀 Secrets are ready for use!"
