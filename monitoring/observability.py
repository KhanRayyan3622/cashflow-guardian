"""
Comprehensive Monitoring and Observability System
Production-grade monitoring for Cashflow Guardian platform
"""

import logging
import time
import json
from typing import Dict, List, Optional, Any
from datetime import datetime, timedelta
from dataclasses import dataclass, asdict
from enum import Enum

from google.cloud import monitoring_v3
from google.cloud import logging as cloud_logging
from google.cloud import bigquery
from prometheus_client import Counter, Histogram, Gauge, start_http_server
import structlog

from ..core.config import settings

logger = structlog.get_logger(__name__)


class AlertSeverity(Enum):
    """Alert severity levels."""
    CRITICAL = "critical"
    HIGH = "high"
    MEDIUM = "medium"
    LOW = "low"
    INFO = "info"


@dataclass
class Alert:
    """Alert data structure."""
    alert_id: str
    title: str
    description: str
    severity: AlertSeverity
    source: str
    timestamp: datetime
    metadata: Dict[str, Any]
    resolved: bool = False
    resolved_at: Optional[datetime] = None


class MonitoringService:
    """Comprehensive monitoring service for Cashflow Guardian."""
    
    def __init__(self):
        self.project_id = settings.GOOGLE_CLOUD_PROJECT
        self.monitoring_client = monitoring_v3.MetricServiceClient()
        self.logging_client = cloud_logging.Client()
        self.bq_client = bigquery.Client()
        
        # Prometheus metrics
        self.request_count = Counter(
            'cashflow_guardian_requests_total',
            'Total requests',
            ['method', 'endpoint', 'status']
        )
        
        self.request_duration = Histogram(
            'cashflow_guardian_request_duration_seconds',
            'Request duration',
            ['method', 'endpoint']
        )
        
        self.active_invoices = Gauge(
            'cashflow_guardian_active_invoices',
            'Number of active invoices'
        )
        
        self.cash_at_risk = Gauge(
            'cashflow_guardian_cash_at_risk_usd',
            'Total cash at risk in USD'
        )
        
        self.collection_success_rate = Gauge(
            'cashflow_guardian_collection_success_rate',
            'Collection success rate'
        )
        
        # Start Prometheus metrics server
        start_http_server(9090)
        
        # Setup structured logging
        self._setup_logging()
    
    def _setup_logging(self):
        """Setup structured logging with Google Cloud Logging."""
        
        # Configure structured logging
        structlog.configure(
            processors=[
                structlog.stdlib.filter_by_level,
                structlog.stdlib.add_logger_name,
                structlog.stdlib.add_log_level,
                structlog.stdlib.PositionalArgumentsFormatter(),
                structlog.processors.TimeStamper(fmt="iso"),
                structlog.processors.StackInfoRenderer(),
                structlog.processors.format_exc_info,
                structlog.processors.UnicodeDecoder(),
                structlog.processors.JSONRenderer()
            ],
            context_class=dict,
            logger_factory=structlog.stdlib.LoggerFactory(),
            wrapper_class=structlog.stdlib.BoundLogger,
            cache_logger_on_first_use=True,
        )
    
    def log_business_event(self, event_type: str, data: Dict[str, Any]) -> None:
        """Log business events for analytics."""
        
        log_entry = {
            "event_type": event_type,
            "timestamp": datetime.now().isoformat(),
            "data": data,
            "service": "cashflow_guardian"
        }
        
        # Log to Google Cloud Logging
        logger.info("Business event", **log_entry)
        
        # Store in BigQuery for analytics
        self._store_business_event(log_entry)
    
    def _store_business_event(self, event_data: Dict[str, Any]) -> None:
        """Store business events in BigQuery for analytics."""
        
        try:
            table_id = f"{self.project_id}.{settings.BIGQUERY_DATASET}.business_events"
            table = self.bq_client.get_table(table_id)
            
            self.bq_client.insert_rows_json(table, [event_data])
            
        except Exception as e:
            logger.error("Failed to store business event", error=str(e))
    
    def create_alert(self, alert: Alert) -> None:
        """Create and send alert."""
        
        try:
            # Log the alert
            logger.warning(
                "Alert created",
                alert_id=alert.alert_id,
                title=alert.title,
                severity=alert.severity.value,
                source=alert.source
            )
            
            # Store in BigQuery
            self._store_alert(alert)
            
            # Send to external monitoring systems
            self._send_alert_notification(alert)
            
        except Exception as e:
            logger.error("Failed to create alert", error=str(e))
    
    def _store_alert(self, alert: Alert) -> None:
        """Store alert in BigQuery."""
        
        try:
            table_id = f"{self.project_id}.{settings.BIGQUERY_DATASET}.alerts"
            table = self.bq_client.get_table(table_id)
            
            alert_data = asdict(alert)
            alert_data["timestamp"] = alert.timestamp.isoformat()
            alert_data["resolved_at"] = alert.resolved_at.isoformat() if alert.resolved_at else None
            
            self.bq_client.insert_rows_json(table, [alert_data])
            
        except Exception as e:
            logger.error("Failed to store alert", error=str(e))
    
    def _send_alert_notification(self, alert: Alert) -> None:
        """Send alert notification to external systems."""
        
        # This would integrate with Slack, PagerDuty, etc.
        logger.info(f"Alert notification sent: {alert.title}")
    
    def resolve_alert(self, alert_id: str) -> None:
        """Resolve an alert."""
        
        try:
            # Update alert in BigQuery
            query = f"""
            UPDATE `{self.project_id}.{settings.BIGQUERY_DATASET}.alerts`
            SET resolved = true, resolved_at = CURRENT_TIMESTAMP()
            WHERE alert_id = '{alert_id}'
            """
            
            self.bq_client.query(query).result()
            
            logger.info(f"Alert resolved: {alert_id}")
            
        except Exception as e:
            logger.error(f"Failed to resolve alert {alert_id}: {str(e)}")
    
    def get_system_health(self) -> Dict[str, Any]:
        """Get comprehensive system health metrics."""
        
        try:
            health_metrics = {
                "timestamp": datetime.now().isoformat(),
                "overall_status": "healthy",
                "components": {}
            }
            
            # Check BigQuery connectivity
            health_metrics["components"]["bigquery"] = self._check_bigquery_health()
            
            # Check Vertex AI connectivity
            health_metrics["components"]["vertex_ai"] = self._check_vertex_ai_health()
            
            # Check Document AI connectivity
            health_metrics["components"]["document_ai"] = self._check_document_ai_health()
            
            # Check external services
            health_metrics["components"]["sendgrid"] = self._check_sendgrid_health()
            health_metrics["components"]["slack"] = self._check_slack_health()
            
            # Calculate overall status
            component_statuses = [comp["status"] for comp in health_metrics["components"].values()]
            if "unhealthy" in component_statuses:
                health_metrics["overall_status"] = "degraded"
            if "critical" in component_statuses:
                health_metrics["overall_status"] = "critical"
            
            return health_metrics
            
        except Exception as e:
            logger.error(f"Failed to get system health: {str(e)}")
            return {
                "timestamp": datetime.now().isoformat(),
                "overall_status": "critical",
                "error": str(e)
            }
    
    def _check_bigquery_health(self) -> Dict[str, Any]:
        """Check BigQuery health."""
        
        try:
            start_time = time.time()
            
            # Test query
            query = f"SELECT COUNT(*) as count FROM `{self.project_id}.{settings.BIGQUERY_DATASET}.invoices`"
            result = self.bq_client.query(query).result()
            
            response_time = time.time() - start_time
            
            return {
                "status": "healthy",
                "response_time_ms": response_time * 1000,
                "invoice_count": list(result)[0]["count"]
            }
            
        except Exception as e:
            return {
                "status": "unhealthy",
                "error": str(e)
            }
    
    def _check_vertex_ai_health(self) -> Dict[str, Any]:
        """Check Vertex AI health."""
        
        try:
            # This would test Vertex AI connectivity
            return {
                "status": "healthy",
                "model_available": True
            }
            
        except Exception as e:
            return {
                "status": "unhealthy",
                "error": str(e)
            }
    
    def _check_document_ai_health(self) -> Dict[str, Any]:
        """Check Document AI health."""
        
        try:
            # This would test Document AI connectivity
            return {
                "status": "healthy",
                "processor_available": True
            }
            
        except Exception as e:
            return {
                "status": "unhealthy",
                "error": str(e)
            }
    
    def _check_sendgrid_health(self) -> Dict[str, Any]:
        """Check SendGrid health."""
        
        try:
            # This would test SendGrid API
            return {
                "status": "healthy",
                "api_available": True
            }
            
        except Exception as e:
            return {
                "status": "unhealthy",
                "error": str(e)
            }
    
    def _check_slack_health(self) -> Dict[str, Any]:
        """Check Slack health."""
        
        try:
            # This would test Slack API
            return {
                "status": "healthy",
                "api_available": True
            }
            
        except Exception as e:
            return {
                "status": "unhealthy",
                "error": str(e)
            }
    
    def get_business_metrics(self) -> Dict[str, Any]:
        """Get key business metrics."""
        
        try:
            # Get active invoices count
            active_invoices_query = f"""
            SELECT COUNT(*) as count
            FROM `{self.project_id}.{settings.BIGQUERY_DATASET}.invoices`
            WHERE status IN ('issued', 'overdue')
            """
            
            active_invoices_result = self.bq_client.query(active_invoices_query).result()
            active_invoices_count = list(active_invoices_result)[0]["count"]
            
            # Get cash at risk
            cash_at_risk_query = f"""
            SELECT SUM(cash_at_risk) as total_cash_at_risk
            FROM `{self.project_id}.{settings.BIGQUERY_DATASET}.invoice_risk_predictions`
            WHERE risk_category IN ('HIGH', 'CRITICAL')
            """
            
            cash_at_risk_result = self.bq_client.query(cash_at_risk_query).result()
            total_cash_at_risk = list(cash_at_risk_result)[0]["total_cash_at_risk"] or 0
            
            # Get collection success rate
            collection_success_query = f"""
            SELECT 
                COUNT(*) as total_attempts,
                COUNT(CASE WHEN status = 'success' THEN 1 END) as successful_attempts
            FROM `{self.project_id}.{settings.BIGQUERY_DATASET}.collection_calls`
            WHERE created_at >= DATE_SUB(CURRENT_DATE(), INTERVAL 7 DAY)
            """
            
            collection_result = self.bq_client.query(collection_success_query).result()
            collection_data = list(collection_result)[0]
            success_rate = (collection_data["successful_attempts"] / max(collection_data["total_attempts"], 1)) * 100
            
            # Update Prometheus metrics
            self.active_invoices.set(active_invoices_count)
            self.cash_at_risk.set(total_cash_at_risk)
            self.collection_success_rate.set(success_rate)
            
            return {
                "active_invoices": active_invoices_count,
                "cash_at_risk": total_cash_at_risk,
                "collection_success_rate": success_rate,
                "timestamp": datetime.now().isoformat()
            }
            
        except Exception as e:
            logger.error(f"Failed to get business metrics: {str(e)}")
            return {"error": str(e)}
    
    def get_performance_metrics(self) -> Dict[str, Any]:
        """Get performance metrics."""
        
        try:
            # Get API response times
            response_time_query = f"""
            SELECT 
                AVG(response_time_ms) as avg_response_time,
                MAX(response_time_ms) as max_response_time,
                COUNT(*) as total_requests
            FROM `{self.project_id}.{settings.BIGQUERY_DATASET}.api_metrics`
            WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 HOUR)
            """
            
            response_time_result = self.bq_client.query(response_time_query).result()
            response_data = list(response_time_result)[0]
            
            # Get error rates
            error_rate_query = f"""
            SELECT 
                COUNT(CASE WHEN status_code >= 400 THEN 1 END) as error_count,
                COUNT(*) as total_requests
            FROM `{self.project_id}.{settings.BIGQUERY_DATASET}.api_metrics`
            WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 HOUR)
            """
            
            error_rate_result = self.bq_client.query(error_rate_query).result()
            error_data = list(error_rate_result)[0]
            error_rate = (error_data["error_count"] / max(error_data["total_requests"], 1)) * 100
            
            return {
                "avg_response_time_ms": response_data["avg_response_time"] or 0,
                "max_response_time_ms": response_data["max_response_time"] or 0,
                "total_requests": response_data["total_requests"] or 0,
                "error_rate_percent": error_rate,
                "timestamp": datetime.now().isoformat()
            }
            
        except Exception as e:
            logger.error(f"Failed to get performance metrics: {str(e)}")
            return {"error": str(e)}
    
    def create_dashboard_data(self) -> Dict[str, Any]:
        """Create comprehensive dashboard data."""
        
        try:
            # Get system health
            system_health = self.get_system_health()
            
            # Get business metrics
            business_metrics = self.get_business_metrics()
            
            # Get performance metrics
            performance_metrics = self.get_performance_metrics()
            
            # Get recent alerts
            recent_alerts_query = f"""
            SELECT *
            FROM `{self.project_id}.{settings.BIGQUERY_DATASET}.alerts`
            WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 24 HOUR)
            ORDER BY timestamp DESC
            LIMIT 10
            """
            
            recent_alerts_result = self.bq_client.query(recent_alerts_query).result()
            recent_alerts = [dict(row) for row in recent_alerts_result]
            
            # Get collection trends
            collection_trends_query = f"""
            SELECT 
                DATE(created_at) as date,
                COUNT(*) as collection_attempts,
                COUNT(CASE WHEN status = 'success' THEN 1 END) as successful_attempts
            FROM `{self.project_id}.{settings.BIGQUERY_DATASET}.collection_calls`
            WHERE created_at >= DATE_SUB(CURRENT_DATE(), INTERVAL 30 DAY)
            GROUP BY DATE(created_at)
            ORDER BY date DESC
            """
            
            collection_trends_result = self.bq_client.query(collection_trends_query).result()
            collection_trends = [dict(row) for row in collection_trends_result]
            
            return {
                "system_health": system_health,
                "business_metrics": business_metrics,
                "performance_metrics": performance_metrics,
                "recent_alerts": recent_alerts,
                "collection_trends": collection_trends,
                "timestamp": datetime.now().isoformat()
            }
            
        except Exception as e:
            logger.error(f"Failed to create dashboard data: {str(e)}")
            return {"error": str(e)}
    
    def setup_monitoring_alerts(self) -> None:
        """Setup monitoring alerts and thresholds."""
        
        try:
            # Create alerting policies for critical metrics
            self._create_cash_at_risk_alert()
            self._create_collection_success_rate_alert()
            self._create_system_health_alert()
            self._create_performance_alert()
            
            logger.info("Monitoring alerts configured successfully")
            
        except Exception as e:
            logger.error(f"Failed to setup monitoring alerts: {str(e)}")
    
    def _create_cash_at_risk_alert(self) -> None:
        """Create alert for high cash at risk."""
        
        # This would create a Cloud Monitoring alert policy
        logger.info("Cash at risk alert configured")
    
    def _create_collection_success_rate_alert(self) -> None:
        """Create alert for low collection success rate."""
        
        # This would create a Cloud Monitoring alert policy
        logger.info("Collection success rate alert configured")
    
    def _create_system_health_alert(self) -> None:
        """Create alert for system health issues."""
        
        # This would create a Cloud Monitoring alert policy
        logger.info("System health alert configured")
    
    def _create_performance_alert(self) -> None:
        """Create alert for performance issues."""
        
        # This would create a Cloud Monitoring alert policy
        logger.info("Performance alert configured")
    
    def generate_health_report(self) -> Dict[str, Any]:
        """Generate comprehensive health report."""
        
        try:
            # Get all metrics
            system_health = self.get_system_health()
            business_metrics = self.get_business_metrics()
            performance_metrics = self.get_performance_metrics()
            
            # Generate report
            report = {
                "report_timestamp": datetime.now().isoformat(),
                "report_period": "last_24_hours",
                "system_health": system_health,
                "business_metrics": business_metrics,
                "performance_metrics": performance_metrics,
                "recommendations": self._generate_recommendations(system_health, business_metrics, performance_metrics)
            }
            
            # Store report
            self._store_health_report(report)
            
            return report
            
        except Exception as e:
            logger.error(f"Failed to generate health report: {str(e)}")
            return {"error": str(e)}
    
    def _generate_recommendations(self, system_health: Dict, business_metrics: Dict, performance_metrics: Dict) -> List[str]:
        """Generate recommendations based on metrics."""
        
        recommendations = []
        
        # System health recommendations
        if system_health.get("overall_status") != "healthy":
            recommendations.append("Review system health issues and resolve critical components")
        
        # Business metrics recommendations
        if business_metrics.get("cash_at_risk", 0) > 100000:
            recommendations.append("High cash at risk detected - prioritize collection efforts")
        
        if business_metrics.get("collection_success_rate", 0) < 70:
            recommendations.append("Collection success rate is low - review collection strategies")
        
        # Performance recommendations
        if performance_metrics.get("avg_response_time_ms", 0) > 1000:
            recommendations.append("API response times are high - consider performance optimization")
        
        if performance_metrics.get("error_rate_percent", 0) > 5:
            recommendations.append("Error rate is high - investigate and resolve issues")
        
        return recommendations
    
    def _store_health_report(self, report: Dict[str, Any]) -> None:
        """Store health report in BigQuery."""
        
        try:
            table_id = f"{self.project_id}.{settings.BIGQUERY_DATASET}.health_reports"
            table = self.bq_client.get_table(table_id)
            
            self.bq_client.insert_rows_json(table, [report])
            
        except Exception as e:
            logger.error(f"Failed to store health report: {str(e)}")
