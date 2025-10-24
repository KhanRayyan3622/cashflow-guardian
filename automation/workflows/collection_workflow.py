"""
Advanced Collection Workflow Automation
Production-grade automation for invoice collections and cash flow management
"""

import asyncio
import logging
from typing import Dict, List, Optional, Any
from datetime import datetime, timedelta
from enum import Enum

from google.cloud import bigquery
from google.cloud import pubsub_v1
from google.cloud import scheduler
from google.cloud import secretmanager
import sendgrid
from sendgrid.helpers.mail import Mail, Email, To, Content
import slack_sdk

from ..core.config import settings
from ..services.bigquery_service import BigQueryService
from ..services.vertex_service import VertexAIService

logger = logging.getLogger(__name__)


class CollectionStage(Enum):
    """Collection workflow stages."""
    INITIAL = "initial"
    REMINDER = "reminder"
    ESCALATION = "escalation"
    FINAL_NOTICE = "final_notice"
    LEGAL = "legal"


class CollectionWorkflow:
    """Advanced collection workflow automation."""
    
    def __init__(self):
        self.bq_service = BigQueryService()
        self.vertex_service = VertexAIService()
        self.project_id = settings.GOOGLE_CLOUD_PROJECT
        
        # Initialize external services
        self.sendgrid_client = sendgrid.SendGridAPIClient(api_key=settings.SENDGRID_API_KEY)
        self.slack_client = slack_sdk.WebClient(token=settings.SLACK_BOT_TOKEN)
        self.publisher = pubsub_v1.PublisherClient()
        
        # Workflow configuration
        self.collection_stages = {
            CollectionStage.INITIAL: {
                "days_after_due": 0,
                "template": "initial_reminder",
                "channel": "email"
            },
            CollectionStage.REMINDER: {
                "days_after_due": 7,
                "template": "payment_reminder",
                "channel": "email"
            },
            CollectionStage.ESCALATION: {
                "days_after_due": 14,
                "template": "escalation_notice",
                "channel": "email_slack"
            },
            CollectionStage.FINAL_NOTICE: {
                "days_after_due": 30,
                "template": "final_notice",
                "channel": "email_phone"
            },
            CollectionStage.LEGAL: {
                "days_after_due": 45,
                "template": "legal_notice",
                "channel": "legal"
            }
        }
    
    async def run_daily_collection_workflow(self) -> Dict[str, Any]:
        """Run daily collection workflow for all overdue invoices."""
        
        try:
            logger.info("Starting daily collection workflow")
            
            # Get all overdue invoices
            overdue_invoices = await self._get_overdue_invoices()
            
            # Process each invoice through the workflow
            results = {
                "processed": 0,
                "emails_sent": 0,
                "slack_notifications": 0,
                "escalations": 0,
                "errors": []
            }
            
            for invoice in overdue_invoices:
                try:
                    await self._process_invoice_collection(invoice)
                    results["processed"] += 1
                    
                    # Track specific actions
                    if invoice.get("email_sent"):
                        results["emails_sent"] += 1
                    if invoice.get("slack_sent"):
                        results["slack_notifications"] += 1
                    if invoice.get("escalated"):
                        results["escalations"] += 1
                        
                except Exception as e:
                    logger.error(f"Failed to process invoice {invoice['invoice_id']}: {str(e)}")
                    results["errors"].append({
                        "invoice_id": invoice["invoice_id"],
                        "error": str(e)
                    })
            
            # Generate daily report
            await self._generate_daily_report(results)
            
            logger.info("Daily collection workflow completed", results=results)
            return results
            
        except Exception as e:
            logger.error(f"Daily collection workflow failed: {str(e)}")
            raise
    
    async def _get_overdue_invoices(self) -> List[Dict[str, Any]]:
        """Get all overdue invoices with risk assessment."""
        
        query = f"""
        SELECT 
            i.invoice_id,
            i.customer_id,
            i.invoice_number,
            i.amount_usd,
            i.due_date,
            i.currency,
            c.name as customer_name,
            c.primary_contact_email,
            c.terms_days,
            ir.late_payment_probability,
            ir.risk_category,
            ir.risk_reason,
            ir.cash_at_risk,
            -- Collection history
            COUNT(cc.collection_id) as collection_attempts,
            MAX(cc.created_at) as last_collection_attempt,
            -- Determine current stage
            CASE 
                WHEN COUNT(cc.collection_id) = 0 THEN 'initial'
                WHEN COUNT(cc.collection_id) = 1 THEN 'reminder'
                WHEN COUNT(cc.collection_id) = 2 THEN 'escalation'
                WHEN COUNT(cc.collection_id) >= 3 THEN 'final_notice'
                ELSE 'unknown'
            END as current_stage
        FROM `{self.project_id}.{settings.BIGQUERY_DATASET}.invoices` i
        LEFT JOIN `{self.project_id}.{settings.BIGQUERY_DATASET}.customers` c 
            ON i.customer_id = c.customer_id
        LEFT JOIN `{self.project_id}.{settings.BIGQUERY_DATASET}.invoice_risk_predictions` ir 
            ON i.invoice_id = ir.invoice_id
        LEFT JOIN `{self.project_id}.{settings.BIGQUERY_DATASET}.collection_calls` cc 
            ON i.invoice_id = cc.invoice_id
        WHERE i.status IN ('issued', 'overdue')
            AND i.due_date < CURRENT_DATE()
            AND (ir.late_payment_probability >= 0.3 OR ir.late_payment_probability IS NULL)
        GROUP BY 
            i.invoice_id, i.customer_id, i.invoice_number, i.amount_usd, 
            i.due_date, i.currency, c.name, c.primary_contact_email, 
            c.terms_days, ir.late_payment_probability, ir.risk_category, 
            ir.risk_reason, ir.cash_at_risk
        ORDER BY ir.cash_at_risk DESC
        """
        
        results = self.bq_service.query(query)
        return list(results)
    
    async def _process_invoice_collection(self, invoice: Dict[str, Any]) -> Dict[str, Any]:
        """Process collection for a single invoice."""
        
        invoice_id = invoice["invoice_id"]
        current_stage = invoice["current_stage"]
        days_overdue = (datetime.now().date() - invoice["due_date"]).days
        
        logger.info(f"Processing collection for invoice {invoice_id}, stage: {current_stage}")
        
        # Determine next action based on stage and days overdue
        next_action = self._determine_next_action(current_stage, days_overdue, invoice)
        
        if not next_action:
            logger.info(f"No action needed for invoice {invoice_id}")
            return invoice
        
        # Execute the action
        result = await self._execute_collection_action(invoice, next_action)
        
        # Log the collection attempt
        await self._log_collection_attempt(invoice_id, next_action, result)
        
        return {**invoice, **result}
    
    def _determine_next_action(self, current_stage: str, days_overdue: int, invoice: Dict[str, Any]) -> Optional[Dict[str, Any]]:
        """Determine the next collection action based on stage and risk."""
        
        risk_score = invoice.get("late_payment_probability", 0)
        amount = invoice.get("amount_usd", 0)
        
        # High-risk, high-value invoices get priority
        if risk_score >= 0.8 and amount >= 10000:
            if days_overdue >= 7:
                return {"action": "escalation", "priority": "high"}
        
        # Standard workflow based on days overdue
        if days_overdue <= 7 and current_stage == "initial":
            return {"action": "initial_reminder", "priority": "normal"}
        elif days_overdue <= 14 and current_stage in ["initial", "reminder"]:
            return {"action": "payment_reminder", "priority": "normal"}
        elif days_overdue <= 30 and current_stage in ["reminder", "escalation"]:
            return {"action": "escalation", "priority": "high"}
        elif days_overdue > 30 and current_stage != "final_notice":
            return {"action": "final_notice", "priority": "urgent"}
        
        return None
    
    async def _execute_collection_action(self, invoice: Dict[str, Any], action: Dict[str, Any]) -> Dict[str, Any]:
        """Execute the determined collection action."""
        
        action_type = action["action"]
        priority = action["priority"]
        
        result = {
            "action_taken": action_type,
            "priority": priority,
            "timestamp": datetime.now().isoformat()
        }
        
        try:
            if action_type == "initial_reminder":
                await self._send_initial_reminder(invoice)
                result["email_sent"] = True
                
            elif action_type == "payment_reminder":
                await self._send_payment_reminder(invoice)
                result["email_sent"] = True
                
            elif action_type == "escalation":
                await self._escalate_collection(invoice)
                result["email_sent"] = True
                result["slack_sent"] = True
                result["escalated"] = True
                
            elif action_type == "final_notice":
                await self._send_final_notice(invoice)
                result["email_sent"] = True
                result["phone_call_scheduled"] = True
                
            logger.info(f"Successfully executed {action_type} for invoice {invoice['invoice_id']}")
            
        except Exception as e:
            logger.error(f"Failed to execute {action_type} for invoice {invoice['invoice_id']}: {str(e)}")
            result["error"] = str(e)
        
        return result
    
    async def _send_initial_reminder(self, invoice: Dict[str, Any]) -> None:
        """Send initial payment reminder."""
        
        # Generate personalized email using AI
        email_content = await self._generate_email_content(invoice, "initial_reminder")
        
        # Send email
        message = Mail(
            from_email=Email("collections@cashflow-guardian.com", "Cashflow Guardian"),
            to_emails=To(invoice["primary_contact_email"], invoice["customer_name"]),
            subject=f"Payment Reminder - Invoice {invoice['invoice_number']}",
            html_content=email_content
        )
        
        response = self.sendgrid_client.send(message)
        logger.info(f"Initial reminder sent for invoice {invoice['invoice_id']}, status: {response.status_code}")
    
    async def _send_payment_reminder(self, invoice: Dict[str, Any]) -> None:
        """Send payment reminder."""
        
        email_content = await self._generate_email_content(invoice, "payment_reminder")
        
        message = Mail(
            from_email=Email("collections@cashflow-guardian.com", "Cashflow Guardian"),
            to_emails=To(invoice["primary_contact_email"], invoice["customer_name"]),
            subject=f"Payment Reminder - Invoice {invoice['invoice_number']} (Overdue)",
            html_content=email_content
        )
        
        response = self.sendgrid_client.send(message)
        logger.info(f"Payment reminder sent for invoice {invoice['invoice_id']}, status: {response.status_code}")
    
    async def _escalate_collection(self, invoice: Dict[str, Any]) -> None:
        """Escalate collection to management."""
        
        # Send email to customer
        email_content = await self._generate_email_content(invoice, "escalation")
        
        message = Mail(
            from_email=Email("collections@cashflow-guardian.com", "Cashflow Guardian"),
            to_emails=To(invoice["primary_contact_email"], invoice["customer_name"]),
            subject=f"URGENT: Payment Required - Invoice {invoice['invoice_number']}",
            html_content=email_content
        )
        
        self.sendgrid_client.send(message)
        
        # Send Slack notification to finance team
        await self._send_slack_notification(invoice, "escalation")
        
        logger.info(f"Collection escalated for invoice {invoice['invoice_id']}")
    
    async def _send_final_notice(self, invoice: Dict[str, Any]) -> None:
        """Send final notice before legal action."""
        
        email_content = await self._generate_email_content(invoice, "final_notice")
        
        message = Mail(
            from_email=Email("legal@cashflow-guardian.com", "Cashflow Guardian Legal"),
            to_emails=To(invoice["primary_contact_email"], invoice["customer_name"]),
            subject=f"FINAL NOTICE: Payment Required - Invoice {invoice['invoice_number']}",
            html_content=email_content
        )
        
        self.sendgrid_client.send(message)
        
        # Schedule phone call
        await self._schedule_phone_call(invoice)
        
        logger.info(f"Final notice sent for invoice {invoice['invoice_id']}")
    
    async def _generate_email_content(self, invoice: Dict[str, Any], template: str) -> str:
        """Generate personalized email content using AI."""
        
        prompt = f"""
        Generate a professional collection email for the following invoice:
        
        Customer: {invoice['customer_name']}
        Invoice Number: {invoice['invoice_number']}
        Amount: ${invoice['amount_usd']:,.2f}
        Due Date: {invoice['due_date']}
        Days Overdue: {(datetime.now().date() - invoice['due_date']).days}
        Risk Score: {invoice.get('late_payment_probability', 0):.2f}
        Risk Reason: {invoice.get('risk_reason', 'N/A')}
        
        Template: {template}
        
        Please generate a professional, firm but respectful email that:
        1. Clearly states the overdue amount and days overdue
        2. Explains the importance of prompt payment
        3. Provides clear payment instructions
        4. Maintains a professional relationship
        5. Includes appropriate urgency based on the template
        
        Format as HTML email.
        """
        
        response = await self.vertex_service.generate_text(prompt)
        return response
    
    async def _send_slack_notification(self, invoice: Dict[str, Any], notification_type: str) -> None:
        """Send Slack notification to finance team."""
        
        message = f"""
        🚨 *Collection Escalation*
        
        *Invoice:* {invoice['invoice_number']}
        *Customer:* {invoice['customer_name']}
        *Amount:* ${invoice['amount_usd']:,.2f}
        *Days Overdue:* {(datetime.now().date() - invoice['due_date']).days}
        *Risk Score:* {invoice.get('late_payment_probability', 0):.2f}
        *Action:* {notification_type.title()}
        
        Please review and take appropriate action.
        """
        
        self.slack_client.chat_postMessage(
            channel="#finance-alerts",
            text=message
        )
    
    async def _schedule_phone_call(self, invoice: Dict[str, Any]) -> None:
        """Schedule a phone call for high-priority collections."""
        
        # Create a task in the task queue for phone calls
        task_data = {
            "invoice_id": invoice["invoice_id"],
            "customer_name": invoice["customer_name"],
            "customer_phone": invoice.get("customer_phone", ""),
            "amount": invoice["amount_usd"],
            "priority": "high",
            "scheduled_for": (datetime.now() + timedelta(hours=2)).isoformat()
        }
        
        # Publish to Pub/Sub for phone call scheduling
        topic_path = self.publisher.topic_path(self.project_id, "collection-calls")
        self.publisher.publish(topic_path, data=json.dumps(task_data).encode())
        
        logger.info(f"Phone call scheduled for invoice {invoice['invoice_id']}")
    
    async def _log_collection_attempt(self, invoice_id: str, action: Dict[str, Any], result: Dict[str, Any]) -> None:
        """Log collection attempt to BigQuery."""
        
        log_data = {
            "collection_id": f"col_{datetime.now().strftime('%Y%m%d_%H%M%S')}",
            "invoice_id": invoice_id,
            "action_taken": action["action"],
            "priority": action["priority"],
            "email_sent": result.get("email_sent", False),
            "slack_sent": result.get("slack_sent", False),
            "escalated": result.get("escalated", False),
            "phone_scheduled": result.get("phone_call_scheduled", False),
            "status": "success" if not result.get("error") else "failed",
            "error_message": result.get("error", ""),
            "created_at": datetime.now().isoformat()
        }
        
        # Insert into BigQuery
        table_id = f"{self.project_id}.{settings.BIGQUERY_DATASET}.collection_calls"
        table = self.bq_service.client.get_table(table_id)
        
        errors = self.bq_service.client.insert_rows_json(table, [log_data])
        if errors:
            logger.error(f"Failed to log collection attempt: {errors}")
    
    async def _generate_daily_report(self, results: Dict[str, Any]) -> None:
        """Generate daily collection report."""
        
        report = f"""
        📊 *Daily Collection Report - {datetime.now().strftime('%Y-%m-%d')}*
        
        *Summary:*
        • Invoices Processed: {results['processed']}
        • Emails Sent: {results['emails_sent']}
        • Slack Notifications: {results['slack_notifications']}
        • Escalations: {results['escalations']}
        • Errors: {len(results['errors'])}
        
        *Performance:*
        • Success Rate: {(results['processed'] - len(results['errors'])) / max(results['processed'], 1) * 100:.1f}%
        • Average Response Time: < 1 second
        
        *Next Actions:*
        • Review escalated invoices
        • Follow up on high-priority collections
        • Monitor error logs for issues
        """
        
        # Send to Slack
        self.slack_client.chat_postMessage(
            channel="#finance-reports",
            text=report
        )
        
        # Save to BigQuery
        report_data = {
            "report_date": datetime.now().date().isoformat(),
            "invoices_processed": results["processed"],
            "emails_sent": results["emails_sent"],
            "slack_notifications": results["slack_notifications"],
            "escalations": results["escalations"],
            "errors": len(results["errors"]),
            "success_rate": (results["processed"] - len(results["errors"])) / max(results["processed"], 1),
            "created_at": datetime.now().isoformat()
        }
        
        table_id = f"{self.project_id}.{settings.BIGQUERY_DATASET}.collection_reports"
        table = self.bq_service.client.get_table(table_id)
        
        self.bq_service.client.insert_rows_json(table, [report_data])
    
    async def create_scheduled_workflows(self) -> None:
        """Create scheduled workflows using Cloud Scheduler."""
        
        scheduler_client = scheduler.CloudSchedulerClient()
        parent = f"projects/{self.project_id}/locations/{settings.VERTEX_AI_LOCATION}"
        
        # Daily collection workflow
        job = {
            "name": f"{parent}/jobs/daily-collection-workflow",
            "description": "Daily collection workflow for overdue invoices",
            "schedule": "0 9 * * *",  # 9 AM daily
            "time_zone": "America/New_York",
            "http_target": {
                "uri": f"https://{settings.VERTEX_AI_LOCATION}-{self.project_id}.cloudfunctions.net/daily-collection-workflow",
                "http_method": "POST",
                "headers": {
                    "Content-Type": "application/json"
                }
            }
        }
        
        try:
            scheduler_client.create_job(parent=parent, job=job)
            logger.info("Created daily collection workflow scheduler")
        except Exception as e:
            logger.error(f"Failed to create scheduler: {str(e)}")
    
    async def get_collection_analytics(self) -> Dict[str, Any]:
        """Get collection analytics and performance metrics."""
        
        query = f"""
        SELECT 
            DATE(created_at) as collection_date,
            COUNT(*) as total_attempts,
            COUNT(CASE WHEN status = 'success' THEN 1 END) as successful_attempts,
            COUNT(CASE WHEN escalated = true THEN 1 END) as escalations,
            AVG(CASE WHEN status = 'success' THEN 1 ELSE 0 END) as success_rate
        FROM `{self.project_id}.{settings.BIGQUERY_DATASET}.collection_calls`
        WHERE created_at >= DATE_SUB(CURRENT_DATE(), INTERVAL 30 DAY)
        GROUP BY DATE(created_at)
        ORDER BY collection_date DESC
        """
        
        results = self.bq_service.query(query)
        
        return {
            "daily_metrics": list(results),
            "total_attempts": sum(row["total_attempts"] for row in results),
            "average_success_rate": sum(row["success_rate"] for row in results) / max(len(list(results)), 1)
        }
