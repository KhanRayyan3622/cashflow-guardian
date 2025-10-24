"""
Document AI Service
Production-grade invoice processing and document extraction
"""

import os
import json
import logging
from typing import Dict, List, Optional, Any
from datetime import datetime
import base64

from google.cloud import documentai
from google.cloud import storage
from google.cloud import bigquery
from google.cloud.exceptions import NotFound

from ..core.config import settings

logger = logging.getLogger(__name__)


class DocumentAIService:
    """Service for processing invoices and documents using Document AI."""
    
    def __init__(self):
        self.project_id = settings.GOOGLE_CLOUD_PROJECT
        self.location = settings.DOCUMENT_AI_LOCATION
        self.processor_id = settings.DOCUMENT_AI_PROCESSOR_ID
        self.bucket_name = settings.CLOUD_STORAGE_BUCKET
        
        # Initialize clients
        self.documentai_client = documentai.DocumentProcessorServiceClient()
        self.storage_client = storage.Client()
        self.bq_client = bigquery.Client()
        
        # Processor name
        self.processor_name = f"projects/{self.project_id}/locations/{self.location}/processors/{self.processor_id}"
    
    def create_invoice_processor(self) -> str:
        """Create a Document AI processor for invoice processing."""
        
        try:
            # Check if processor already exists
            try:
                processor = self.documentai_client.get_processor(name=self.processor_name)
                logger.info(f"Processor already exists: {processor.name}")
                return processor.name
            except NotFound:
                pass
            
            # Create processor
            processor = documentai.Processor(
                display_name="Cashflow Guardian Invoice Processor",
                type_="INVOICE_PROCESSOR",
                location=self.location,
            )
            
            parent = f"projects/{self.project_id}/locations/{self.location}"
            processor = self.documentai_client.create_processor(
                parent=parent, processor=processor
            )
            
            logger.info(f"Created processor: {processor.name}")
            return processor.name
            
        except Exception as e:
            logger.error(f"Failed to create processor: {str(e)}")
            raise
    
    def process_invoice_document(self, gcs_input_uri: str) -> Dict[str, Any]:
        """Process a single invoice document."""
        
        try:
            # Configure the process request
            request = documentai.ProcessRequest(
                name=self.processor_name,
                raw_document=documentai.RawDocument(
                    content=base64.b64encode(b"").decode("utf-8"),
                    mime_type="application/pdf",
                    uri=gcs_input_uri
                )
            )
            
            # Process the document
            result = self.documentai_client.process_document(request=request)
            document = result.document
            
            # Extract structured data
            extracted_data = self._extract_invoice_data(document)
            
            logger.info(f"Successfully processed document: {gcs_input_uri}")
            return extracted_data
            
        except Exception as e:
            logger.error(f"Failed to process document {gcs_input_uri}: {str(e)}")
            raise
    
    def _extract_invoice_data(self, document: documentai.Document) -> Dict[str, Any]:
        """Extract structured data from processed document."""
        
        extracted_data = {
            "document_id": document.name,
            "confidence_score": document.confidence,
            "text": document.text,
            "entities": {},
            "tables": [],
            "form_fields": {},
            "invoice_data": {}
        }
        
        # Extract entities
        for entity in document.entities:
            entity_type = entity.type_
            entity_value = entity.mention_text
            confidence = entity.confidence
            
            extracted_data["entities"][entity_type] = {
                "value": entity_value,
                "confidence": confidence
            }
        
        # Extract tables
        for table in document.pages[0].tables:
            table_data = self._extract_table_data(table)
            extracted_data["tables"].append(table_data)
        
        # Extract form fields
        for form_field in document.pages[0].form_fields:
            field_name = form_field.field_name.text_anchor.content
            field_value = form_field.field_value.text_anchor.content
            confidence = form_field.field_value.confidence
            
            extracted_data["form_fields"][field_name] = {
                "value": field_value,
                "confidence": confidence
            }
        
        # Extract specific invoice data
        extracted_data["invoice_data"] = self._extract_invoice_specific_data(document)
        
        return extracted_data
    
    def _extract_table_data(self, table: documentai.Table) -> List[Dict[str, Any]]:
        """Extract data from table structures."""
        
        table_data = []
        
        for row in table.body_rows:
            row_data = []
            for cell in row.cells:
                cell_text = cell.layout.text_anchor.content
                row_data.append(cell_text)
            table_data.append(row_data)
        
        return table_data
    
    def _extract_invoice_specific_data(self, document: documentai.Document) -> Dict[str, Any]:
        """Extract invoice-specific data like amounts, dates, line items."""
        
        invoice_data = {}
        
        # Extract key invoice fields
        for entity in document.entities:
            if entity.type_ == "invoice_date":
                invoice_data["invoice_date"] = entity.mention_text
            elif entity.type_ == "due_date":
                invoice_data["due_date"] = entity.mention_text
            elif entity.type_ == "total_amount":
                invoice_data["total_amount"] = entity.mention_text
            elif entity.type_ == "supplier_name":
                invoice_data["supplier_name"] = entity.mention_text
            elif entity.type_ == "supplier_address":
                invoice_data["supplier_address"] = entity.mention_text
            elif entity.type_ == "invoice_number":
                invoice_data["invoice_number"] = entity.mention_text
        
        # Extract line items from tables
        line_items = []
        for table in document.pages[0].tables:
            if self._is_line_items_table(table):
                line_items.extend(self._extract_line_items(table))
        
        invoice_data["line_items"] = line_items
        
        return invoice_data
    
    def _is_line_items_table(self, table: documentai.Table) -> bool:
        """Determine if a table contains line items."""
        
        # Check if table has columns that look like line items
        if not table.header_rows:
            return False
        
        header_row = table.header_rows[0]
        header_text = " ".join([cell.layout.text_anchor.content for cell in header_row.cells])
        
        line_item_keywords = ["description", "item", "quantity", "price", "amount", "total"]
        return any(keyword in header_text.lower() for keyword in line_item_keywords)
    
    def _extract_line_items(self, table: documentai.Table) -> List[Dict[str, Any]]:
        """Extract line items from table."""
        
        line_items = []
        
        # Get header row
        if not table.header_rows:
            return line_items
        
        headers = [cell.layout.text_anchor.content for cell in table.header_rows[0].cells]
        
        # Process body rows
        for row in table.body_rows:
            row_data = {}
            for i, cell in enumerate(row.cells):
                if i < len(headers):
                    row_data[headers[i]] = cell.layout.text_anchor.content
            line_items.append(row_data)
        
        return line_items
    
    def save_processed_document(self, document_data: Dict[str, Any], gcs_uri: str) -> str:
        """Save processed document data to BigQuery."""
        
        try:
            # Prepare data for BigQuery
            invoice_data = document_data.get("invoice_data", {})
            
            # Generate invoice ID
            invoice_id = f"doc_{datetime.now().strftime('%Y%m%d_%H%M%S')}"
            
            # Prepare BigQuery row
            row_data = {
                "invoice_id": invoice_id,
                "document_uri": gcs_uri,
                "confidence_score": document_data.get("confidence_score", 0.0),
                "supplier_name": invoice_data.get("supplier_name", ""),
                "invoice_number": invoice_data.get("invoice_number", ""),
                "invoice_date": invoice_data.get("invoice_date", ""),
                "due_date": invoice_data.get("due_date", ""),
                "total_amount": self._parse_amount(invoice_data.get("total_amount", "0")),
                "currency": "USD",  # Default currency
                "line_items": json.dumps(invoice_data.get("line_items", [])),
                "raw_text": document_data.get("text", ""),
                "extracted_entities": json.dumps(document_data.get("entities", {})),
                "processed_at": datetime.now().isoformat(),
                "status": "processed"
            }
            
            # Insert into BigQuery
            table_id = f"{self.project_id}.{settings.BIGQUERY_DATASET}.processed_invoices"
            table = self.bq_client.get_table(table_id)
            
            errors = self.bq_client.insert_rows_json(table, [row_data])
            
            if errors:
                logger.error(f"Failed to insert processed document: {errors}")
                raise Exception(f"BigQuery insert failed: {errors}")
            
            logger.info(f"Successfully saved processed document: {invoice_id}")
            return invoice_id
            
        except Exception as e:
            logger.error(f"Failed to save processed document: {str(e)}")
            raise
    
    def _parse_amount(self, amount_str: str) -> float:
        """Parse amount string to float."""
        
        try:
            # Remove currency symbols and commas
            cleaned = amount_str.replace("$", "").replace(",", "").replace("USD", "").strip()
            return float(cleaned)
        except (ValueError, AttributeError):
            return 0.0
    
    def process_batch_documents(self, gcs_uris: List[str]) -> List[Dict[str, Any]]:
        """Process multiple documents in batch."""
        
        results = []
        
        for gcs_uri in gcs_uris:
            try:
                logger.info(f"Processing document: {gcs_uri}")
                
                # Process document
                document_data = self.process_invoice_document(gcs_uri)
                
                # Save to BigQuery
                invoice_id = self.save_processed_document(document_data, gcs_uri)
                
                results.append({
                    "gcs_uri": gcs_uri,
                    "invoice_id": invoice_id,
                    "status": "success",
                    "confidence_score": document_data.get("confidence_score", 0.0)
                })
                
            except Exception as e:
                logger.error(f"Failed to process document {gcs_uri}: {str(e)}")
                results.append({
                    "gcs_uri": gcs_uri,
                    "status": "error",
                    "error": str(e)
                })
        
        return results
    
    def get_processing_status(self, invoice_id: str) -> Dict[str, Any]:
        """Get processing status for a specific invoice."""
        
        try:
            query = f"""
            SELECT 
                invoice_id,
                document_uri,
                confidence_score,
                supplier_name,
                invoice_number,
                total_amount,
                status,
                processed_at
            FROM `{self.project_id}.{settings.BIGQUERY_DATASET}.processed_invoices`
            WHERE invoice_id = '{invoice_id}'
            """
            
            results = self.bq_client.query(query).result()
            row = list(results)[0] if results else None
            
            if row:
                return dict(row)
            else:
                return {"error": "Invoice not found"}
                
        except Exception as e:
            logger.error(f"Failed to get processing status: {str(e)}")
            return {"error": str(e)}
    
    def create_processing_workflow(self) -> str:
        """Create a Cloud Function workflow for automatic document processing."""
        
        workflow_code = '''
import functions_framework
from google.cloud import storage
from google.cloud import documentai
from google.cloud import bigquery
import json
import base64

@functions_framework.cloud_event
def process_invoice_document(cloud_event):
    """Cloud Function triggered by Cloud Storage events."""
    
    # Get file information from the event
    data = cloud_event.data
    bucket_name = data["bucket"]
    file_name = data["name"]
    
    # Only process PDF files
    if not file_name.lower().endswith('.pdf'):
        return
    
    # Initialize Document AI service
    documentai_client = documentai.DocumentProcessorServiceClient()
    bq_client = bigquery.Client()
    
    # Process the document
    gcs_uri = f"gs://{bucket_name}/{file_name}"
    
    # Your Document AI processing logic here
    # ... (implementation details)
    
    print(f"Processed document: {gcs_uri}")
        '''
        
        return workflow_code
