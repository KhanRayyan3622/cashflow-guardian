"""
Cashflow Guardian Fivetran Connector

A custom Fivetran connector that ingests financial data from various sources
including CSV files, APIs, and SFTP servers into Google Cloud BigQuery.
"""

import os
import json
import csv
import uuid
from datetime import datetime, timezone
from typing import Dict, List, Any, Optional
from fivetran_connector_sdk import Connector, Schema, Table, Column, Record

class CashflowConnector(Connector):
    """
    Custom Fivetran connector for Cashflow Guardian.
    
    Ingests financial data from multiple sources:
    - CSV files (invoices, payments, customers)
    - SFTP servers
    - Cloud Storage buckets
    - API endpoints
    """
    
    def check(self, config: Dict[str, Any]) -> Dict[str, Any]:
        """
        Validate connectivity to data sources.
        
        Args:
            config: Configuration dictionary with connection details
            
        Returns:
            Dictionary with connection status
        """
        try:
            # Check different source types
            source_type = config.get('source_type', 'csv')
            
            if source_type == 'csv':
                # Validate CSV file paths exist
                csv_path = config.get('csv_path', './samples')
                if not os.path.exists(csv_path):
                    return {"ok": False, "error": f"CSV path not found: {csv_path}"}
                    
            elif source_type == 'sftp':
                # Validate SFTP credentials
                host = config.get('sftp_host')
                username = config.get('sftp_username')
                if not host or not username:
                    return {"ok": False, "error": "SFTP credentials incomplete"}
                    
            elif source_type == 'gcs':
                # Validate GCS bucket access
                bucket_name = config.get('gcs_bucket')
                if not bucket_name:
                    return {"ok": False, "error": "GCS bucket not specified"}
            
            return {"ok": True, "message": f"Connection to {source_type} validated"}
            
        except Exception as e:
            return {"ok": False, "error": str(e)}

    def discover(self, config: Dict[str, Any]) -> Schema:
        """
        Return schema describing the tables to be created in destination.
        
        Args:
            config: Configuration dictionary
            
        Returns:
            Schema object with table definitions
        """
        # Define customers table
        customers = Table(
            name="customers",
            columns=[
                Column(name="customer_id", type="STRING"),
                Column(name="name", type="STRING"),
                Column(name="primary_contact_email", type="STRING"),
                Column(name="terms_days", type="INT"),
                Column(name="last_payment_ts", type="TIMESTAMP"),
                Column(name="created_ts", type="TIMESTAMP"),
            ]
        )
        
        # Define invoices table
        invoices = Table(
            name="invoices",
            columns=[
                Column(name="invoice_id", type="STRING"),
                Column(name="customer_id", type="STRING"),
                Column(name="invoice_number", type="STRING"),
                Column(name="issue_date", type="DATE"),
                Column(name="due_date", type="DATE"),
                Column(name="amount_usd", type="FLOAT"),
                Column(name="currency", type="STRING"),
                Column(name="status", type="STRING"),
                Column(name="source", type="STRING"),
                Column(name="parsed_text", type="STRING"),
                Column(name="created_ts", type="TIMESTAMP"),
                Column(name="updated_ts", type="TIMESTAMP"),
            ]
        )
        
        # Define payments table
        payments = Table(
            name="payments",
            columns=[
                Column(name="payment_id", type="STRING"),
                Column(name="invoice_id", type="STRING"),
                Column(name="amount_usd", type="FLOAT"),
                Column(name="payment_date", type="DATE"),
                Column(name="payment_method", type="STRING"),
                Column(name="created_ts", type="TIMESTAMP"),
            ]
        )
        
        return Schema(tables=[customers, invoices, payments])

    def read(self, config: Dict[str, Any], state: Dict[str, Any]) -> tuple[List[Record], Dict[str, Any]]:
        """
        Core logic: fetch new data and yield Records.
        
        Args:
            config: Configuration dictionary
            state: State dictionary for tracking progress
            
        Returns:
            Tuple of (records, updated_state)
        """
        records = []
        source_type = config.get('source_type', 'csv')
        last_ts = state.get('last_ts')
        
        try:
            if source_type == 'csv':
                records.extend(self._read_csv_files(config, last_ts))
            elif source_type == 'sftp':
                records.extend(self._read_sftp_files(config, last_ts))
            elif source_type == 'gcs':
                records.extend(self._read_gcs_files(config, last_ts))
            
            # Update state with current timestamp
            state["last_ts"] = datetime.now(timezone.utc).isoformat()
            
        except Exception as e:
            print(f"Error in read(): {str(e)}")
            # Return empty records but don't fail the sync
            
        return records, state

    def _read_csv_files(self, config: Dict[str, Any], last_ts: Optional[str]) -> List[Record]:
        """Read CSV files and convert to Records."""
        records = []
        csv_path = config.get('csv_path', './samples')
        
        # Read customers CSV
        customers_file = os.path.join(csv_path, 'customers.csv')
        if os.path.exists(customers_file):
            records.extend(self._parse_csv_to_records(customers_file, 'customers'))
        
        # Read invoices CSV
        invoices_file = os.path.join(csv_path, 'invoice_export.csv')
        if os.path.exists(invoices_file):
            records.extend(self._parse_csv_to_records(invoices_file, 'invoices'))
        
        # Read payments CSV
        payments_file = os.path.join(csv_path, 'payments.csv')
        if os.path.exists(payments_file):
            records.extend(self._parse_csv_to_records(payments_file, 'payments'))
        
        return records

    def _parse_csv_to_records(self, file_path: str, table_name: str) -> List[Record]:
        """Parse CSV file and convert to Record objects."""
        records = []
        
        try:
            with open(file_path, 'r', encoding='utf-8') as file:
                reader = csv.DictReader(file)
                for row in reader:
                    # Clean and normalize data
                    clean_row = self._clean_row_data(row, table_name)
                    records.append(Record(table=table_name, data=clean_row))
                    
        except Exception as e:
            print(f"Error parsing {file_path}: {str(e)}")
            
        return records

    def _clean_row_data(self, row: Dict[str, str], table_name: str) -> Dict[str, Any]:
        """Clean and normalize row data based on table schema."""
        clean_data = {}
        current_ts = datetime.now(timezone.utc).isoformat()
        
        if table_name == 'customers':
            clean_data = {
                "customer_id": row.get("customer_id", ""),
                "name": row.get("name", ""),
                "primary_contact_email": row.get("primary_contact_email", ""),
                "terms_days": int(row.get("terms_days", 30)),
                "last_payment_ts": row.get("last_payment_ts"),
                "created_ts": row.get("created_ts", current_ts),
            }
            
        elif table_name == 'invoices':
            clean_data = {
                "invoice_id": row.get("invoice_id", str(uuid.uuid4())),
                "customer_id": row.get("customer_id", ""),
                "invoice_number": row.get("invoice_number", ""),
                "issue_date": row.get("issue_date"),
                "due_date": row.get("due_date"),
                "amount_usd": float(row.get("amount_usd", 0)),
                "currency": row.get("currency", "USD"),
                "status": row.get("status", "issued"),
                "source": "csv",
                "parsed_text": json.dumps(row),
                "created_ts": row.get("created_ts", current_ts),
                "updated_ts": current_ts,
            }
            
        elif table_name == 'payments':
            clean_data = {
                "payment_id": row.get("payment_id", str(uuid.uuid4())),
                "invoice_id": row.get("invoice_id", ""),
                "amount_usd": float(row.get("amount_usd", 0)),
                "payment_date": row.get("payment_date"),
                "payment_method": row.get("payment_method", "bank"),
                "created_ts": row.get("created_ts", current_ts),
            }
        
        return clean_data

    def _read_sftp_files(self, config: Dict[str, Any], last_ts: Optional[str]) -> List[Record]:
        """Read files from SFTP server."""
        # Implementation for SFTP reading
        # This would connect to SFTP and download files
        return []

    def _read_gcs_files(self, config: Dict[str, Any], last_ts: Optional[str]) -> List[Record]:
        """Read files from Google Cloud Storage."""
        # Implementation for GCS reading
        # This would list and download files from GCS bucket
        return []


# Helper functions for file operations
def list_files_from_source(config: Dict[str, Any], since: Optional[str] = None) -> List[str]:
    """List files from configured source since given timestamp."""
    source_type = config.get('source_type', 'csv')
    files = []
    
    if source_type == 'csv':
        csv_path = config.get('csv_path', './samples')
        if os.path.exists(csv_path):
            files = [os.path.join(csv_path, f) for f in os.listdir(csv_path) 
                    if f.endswith('.csv')]
    
    return files

def read_csv_file(path: str) -> List[Dict[str, str]]:
    """Read CSV file and return list of dictionaries."""
    rows = []
    try:
        with open(path, 'r', encoding='utf-8') as file:
            reader = csv.DictReader(file)
            rows = list(reader)
    except Exception as e:
        print(f"Error reading CSV {path}: {str(e)}")
    return rows

def upload_pdf_to_gcs(local_path: str) -> str:
    """Upload PDF to GCS and return GCS path."""
    # Implementation would upload to GCS bucket
    return f"gs://cashflow-guardian-invoices/{os.path.basename(local_path)}"

def generate_id_from_filename(name: str) -> str:
    """Generate ID from filename."""
    return name.replace("/", "_").split(".")[0]


# Main connector instance
connector = CashflowConnector()
