"""
Advanced Risk Prediction Models
Production-grade ML models for late payment prediction and cash flow forecasting
"""

import pandas as pd
import numpy as np
from typing import Dict, List, Tuple, Optional
from datetime import datetime, timedelta
import logging

from google.cloud import bigquery
from google.cloud import aiplatform
from vertexai.preview.language_models import TextGenerationModel
import vertexai

from ..core.config import settings
from ..core.database import get_bigquery_client

logger = logging.getLogger(__name__)


class RiskPredictionModel:
    """Advanced risk prediction model using BigQuery ML and Vertex AI."""
    
    def __init__(self):
        self.bq_client = get_bigquery_client()
        self.project_id = settings.GOOGLE_CLOUD_PROJECT
        self.dataset_id = settings.BIGQUERY_DATASET
        self.model_name = "invoice_risk_model"
        
        # Initialize Vertex AI
        vertexai.init(project=self.project_id, location=settings.VERTEX_AI_LOCATION)
        self.llm_model = TextGenerationModel.from_pretrained(settings.VERTEX_AI_MODEL)
    
    def create_training_features(self) -> str:
        """Create comprehensive training features for risk prediction."""
        
        feature_query = f"""
        CREATE OR REPLACE TABLE `{self.project_id}.{self.dataset_id}.training_features` AS
        WITH customer_metrics AS (
            SELECT 
                customer_id,
                COUNT(DISTINCT invoice_id) as total_invoices,
                AVG(amount_usd) as avg_invoice_amount,
                AVG(DATE_DIFF(payment_date, due_date, DAY)) as avg_days_to_pay,
                COUNT(CASE WHEN DATE_DIFF(payment_date, due_date, DAY) > 0 THEN 1 END) as late_payments,
                COUNT(CASE WHEN DATE_DIFF(payment_date, due_date, DAY) <= 0 THEN 1 END) as on_time_payments,
                STDDEV(DATE_DIFF(payment_date, due_date, DAY)) as payment_volatility,
                MAX(payment_date) as last_payment_date,
                DATE_DIFF(CURRENT_DATE(), MAX(payment_date), DAY) as days_since_last_payment
            FROM `{self.project_id}.{self.dataset_id}.invoices` i
            LEFT JOIN `{self.project_id}.{self.dataset_id}.payments` p ON i.invoice_id = p.invoice_id
            GROUP BY customer_id
        ),
        
        invoice_features AS (
            SELECT 
                i.invoice_id,
                i.customer_id,
                i.amount_usd,
                i.currency,
                DATE_DIFF(i.due_date, i.issue_date, DAY) as payment_terms_days,
                DATE_DIFF(CURRENT_DATE(), i.issue_date, DAY) as invoice_age_days,
                DATE_DIFF(i.due_date, CURRENT_DATE(), DAY) as days_until_due,
                CASE 
                    WHEN i.due_date < CURRENT_DATE() THEN DATE_DIFF(CURRENT_DATE(), i.due_date, DAY)
                    ELSE 0 
                END as days_overdue,
                EXTRACT(DAYOFWEEK FROM i.due_date) as due_day_of_week,
                EXTRACT(MONTH FROM i.due_date) as due_month,
                CASE 
                    WHEN EXTRACT(MONTH FROM i.due_date) IN (11, 12, 1) THEN 1 
                    ELSE 0 
                END as holiday_season,
                CASE 
                    WHEN EXTRACT(DAYOFWEEK FROM i.due_date) IN (1, 7) THEN 1 
                    ELSE 0 
                END as weekend_due,
                -- Customer features
                cm.total_invoices,
                cm.avg_invoice_amount,
                cm.avg_days_to_pay,
                cm.late_payments,
                cm.on_time_payments,
                cm.payment_volatility,
                cm.days_since_last_payment,
                -- Calculated ratios
                SAFE_DIVIDE(cm.late_payments, cm.total_invoices) as late_payment_rate,
                SAFE_DIVIDE(i.amount_usd, cm.avg_invoice_amount) as amount_vs_avg_ratio,
                -- Risk indicators
                CASE WHEN cm.avg_days_to_pay > 30 THEN 1 ELSE 0 END as historically_slow_payer,
                CASE WHEN cm.payment_volatility > 15 THEN 1 ELSE 0 END as inconsistent_payer,
                CASE WHEN cm.days_since_last_payment > 60 THEN 1 ELSE 0 END as inactive_customer,
                -- Target variable
                CASE 
                    WHEN p.payment_date IS NULL AND i.due_date < CURRENT_DATE() THEN 1
                    WHEN p.payment_date IS NOT NULL AND DATE_DIFF(p.payment_date, i.due_date, DAY) > 0 THEN 1
                    ELSE 0
                END as is_late
            FROM `{self.project_id}.{self.dataset_id}.invoices` i
            LEFT JOIN `{self.project_id}.{self.dataset_id}.payments` p ON i.invoice_id = p.invoice_id
            LEFT JOIN customer_metrics cm ON i.customer_id = cm.customer_id
            WHERE i.status IN ('issued', 'overdue')
        )
        
        SELECT * FROM invoice_features
        """
        
        return feature_query
    
    def train_risk_model(self) -> str:
        """Train BigQuery ML model for risk prediction."""
        
        training_query = f"""
        CREATE OR REPLACE MODEL `{self.project_id}.{self.dataset_id}.{self.model_name}`
        OPTIONS(
            model_type='LOGISTIC_REG',
            input_label_cols=['is_late'],
            auto_class_weights=true,
            data_split_method='AUTO_SPLIT',
            data_split_eval_fraction=0.2,
            enable_global_explain=true
        ) AS
        SELECT
            -- Invoice features
            amount_usd,
            payment_terms_days,
            invoice_age_days,
            days_until_due,
            days_overdue,
            due_day_of_week,
            due_month,
            holiday_season,
            weekend_due,
            
            -- Customer behavior features
            total_invoices,
            avg_invoice_amount,
            avg_days_to_pay,
            late_payments,
            on_time_payments,
            payment_volatility,
            days_since_last_payment,
            late_payment_rate,
            amount_vs_avg_ratio,
            
            -- Risk indicators
            historically_slow_payer,
            inconsistent_payer,
            inactive_customer,
            
            -- Target variable
            is_late
        FROM `{self.project_id}.{self.dataset_id}.training_features`
        WHERE is_late IS NOT NULL
        """
        
        return training_query
    
    def generate_predictions(self) -> str:
        """Generate risk predictions for all invoices."""
        
        prediction_query = f"""
        CREATE OR REPLACE TABLE `{self.project_id}.{self.dataset_id}.invoice_risk_predictions` AS
        SELECT
            invoice_id,
            customer_id,
            amount_usd,
            due_date,
            days_overdue,
            predicted_is_late,
            predicted_is_late_probs[OFFSET(1)] as late_payment_probability,
            -- Risk categories
            CASE 
                WHEN predicted_is_late_probs[OFFSET(1)] >= 0.8 THEN 'CRITICAL'
                WHEN predicted_is_late_probs[OFFSET(1)] >= 0.6 THEN 'HIGH'
                WHEN predicted_is_late_probs[OFFSET(1)] >= 0.4 THEN 'MEDIUM'
                WHEN predicted_is_late_probs[OFFSET(1)] >= 0.2 THEN 'LOW'
                ELSE 'MINIMAL'
            END as risk_category,
            -- Risk reasons
            CASE 
                WHEN days_overdue > 30 THEN 'Significantly overdue'
                WHEN days_overdue > 0 THEN 'Past due date'
                WHEN days_until_due < 7 THEN 'Due soon'
                WHEN historically_slow_payer = 1 THEN 'Historically slow payer'
                WHEN inconsistent_payer = 1 THEN 'Inconsistent payment history'
                WHEN inactive_customer = 1 THEN 'Inactive customer'
                WHEN amount_vs_avg_ratio > 2 THEN 'Unusually large amount'
                ELSE 'Low risk factors'
            END as risk_reason,
            -- Cash at risk
            amount_usd * predicted_is_late_probs[OFFSET(1)] as cash_at_risk,
            CURRENT_TIMESTAMP() as prediction_timestamp
        FROM ML.PREDICT(
            MODEL `{self.project_id}.{self.dataset_id}.{self.model_name}`,
            (
                SELECT * FROM `{self.project_id}.{self.dataset_id}.training_features`
                WHERE is_late IS NULL OR is_late = 0
            )
        )
        ORDER BY cash_at_risk DESC
        """
        
        return prediction_query
    
    def get_model_evaluation(self) -> str:
        """Get model evaluation metrics."""
        
        evaluation_query = f"""
        SELECT
            accuracy,
            precision,
            recall,
            f1_score,
            log_loss,
            roc_auc
        FROM ML.EVALUATE(
            MODEL `{self.project_id}.{self.dataset_id}.{self.model_name}`,
            (
                SELECT * FROM `{self.project_id}.{self.dataset_id}.training_features`
                WHERE is_late IS NOT NULL
            )
        )
        """
        
        return evaluation_query
    
    def train_and_deploy(self) -> Dict:
        """Train model and deploy predictions."""
        
        try:
            logger.info("Starting model training pipeline")
            
            # 1. Create training features
            logger.info("Creating training features")
            self.bq_client.query(self.create_training_features()).result()
            
            # 2. Train the model
            logger.info("Training risk prediction model")
            self.bq_client.query(self.train_risk_model()).result()
            
            # 3. Generate predictions
            logger.info("Generating risk predictions")
            self.bq_client.query(self.generate_predictions()).result()
            
            # 4. Get model evaluation
            logger.info("Evaluating model performance")
            eval_results = self.bq_client.query(self.get_model_evaluation()).result()
            evaluation = list(eval_results)[0] if eval_results else {}
            
            logger.info("Model training completed successfully", evaluation=evaluation)
            
            return {
                "status": "success",
                "model_name": self.model_name,
                "evaluation": dict(evaluation),
                "timestamp": datetime.now().isoformat()
            }
            
        except Exception as e:
            logger.error("Model training failed", error=str(e))
            raise


class CashFlowForecastingModel:
    """Advanced cash flow forecasting using time series analysis."""
    
    def __init__(self):
        self.bq_client = get_bigquery_client()
        self.project_id = settings.GOOGLE_CLOUD_PROJECT
        self.dataset_id = settings.BIGQUERY_DATASET
    
    def create_forecast_features(self) -> str:
        """Create features for cash flow forecasting."""
        
        forecast_query = f"""
        CREATE OR REPLACE TABLE `{self.project_id}.{self.dataset_id}.forecast_features` AS
        WITH daily_cash_flow AS (
            SELECT 
                DATE(payment_date) as payment_date,
                SUM(amount_usd) as daily_collections,
                COUNT(DISTINCT invoice_id) as invoices_paid,
                AVG(DATE_DIFF(payment_date, due_date, DAY)) as avg_payment_delay
            FROM `{self.project_id}.{self.dataset_id}.payments`
            WHERE payment_date >= DATE_SUB(CURRENT_DATE(), INTERVAL 90 DAY)
            GROUP BY DATE(payment_date)
        ),
        
        invoice_pipeline AS (
            SELECT 
                DATE(due_date) as due_date,
                SUM(amount_usd) as expected_collections,
                COUNT(DISTINCT invoice_id) as invoices_due,
                AVG(ir.late_payment_probability) as avg_risk_score
            FROM `{self.project_id}.{self.dataset_id}.invoices` i
            LEFT JOIN `{self.project_id}.{self.dataset_id}.invoice_risk_predictions` ir 
                ON i.invoice_id = ir.invoice_id
            WHERE i.status IN ('issued', 'overdue')
            GROUP BY DATE(due_date)
        ),
        
        weekly_aggregates AS (
            SELECT 
                DATE_TRUNC(payment_date, WEEK) as week_start,
                SUM(daily_collections) as weekly_collections,
                AVG(daily_collections) as avg_daily_collections,
                STDDEV(daily_collections) as collection_volatility,
                COUNT(DISTINCT payment_date) as active_days
            FROM daily_cash_flow
            GROUP BY DATE_TRUNC(payment_date, WEEK)
        )
        
        SELECT 
            w.week_start,
            w.weekly_collections,
            w.avg_daily_collections,
            w.collection_volatility,
            w.active_days,
            -- Rolling averages
            AVG(w.weekly_collections) OVER (
                ORDER BY w.week_start 
                ROWS BETWEEN 3 PRECEDING AND CURRENT ROW
            ) as rolling_4week_avg,
            -- Trend indicators
            CASE 
                WHEN w.weekly_collections > LAG(w.weekly_collections, 1) OVER (ORDER BY w.week_start) 
                THEN 1 ELSE 0 
            END as week_over_week_growth,
            -- Seasonal patterns
            EXTRACT(MONTH FROM w.week_start) as month,
            EXTRACT(QUARTER FROM w.week_start) as quarter,
            CASE 
                WHEN EXTRACT(MONTH FROM w.week_start) IN (11, 12, 1) THEN 1 
                ELSE 0 
            END as holiday_season
        FROM weekly_aggregates w
        ORDER BY w.week_start
        """
        
        return forecast_query
    
    def generate_forecast(self, days_ahead: int = 30) -> str:
        """Generate cash flow forecast for specified days ahead."""
        
        forecast_query = f"""
        CREATE OR REPLACE TABLE `{self.project_id}.{self.dataset_id}.cash_flow_forecast` AS
        WITH forecast_periods AS (
            SELECT 
                DATE_ADD(CURRENT_DATE(), INTERVAL day_offset DAY) as forecast_date,
                day_offset
            FROM UNNEST(GENERATE_ARRAY(1, {days_ahead})) as day_offset
        ),
        
        base_forecast AS (
            SELECT 
                fp.forecast_date,
                fp.day_offset,
                -- Base forecast using historical averages
                COALESCE(ff.rolling_4week_avg, ff.avg_daily_collections) as base_daily_collections,
                -- Adjust for seasonal patterns
                CASE 
                    WHEN EXTRACT(MONTH FROM fp.forecast_date) IN (11, 12, 1) 
                    THEN COALESCE(ff.rolling_4week_avg, ff.avg_daily_collections) * 1.2
                    ELSE COALESCE(ff.rolling_4week_avg, ff.avg_daily_collections)
                END as seasonal_adjusted_collections,
                -- Confidence intervals
                COALESCE(ff.collection_volatility, 0) as volatility,
                -- Risk factors
                CASE 
                    WHEN fp.day_offset <= 7 THEN 0.9
                    WHEN fp.day_offset <= 14 THEN 0.8
                    WHEN fp.day_offset <= 30 THEN 0.7
                    ELSE 0.5
                END as confidence_level
            FROM forecast_periods fp
            CROSS JOIN (
                SELECT 
                    AVG(rolling_4week_avg) as rolling_4week_avg,
                    AVG(avg_daily_collections) as avg_daily_collections,
                    AVG(collection_volatility) as collection_volatility
                FROM `{self.project_id}.{self.dataset_id}.forecast_features`
            ) ff
        )
        
        SELECT 
            forecast_date,
            day_offset,
            base_daily_collections,
            seasonal_adjusted_collections as predicted_collections,
            -- Confidence intervals
            seasonal_adjusted_collections - (volatility * 1.96) as lower_bound,
            seasonal_adjusted_collections + (volatility * 1.96) as upper_bound,
            confidence_level,
            -- Cumulative forecast
            SUM(seasonal_adjusted_collections) OVER (
                ORDER BY forecast_date 
                ROWS UNBOUNDED PRECEDING
            ) as cumulative_forecast
        FROM base_forecast
        ORDER BY forecast_date
        """
        
        return forecast_query
    
    def generate_forecast(self) -> Dict:
        """Generate comprehensive cash flow forecast."""
        
        try:
            logger.info("Starting cash flow forecasting")
            
            # 1. Create forecast features
            logger.info("Creating forecast features")
            self.bq_client.query(self.create_forecast_features()).result()
            
            # 2. Generate 30-day forecast
            logger.info("Generating 30-day cash flow forecast")
            self.bq_client.query(self.generate_forecast(30)).result()
            
            # 3. Generate 90-day forecast
            logger.info("Generating 90-day cash flow forecast")
            self.bq_client.query(self.generate_forecast(90)).result()
            
            logger.info("Cash flow forecasting completed successfully")
            
            return {
                "status": "success",
                "forecast_periods": [30, 90],
                "timestamp": datetime.now().isoformat()
            }
            
        except Exception as e:
            logger.error("Cash flow forecasting failed", error=str(e))
            raise


class AIInsightsGenerator:
    """Generate AI-powered insights using Vertex AI."""
    
    def __init__(self):
        self.llm_model = TextGenerationModel.from_pretrained(settings.VERTEX_AI_MODEL)
        self.bq_client = get_bigquery_client()
        self.project_id = settings.GOOGLE_CLOUD_PROJECT
        self.dataset_id = settings.BIGQUERY_DATASET
    
    def generate_risk_insights(self) -> str:
        """Generate AI insights about risk patterns."""
        
        insights_query = f"""
        SELECT 
            risk_category,
            COUNT(*) as invoice_count,
            SUM(amount_usd) as total_amount,
            AVG(late_payment_probability) as avg_risk_score,
            SUM(cash_at_risk) as total_cash_at_risk,
            -- Top risk factors
            STRING_AGG(DISTINCT risk_reason, ', ' LIMIT 3) as common_risk_factors
        FROM `{self.project_id}.{self.dataset_id}.invoice_risk_predictions`
        GROUP BY risk_category
        ORDER BY total_cash_at_risk DESC
        """
        
        return insights_query
    
    def generate_ai_insights(self, query: str) -> str:
        """Generate AI insights using Vertex AI."""
        
        # Get data context
        insights_data = self.bq_client.query(self.generate_risk_insights()).result()
        data_context = "\n".join([str(row) for row in insights_data])
        
        # Create prompt for AI analysis
        prompt = f"""
        You are a financial intelligence AI analyzing cash flow risk data for SMBs.
        
        Data Context:
        {data_context}
        
        User Query: {query}
        
        Please provide:
        1. Key insights and patterns
        2. Risk assessment and recommendations
        3. Actionable next steps
        4. Business impact analysis
        
        Format your response in a clear, professional manner suitable for finance teams.
        """
        
        # Generate AI response
        response = self.llm_model.predict(
            prompt,
            max_output_tokens=1024,
            temperature=0.3,
            top_p=0.8,
            top_k=40
        )
        
        return response.text
    
    def generate_collection_strategy(self, customer_id: str) -> str:
        """Generate personalized collection strategy for a customer."""
        
        customer_query = f"""
        SELECT 
            c.name,
            c.primary_contact_email,
            c.terms_days,
            COUNT(DISTINCT i.invoice_id) as total_invoices,
            SUM(i.amount_usd) as total_outstanding,
            AVG(ir.late_payment_probability) as avg_risk_score,
            MAX(i.due_date) as latest_due_date,
            STRING_AGG(DISTINCT ir.risk_reason, ', ') as risk_factors
        FROM `{self.project_id}.{self.dataset_id}.customers` c
        LEFT JOIN `{self.project_id}.{self.dataset_id}.invoices` i ON c.customer_id = i.customer_id
        LEFT JOIN `{self.project_id}.{self.dataset_id}.invoice_risk_predictions` ir ON i.invoice_id = ir.invoice_id
        WHERE c.customer_id = '{customer_id}'
        GROUP BY c.customer_id, c.name, c.primary_contact_email, c.terms_days
        """
        
        customer_data = self.bq_client.query(customer_query).result()
        if not customer_data:
            return "Customer not found"
        
        customer_info = list(customer_data)[0]
        
        prompt = f"""
        Generate a personalized collection strategy for:
        
        Customer: {customer_info.name}
        Email: {customer_info.primary_contact_email}
        Terms: {customer_info.terms_days} days
        Total Outstanding: ${customer_info.total_outstanding:,.2f}
        Risk Score: {customer_info.avg_risk_score:.2f}
        Risk Factors: {customer_info.risk_factors}
        
        Provide:
        1. Recommended communication approach
        2. Optimal timing for follow-ups
        3. Specific messaging suggestions
        4. Escalation strategy if needed
        5. Relationship preservation tactics
        """
        
        response = self.llm_model.predict(
            prompt,
            max_output_tokens=1024,
            temperature=0.4,
            top_p=0.8,
            top_k=40
        )
        
        return response.text
