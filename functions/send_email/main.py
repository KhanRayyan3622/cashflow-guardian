"""
Cashflow Guardian Email Automation Cloud Function

Handles sending collection emails, payment reminders, and automated notifications
for the Cashflow Guardian system.
"""

import os
import json
import base64
from datetime import datetime, timezone
from typing import Dict, Any, Optional
from google.cloud import bigquery
from google.cloud import secretmanager
import sendgrid
from sendgrid.helpers.mail import Mail, Email, To, Content

# Initialize clients
bq_client = bigquery.Client()
secret_client = secretmanager.SecretManagerServiceClient()

def get_secret(secret_name: str) -> str:
    """
    Retrieve secret from Google Secret Manager.
    
    Args:
        secret_name: Name of the secret
        
    Returns:
        Secret value
    """
    try:
        project_id = os.getenv("PROJECT_ID")
        secret_path = f"projects/{project_id}/secrets/{secret_name}/versions/latest"
        response = secret_client.access_secret_version(request={"name": secret_path})
        return response.payload.data.decode("UTF-8")
    except Exception as e:
        print(f"Error retrieving secret {secret_name}: {str(e)}")
        return ""

def send_collection_email(request_data: Dict[str, Any]) -> Dict[str, Any]:
    """
    Send a collection email for a specific invoice.
    
    Args:
        request_data: Email request data
        
    Returns:
        Response dictionary
    """
    try:
        # Extract data from request
        invoice_id = request_data.get("invoice_id")
        customer_email = request_data.get("customer_email")
        customer_name = request_data.get("customer_name")
        invoice_number = request_data.get("invoice_number")
        amount = request_data.get("amount")
        due_date = request_data.get("due_date")
        days_overdue = request_data.get("days_overdue", 0)
        
        # Get SendGrid API key
        sendgrid_api_key = get_secret("sendgrid-api-key")
        if not sendgrid_api_key:
            return {"error": "SendGrid API key not found"}
        
        # Create email content
        subject = f"Payment Reminder - Invoice {invoice_number}"
        
        if days_overdue > 30:
            subject = f"URGENT: Overdue Invoice {invoice_number} - {days_overdue} Days Past Due"
        elif days_overdue > 0:
            subject = f"Payment Reminder - Invoice {invoice_number} ({days_overdue} Days Overdue)"
        
        # Generate email content based on overdue status
        if days_overdue > 30:
            content = generate_urgent_email_content(
                customer_name, invoice_number, amount, due_date, days_overdue
            )
        elif days_overdue > 0:
            content = generate_reminder_email_content(
                customer_name, invoice_number, amount, due_date, days_overdue
            )
        else:
            content = generate_standard_email_content(
                customer_name, invoice_number, amount, due_date
            )
        
        # Create SendGrid email
        from_email = Email("noreply@cashflow-guardian.com", "Cashflow Guardian")
        to_email = To(customer_email, customer_name)
        content = Content("text/html", content)
        
        mail = Mail(from_email, to_email, subject, content)
        
        # Send email
        sg = sendgrid.SendGridAPIClient(api_key=sendgrid_api_key)
        response = sg.send(mail)
        
        # Log the email send
        log_email_send(invoice_id, customer_email, subject, response.status_code)
        
        return {
            "status": "sent",
            "status_code": response.status_code,
            "message": f"Email sent to {customer_email} for invoice {invoice_number}"
        }
        
    except Exception as e:
        print(f"Error sending email: {str(e)}")
        return {"error": str(e)}

def generate_urgent_email_content(
    customer_name: str, 
    invoice_number: str, 
    amount: float, 
    due_date: str, 
    days_overdue: int
) -> str:
    """Generate urgent collection email content."""
    return f"""
    <html>
    <body style="font-family: Arial, sans-serif; line-height: 1.6; color: #333;">
        <div style="max-width: 600px; margin: 0 auto; padding: 20px;">
            <h2 style="color: #d32f2f;">URGENT: Payment Required</h2>
            
            <p>Dear {customer_name},</p>
            
            <p>This is an urgent notice regarding your outstanding invoice:</p>
            
            <div style="background-color: #ffebee; border-left: 4px solid #d32f2f; padding: 15px; margin: 20px 0;">
                <strong>Invoice Number:</strong> {invoice_number}<br>
                <strong>Amount Due:</strong> ${amount:,.2f}<br>
                <strong>Due Date:</strong> {due_date}<br>
                <strong>Days Overdue:</strong> {days_overdue} days
            </div>
            
            <p>This invoice is significantly overdue and requires immediate attention. To avoid any disruption to your account and potential collection actions, please remit payment immediately.</p>
            
            <p><strong>Payment Options:</strong></p>
            <ul>
                <li>Bank Transfer: [Bank Details]</li>
                <li>Online Payment: [Payment Link]</li>
                <li>Check: Mail to [Address]</li>
            </ul>
            
            <p>If you have already sent payment, please disregard this notice. If you have any questions or need to discuss payment arrangements, please contact us immediately.</p>
            
            <p>Thank you for your immediate attention to this matter.</p>
            
            <p>Best regards,<br>
            Accounts Receivable Team<br>
            Cashflow Guardian</p>
        </div>
    </body>
    </html>
    """

def generate_reminder_email_content(
    customer_name: str, 
    invoice_number: str, 
    amount: float, 
    due_date: str, 
    days_overdue: int
) -> str:
    """Generate payment reminder email content."""
    return f"""
    <html>
    <body style="font-family: Arial, sans-serif; line-height: 1.6; color: #333;">
        <div style="max-width: 600px; margin: 0 auto; padding: 20px;">
            <h2 style="color: #f57c00;">Payment Reminder</h2>
            
            <p>Dear {customer_name},</p>
            
            <p>We hope this message finds you well. We're writing to remind you about your outstanding invoice:</p>
            
            <div style="background-color: #fff3e0; border-left: 4px solid #f57c00; padding: 15px; margin: 20px 0;">
                <strong>Invoice Number:</strong> {invoice_number}<br>
                <strong>Amount Due:</strong> ${amount:,.2f}<br>
                <strong>Due Date:</strong> {due_date}<br>
                <strong>Days Overdue:</strong> {days_overdue} days
            </div>
            
            <p>We value our business relationship and want to ensure smooth payment processing. If you have any questions about this invoice or need assistance with payment, please don't hesitate to contact us.</p>
            
            <p><strong>Payment Options:</strong></p>
            <ul>
                <li>Bank Transfer: [Bank Details]</li>
                <li>Online Payment: [Payment Link]</li>
                <li>Check: Mail to [Address]</li>
            </ul>
            
            <p>Thank you for your prompt attention to this matter.</p>
            
            <p>Best regards,<br>
            Accounts Receivable Team<br>
            Cashflow Guardian</p>
        </div>
    </body>
    </html>
    """

def generate_standard_email_content(
    customer_name: str, 
    invoice_number: str, 
    amount: float, 
    due_date: str
) -> str:
    """Generate standard payment email content."""
    return f"""
    <html>
    <body style="font-family: Arial, sans-serif; line-height: 1.6; color: #333;">
        <div style="max-width: 600px; margin: 0 auto; padding: 20px;">
            <h2 style="color: #1976d2;">Payment Information</h2>
            
            <p>Dear {customer_name},</p>
            
            <p>Thank you for your business. Please find below the details for your recent invoice:</p>
            
            <div style="background-color: #e3f2fd; border-left: 4px solid #1976d2; padding: 15px; margin: 20px 0;">
                <strong>Invoice Number:</strong> {invoice_number}<br>
                <strong>Amount Due:</strong> ${amount:,.2f}<br>
                <strong>Due Date:</strong> {due_date}
            </div>
            
            <p><strong>Payment Options:</strong></p>
            <ul>
                <li>Bank Transfer: [Bank Details]</li>
                <li>Online Payment: [Payment Link]</li>
                <li>Check: Mail to [Address]</li>
            </ul>
            
            <p>If you have any questions about this invoice, please don't hesitate to contact us.</p>
            
            <p>Thank you for your business!</p>
            
            <p>Best regards,<br>
            Accounts Receivable Team<br>
            Cashflow Guardian</p>
        </div>
    </body>
    </html>
    """

def log_email_send(invoice_id: str, email: str, subject: str, status_code: int) -> None:
    """
    Log email send to BigQuery.
    
    Args:
        invoice_id: Invoice ID
        email: Recipient email
        subject: Email subject
        status_code: HTTP status code
    """
    try:
        project_id = os.getenv("PROJECT_ID")
        dataset_id = "cashflow_guardian"
        table_id = f"{project_id}.{dataset_id}.email_logs"
        
        # Create email log entry
        log_entry = {
            "invoice_id": invoice_id,
            "recipient_email": email,
            "subject": subject,
            "status_code": status_code,
            "sent_at": datetime.now(timezone.utc).isoformat()
        }
        
        # Insert into BigQuery
        table = bq_client.get_table(table_id)
        errors = bq_client.insert_rows_json(table, [log_entry])
        
        if errors:
            print(f"Error logging email: {errors}")
        else:
            print(f"✅ Email logged for invoice {invoice_id}")
            
    except Exception as e:
        print(f"Error logging email: {str(e)}")

def main(request):
    """
    Cloud Function entry point.
    
    Args:
        request: HTTP request object
        
    Returns:
        HTTP response
    """
    try:
        # Handle CORS
        if request.method == 'OPTIONS':
            headers = {
                'Access-Control-Allow-Origin': '*',
                'Access-Control-Allow-Methods': 'POST',
                'Access-Control-Allow-Headers': 'Content-Type',
                'Access-Control-Max-Age': '3600'
            }
            return ('', 204, headers)
        
        # Set CORS headers for main request
        headers = {
            'Access-Control-Allow-Origin': '*',
            'Content-Type': 'application/json'
        }
        
        if request.method != 'POST':
            return (json.dumps({"error": "Method not allowed"}), 405, headers)
        
        # Parse request data
        if request.is_json:
            request_data = request.get_json()
        else:
            return (json.dumps({"error": "Content-Type must be application/json"}), 400, headers)
        
        # Validate required fields
        required_fields = ["invoice_id", "customer_email", "customer_name", "invoice_number", "amount"]
        missing_fields = [field for field in required_fields if field not in request_data]
        
        if missing_fields:
            return (json.dumps({"error": f"Missing required fields: {missing_fields}"}), 400, headers)
        
        # Send email
        result = send_collection_email(request_data)
        
        if "error" in result:
            return (json.dumps(result), 500, headers)
        else:
            return (json.dumps(result), 200, headers)
            
    except Exception as e:
        print(f"Error in main function: {str(e)}")
        return (json.dumps({"error": str(e)}), 500, {
            'Access-Control-Allow-Origin': '*',
            'Content-Type': 'application/json'
        })
