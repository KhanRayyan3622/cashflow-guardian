"""
Test suite for Cashflow Guardian Fivetran Connector

Tests the connector functionality including data validation,
CSV parsing, and record generation.
"""

import unittest
import tempfile
import os
import csv
from datetime import datetime, timezone
from unittest.mock import patch, MagicMock

# Import the connector (adjust path as needed)
import sys
sys.path.append(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from connector import CashflowConnector, Record

class TestCashflowConnector(unittest.TestCase):
    """Test cases for CashflowConnector class."""
    
    def setUp(self):
        """Set up test fixtures."""
        self.connector = CashflowConnector()
        self.temp_dir = tempfile.mkdtemp()
        
        # Create sample CSV files for testing
        self.create_sample_csvs()
    
    def tearDown(self):
        """Clean up test fixtures."""
        import shutil
        shutil.rmtree(self.temp_dir)
    
    def create_sample_csvs(self):
        """Create sample CSV files for testing."""
        # Create customers CSV
        customers_data = [
            ["customer_id", "name", "primary_contact_email", "terms_days", "created_ts"],
            ["cust_001", "Test Corp", "test@testcorp.com", "30", "2024-01-01T00:00:00Z"],
            ["cust_002", "Demo LLC", "demo@demollc.com", "45", "2024-01-02T00:00:00Z"]
        ]
        
        with open(os.path.join(self.temp_dir, "customers.csv"), "w", newline="") as f:
            writer = csv.writer(f)
            writer.writerows(customers_data)
        
        # Create invoices CSV
        invoices_data = [
            ["invoice_id", "customer_id", "invoice_number", "issue_date", "due_date", "amount_usd", "currency", "status", "created_ts"],
            ["inv_001", "cust_001", "INV-001", "2024-01-01", "2024-01-31", "1000.00", "USD", "issued", "2024-01-01T00:00:00Z"],
            ["inv_002", "cust_002", "INV-002", "2024-01-02", "2024-02-16", "2000.00", "USD", "issued", "2024-01-02T00:00:00Z"]
        ]
        
        with open(os.path.join(self.temp_dir, "invoice_export.csv"), "w", newline="") as f:
            writer = csv.writer(f)
            writer.writerows(invoices_data)
        
        # Create payments CSV
        payments_data = [
            ["payment_id", "invoice_id", "amount_usd", "payment_date", "payment_method", "created_ts"],
            ["pay_001", "inv_001", "1000.00", "2024-01-31", "bank", "2024-01-31T00:00:00Z"]
        ]
        
        with open(os.path.join(self.temp_dir, "payments.csv"), "w", newline="") as f:
            writer = csv.writer(f)
            writer.writerows(payments_data)
    
    def test_check_csv_source(self):
        """Test check method with CSV source."""
        config = {
            "source_type": "csv",
            "csv_path": self.temp_dir
        }
        
        result = self.connector.check(config)
        self.assertTrue(result["ok"])
        self.assertIn("csv", result["message"])
    
    def test_check_missing_csv_path(self):
        """Test check method with missing CSV path."""
        config = {
            "source_type": "csv",
            "csv_path": "/nonexistent/path"
        }
        
        result = self.connector.check(config)
        self.assertFalse(result["ok"])
        self.assertIn("not found", result["error"])
    
    def test_discover_schema(self):
        """Test discover method returns correct schema."""
        config = {}
        schema = self.connector.discover(config)
        
        # Check that schema has expected tables
        table_names = [table.name for table in schema.tables]
        self.assertIn("customers", table_names)
        self.assertIn("invoices", table_names)
        self.assertIn("payments", table_names)
        
        # Check customers table structure
        customers_table = next(table for table in schema.tables if table.name == "customers")
        column_names = [col.name for col in customers_table.columns]
        self.assertIn("customer_id", column_names)
        self.assertIn("name", column_names)
        self.assertIn("primary_contact_email", column_names)
    
    def test_read_csv_files(self):
        """Test read method with CSV files."""
        config = {
            "source_type": "csv",
            "csv_path": self.temp_dir
        }
        state = {}
        
        records, updated_state = self.connector.read(config, state)
        
        # Check that records were generated
        self.assertGreater(len(records), 0)
        
        # Check that state was updated
        self.assertIn("last_ts", updated_state)
        
        # Check record types
        record_tables = [record.table for record in records]
        self.assertIn("customers", record_tables)
        self.assertIn("invoices", record_tables)
        self.assertIn("payments", record_tables)
    
    def test_clean_row_data_customers(self):
        """Test _clean_row_data method for customers table."""
        row = {
            "customer_id": "cust_001",
            "name": "Test Corp",
            "primary_contact_email": "test@testcorp.com",
            "terms_days": "30",
            "created_ts": "2024-01-01T00:00:00Z"
        }
        
        clean_data = self.connector._clean_row_data(row, "customers")
        
        self.assertEqual(clean_data["customer_id"], "cust_001")
        self.assertEqual(clean_data["name"], "Test Corp")
        self.assertEqual(clean_data["primary_contact_email"], "test@testcorp.com")
        self.assertEqual(clean_data["terms_days"], 30)
    
    def test_clean_row_data_invoices(self):
        """Test _clean_row_data method for invoices table."""
        row = {
            "invoice_id": "inv_001",
            "customer_id": "cust_001",
            "invoice_number": "INV-001",
            "issue_date": "2024-01-01",
            "due_date": "2024-01-31",
            "amount_usd": "1000.00",
            "currency": "USD",
            "status": "issued",
            "created_ts": "2024-01-01T00:00:00Z"
        }
        
        clean_data = self.connector._clean_row_data(row, "invoices")
        
        self.assertEqual(clean_data["invoice_id"], "inv_001")
        self.assertEqual(clean_data["customer_id"], "cust_001")
        self.assertEqual(clean_data["amount_usd"], 1000.0)
        self.assertEqual(clean_data["currency"], "USD")
        self.assertEqual(clean_data["source"], "csv")
    
    def test_clean_row_data_payments(self):
        """Test _clean_row_data method for payments table."""
        row = {
            "payment_id": "pay_001",
            "invoice_id": "inv_001",
            "amount_usd": "1000.00",
            "payment_date": "2024-01-31",
            "payment_method": "bank",
            "created_ts": "2024-01-31T00:00:00Z"
        }
        
        clean_data = self.connector._clean_row_data(row, "payments")
        
        self.assertEqual(clean_data["payment_id"], "pay_001")
        self.assertEqual(clean_data["invoice_id"], "inv_001")
        self.assertEqual(clean_data["amount_usd"], 1000.0)
        self.assertEqual(clean_data["payment_method"], "bank")
    
    def test_record_creation(self):
        """Test Record object creation."""
        record = Record(
            table="customers",
            data={
                "customer_id": "cust_001",
                "name": "Test Corp",
                "primary_contact_email": "test@testcorp.com",
                "terms_days": 30,
                "created_ts": "2024-01-01T00:00:00Z"
            }
        )
        
        self.assertEqual(record.table, "customers")
        self.assertIn("customer_id", record.data)
        self.assertEqual(record.data["customer_id"], "cust_001")
    
    def test_error_handling(self):
        """Test error handling in read method."""
        config = {
            "source_type": "csv",
            "csv_path": "/nonexistent/path"
        }
        state = {}
        
        # Should not raise exception, should return empty records
        records, updated_state = self.connector.read(config, state)
        self.assertEqual(len(records), 0)
        self.assertIn("last_ts", updated_state)
    
    def test_state_management(self):
        """Test state management for incremental sync."""
        config = {
            "source_type": "csv",
            "csv_path": self.temp_dir
        }
        
        # First read
        state = {}
        records1, state1 = self.connector.read(config, state)
        
        # Second read with updated state
        records2, state2 = self.connector.read(config, state1)
        
        # State should be updated
        self.assertNotEqual(state1.get("last_ts"), state2.get("last_ts"))
    
    def test_csv_parsing_edge_cases(self):
        """Test CSV parsing with edge cases."""
        # Create CSV with missing values
        edge_case_data = [
            ["customer_id", "name", "primary_contact_email", "terms_days", "created_ts"],
            ["cust_003", "", "test@test.com", "", "2024-01-03T00:00:00Z"]
        ]
        
        edge_case_file = os.path.join(self.temp_dir, "edge_case.csv")
        with open(edge_case_file, "w", newline="") as f:
            writer = csv.writer(f)
            writer.writerows(edge_case_data)
        
        # Test parsing edge case
        records = self.connector._parse_csv_to_records(edge_case_file, "customers")
        self.assertGreater(len(records), 0)
        
        # Check that empty values are handled
        record_data = records[0].data
        self.assertEqual(record_data["name"], "")
        self.assertEqual(record_data["terms_days"], 30)  # Default value


class TestHelperFunctions(unittest.TestCase):
    """Test cases for helper functions."""
    
    def test_list_files_from_source(self):
        """Test list_files_from_source function."""
        from connector import list_files_from_source
        
        # Create temporary directory with CSV files
        import tempfile
        temp_dir = tempfile.mkdtemp()
        
        try:
            # Create a CSV file
            csv_file = os.path.join(temp_dir, "test.csv")
            with open(csv_file, "w") as f:
                f.write("test,data\n1,2\n")
            
            config = {
                "source_type": "csv",
                "csv_path": temp_dir
            }
            
            files = list_files_from_source(config)
            self.assertIn(csv_file, files)
            
        finally:
            import shutil
            shutil.rmtree(temp_dir)
    
    def test_generate_id_from_filename(self):
        """Test generate_id_from_filename function."""
        from connector import generate_id_from_filename
        
        self.assertEqual(generate_id_from_filename("test/file.pdf"), "test_file")
        self.assertEqual(generate_id_from_filename("simple.csv"), "simple")
        self.assertEqual(generate_id_from_filename("path/to/file.txt"), "path_to_file")


if __name__ == "__main__":
    unittest.main()
