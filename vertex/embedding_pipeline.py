"""
Cashflow Guardian Embedding Pipeline

Generates embeddings for financial documents to enable RAG (Retrieval Augmented Generation)
in the AI agent. This includes invoice text, customer communications, and contract terms.
"""

import os
import json
from typing import List, Dict, Any
from datetime import datetime, timezone
from google.cloud import aiplatform
from google.cloud import bigquery
from google.cloud.aiplatform.gapic.schema import predict
import vertexai
from vertexai.language_models import TextEmbeddingModel

class EmbeddingPipeline:
    """
    Pipeline for generating and storing embeddings for financial documents.
    """
    
    def __init__(self, project_id: str, location: str = "us-central1"):
        """
        Initialize the embedding pipeline.
        
        Args:
            project_id: Google Cloud project ID
            location: Vertex AI location
        """
        self.project_id = project_id
        self.location = location
        
        # Initialize Vertex AI
        vertexai.init(project=project_id, location=location)
        
        # Initialize BigQuery client
        self.bq_client = bigquery.Client(project=project_id)
        
        # Initialize embedding model
        self.embedding_model = TextEmbeddingModel.from_pretrained("textembedding-gecko@001")
        
        # Dataset and table references
        self.dataset_id = "cashflow_guardian"
        self.embeddings_table = f"{project_id}.{self.dataset_id}.embeddings"
    
    def generate_invoice_embeddings(self) -> None:
        """
        Generate embeddings for invoice documents.
        """
        print("🔄 Generating invoice embeddings...")
        
        # Query invoices that need embeddings
        query = f"""
        SELECT 
            i.invoice_id,
            i.invoice_number,
            i.amount_usd,
            i.due_date,
            i.status,
            c.name as customer_name,
            c.primary_contact_email,
            CONCAT(
                'Invoice ', i.invoice_number, 
                ' for ', c.name, 
                ' amount $', CAST(i.amount_usd AS STRING),
                ' due ', CAST(i.due_date AS STRING),
                ' status: ', i.status
            ) as text_content
        FROM `{self.project_id}.{self.dataset_id}.invoices` i
        LEFT JOIN `{self.project_id}.{self.dataset_id}.customers` c 
            ON i.customer_id = c.customer_id
        WHERE i.status IN ('issued', 'overdue')
        AND NOT EXISTS (
            SELECT 1 FROM `{self.embeddings_table}` e 
            WHERE e.doc_id = CONCAT('invoice_', i.invoice_id)
        )
        """
        
        query_job = self.bq_client.query(query)
        results = query_job.result()
        
        embeddings_to_insert = []
        
        for row in results:
            try:
                # Generate embedding
                embedding = self.embedding_model.get_embeddings([row.text_content])[0].values
                
                embeddings_to_insert.append({
                    "doc_id": f"invoice_{row.invoice_id}",
                    "text": row.text_content,
                    "embedding": embedding,
                    "doc_type": "invoice",
                    "created_ts": datetime.now(timezone.utc).isoformat()
                })
                
            except Exception as e:
                print(f"Error generating embedding for invoice {row.invoice_id}: {str(e)}")
                continue
        
        # Insert embeddings into BigQuery
        if embeddings_to_insert:
            self._insert_embeddings(embeddings_to_insert)
            print(f"✅ Generated {len(embeddings_to_insert)} invoice embeddings")
    
    def generate_customer_embeddings(self) -> None:
        """
        Generate embeddings for customer information and payment history.
        """
        print("🔄 Generating customer embeddings...")
        
        # Query customer data for embeddings
        query = f"""
        SELECT 
            c.customer_id,
            c.name,
            c.primary_contact_email,
            c.terms_days,
            COUNT(DISTINCT i.invoice_id) as total_invoices,
            SUM(i.amount_usd) as total_invoiced,
            AVG(DATE_DIFF(p.payment_date, i.due_date, DAY)) as avg_days_to_pay,
            COUNT(CASE WHEN DATE_DIFF(p.payment_date, i.due_date, DAY) > 0 THEN 1 END) as late_payments,
            CONCAT(
                'Customer: ', c.name,
                ' Email: ', c.primary_contact_email,
                ' Terms: ', CAST(c.terms_days AS STRING), ' days',
                ' Total Invoices: ', CAST(COUNT(DISTINCT i.invoice_id) AS STRING),
                ' Total Amount: $', CAST(SUM(i.amount_usd) AS STRING),
                ' Avg Days to Pay: ', CAST(AVG(DATE_DIFF(p.payment_date, i.due_date, DAY)) AS STRING),
                ' Late Payments: ', CAST(COUNT(CASE WHEN DATE_DIFF(p.payment_date, i.due_date, DAY) > 0 THEN 1 END) AS STRING)
            ) as text_content
        FROM `{self.project_id}.{self.dataset_id}.customers` c
        LEFT JOIN `{self.project_id}.{self.dataset_id}.invoices` i ON c.customer_id = i.customer_id
        LEFT JOIN `{self.project_id}.{self.dataset_id}.payments` p ON i.invoice_id = p.invoice_id
        GROUP BY c.customer_id, c.name, c.primary_contact_email, c.terms_days
        HAVING NOT EXISTS (
            SELECT 1 FROM `{self.embeddings_table}` e 
            WHERE e.doc_id = CONCAT('customer_', c.customer_id)
        )
        """
        
        query_job = self.bq_client.query(query)
        results = query_job.result()
        
        embeddings_to_insert = []
        
        for row in results:
            try:
                # Generate embedding
                embedding = self.embedding_model.get_embeddings([row.text_content])[0].values
                
                embeddings_to_insert.append({
                    "doc_id": f"customer_{row.customer_id}",
                    "text": row.text_content,
                    "embedding": embedding,
                    "doc_type": "customer",
                    "created_ts": datetime.now(timezone.utc).isoformat()
                })
                
            except Exception as e:
                print(f"Error generating embedding for customer {row.customer_id}: {str(e)}")
                continue
        
        # Insert embeddings into BigQuery
        if embeddings_to_insert:
            self._insert_embeddings(embeddings_to_insert)
            print(f"✅ Generated {len(embeddings_to_insert)} customer embeddings")
    
    def generate_risk_embeddings(self) -> None:
        """
        Generate embeddings for risk analysis and predictions.
        """
        print("🔄 Generating risk embeddings...")
        
        # Query risk data for embeddings
        query = f"""
        SELECT 
            ir.invoice_id,
            ir.late_payment_prob,
            ir.risk_reason,
            i.amount_usd,
            i.due_date,
            c.name as customer_name,
            CONCAT(
                'Risk Analysis for Invoice ', i.invoice_number,
                ' Customer: ', c.name,
                ' Amount: $', CAST(i.amount_usd AS STRING),
                ' Due Date: ', CAST(i.due_date AS STRING),
                ' Risk Score: ', CAST(ir.late_payment_prob AS STRING),
                ' Risk Reason: ', ir.risk_reason
            ) as text_content
        FROM `{self.project_id}.{self.dataset_id}.invoice_risk` ir
        LEFT JOIN `{self.project_id}.{self.dataset_id}.invoices` i ON ir.invoice_id = i.invoice_id
        LEFT JOIN `{self.project_id}.{self.dataset_id}.customers` c ON i.customer_id = c.customer_id
        WHERE ir.late_payment_prob > 0.3
        AND NOT EXISTS (
            SELECT 1 FROM `{self.embeddings_table}` e 
            WHERE e.doc_id = CONCAT('risk_', ir.invoice_id)
        )
        """
        
        query_job = self.bq_client.query(query)
        results = query_job.result()
        
        embeddings_to_insert = []
        
        for row in results:
            try:
                # Generate embedding
                embedding = self.embedding_model.get_embeddings([row.text_content])[0].values
                
                embeddings_to_insert.append({
                    "doc_id": f"risk_{row.invoice_id}",
                    "text": row.text_content,
                    "embedding": embedding,
                    "doc_type": "risk",
                    "created_ts": datetime.now(timezone.utc).isoformat()
                })
                
            except Exception as e:
                print(f"Error generating embedding for risk {row.invoice_id}: {str(e)}")
                continue
        
        # Insert embeddings into BigQuery
        if embeddings_to_insert:
            self._insert_embeddings(embeddings_to_insert)
            print(f"✅ Generated {len(embeddings_to_insert)} risk embeddings")
    
    def _insert_embeddings(self, embeddings: List[Dict[str, Any]]) -> None:
        """
        Insert embeddings into BigQuery.
        
        Args:
            embeddings: List of embedding dictionaries to insert
        """
        try:
            table = self.bq_client.get_table(self.embeddings_table)
            errors = self.bq_client.insert_rows_json(table, embeddings)
            
            if errors:
                print(f"❌ Error inserting embeddings: {errors}")
            else:
                print(f"✅ Successfully inserted {len(embeddings)} embeddings")
                
        except Exception as e:
            print(f"❌ Error inserting embeddings: {str(e)}")
    
    def run_full_pipeline(self) -> None:
        """
        Run the complete embedding pipeline.
        """
        print("🚀 Starting Cashflow Guardian Embedding Pipeline...")
        print(f"Project: {self.project_id}")
        print(f"Location: {self.location}")
        print(f"Dataset: {self.dataset_id}")
        print("=" * 50)
        
        try:
            # Generate all types of embeddings
            self.generate_invoice_embeddings()
            self.generate_customer_embeddings()
            self.generate_risk_embeddings()
            
            print("=" * 50)
            print("✅ Embedding pipeline completed successfully!")
            
            # Show summary
            self._show_embedding_summary()
            
        except Exception as e:
            print(f"❌ Error in embedding pipeline: {str(e)}")
            raise
    
    def _show_embedding_summary(self) -> None:
        """
        Show summary of embeddings in the database.
        """
        try:
            query = f"""
            SELECT 
                doc_type,
                COUNT(*) as count
            FROM `{self.embeddings_table}`
            GROUP BY doc_type
            ORDER BY doc_type
            """
            
            query_job = self.bq_client.query(query)
            results = query_job.result()
            
            print("\n📊 Embedding Summary:")
            print("=" * 30)
            for row in results:
                print(f"{row.doc_type.title()}: {row.count} embeddings")
                
        except Exception as e:
            print(f"Error showing summary: {str(e)}")


def main():
    """
    Main function to run the embedding pipeline.
    """
    project_id = os.getenv("PROJECT_ID", "your-gcp-project-id")
    
    if project_id == "your-gcp-project-id":
        print("❌ Please set PROJECT_ID environment variable")
        return
    
    pipeline = EmbeddingPipeline(project_id)
    pipeline.run_full_pipeline()


if __name__ == "__main__":
    main()
