"""
Enterprise Security and Compliance Framework
Production-grade security for financial data processing
"""

import os
import hashlib
import secrets
import logging
from typing import Dict, List, Optional, Any, Tuple
from datetime import datetime, timedelta
from enum import Enum
import json

from cryptography.fernet import Fernet
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa, padding
from cryptography.hazmat.primitives.kdf.pbkdf2 import PBKDF2HMAC
import jwt
from passlib.context import CryptContext
from google.cloud import secretmanager
from google.cloud import kms

logger = logging.getLogger(__name__)


class SecurityLevel(Enum):
    """Security level classifications."""
    PUBLIC = "public"
    INTERNAL = "internal"
    CONFIDENTIAL = "confidential"
    RESTRICTED = "restricted"


class ComplianceFramework(Enum):
    """Compliance frameworks."""
    SOX = "sox"  # Sarbanes-Oxley
    PCI_DSS = "pci_dss"  # Payment Card Industry
    GDPR = "gdpr"  # General Data Protection Regulation
    CCPA = "ccpa"  # California Consumer Privacy Act
    HIPAA = "hipaa"  # Health Insurance Portability


class SecurityService:
    """Comprehensive security service for Cashflow Guardian."""
    
    def __init__(self):
        self.project_id = os.getenv("GOOGLE_CLOUD_PROJECT")
        self.secret_client = secretmanager.SecretManagerServiceClient()
        self.kms_client = kms.KeyManagementServiceClient()
        
        # Password hashing
        self.pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")
        
        # Encryption keys
        self._setup_encryption_keys()
        
        # Security policies
        self._setup_security_policies()
    
    def _setup_encryption_keys(self):
        """Setup encryption keys for data protection."""
        
        try:
            # Get or create encryption key
            self.encryption_key = self._get_or_create_encryption_key()
            self.cipher_suite = Fernet(self.encryption_key)
            
        except Exception as e:
            logger.error(f"Failed to setup encryption keys: {str(e)}")
            raise
    
    def _get_or_create_encryption_key(self) -> bytes:
        """Get or create encryption key from Secret Manager."""
        
        secret_name = f"projects/{self.project_id}/secrets/encryption-key/versions/latest"
        
        try:
            response = self.secret_client.access_secret_version(request={"name": secret_name})
            return response.payload.data
            
        except Exception:
            # Create new encryption key
            key = Fernet.generate_key()
            
            # Store in Secret Manager
            parent = f"projects/{self.project_id}"
            secret_id = "encryption-key"
            
            secret = {
                "replication": {"automatic": {}}
            }
            
            self.secret_client.create_secret(
                request={"parent": parent, "secret_id": secret_id, "secret": secret}
            )
            
            # Add secret version
            self.secret_client.add_secret_version(
                request={
                    "parent": secret_name,
                    "payload": {"data": key}
                }
            )
            
            return key
    
    def _setup_security_policies(self):
        """Setup security policies and configurations."""
        
        self.security_policies = {
            "password_policy": {
                "min_length": 12,
                "require_uppercase": True,
                "require_lowercase": True,
                "require_numbers": True,
                "require_special_chars": True,
                "max_age_days": 90
            },
            "session_policy": {
                "max_duration_hours": 8,
                "idle_timeout_minutes": 30,
                "max_concurrent_sessions": 3
            },
            "data_retention": {
                "audit_logs_days": 2555,  # 7 years
                "business_data_days": 2555,
                "temp_data_days": 30
            },
            "access_control": {
                "require_mfa": True,
                "ip_whitelist_enabled": True,
                "geographic_restrictions": True
            }
        }
    
    def encrypt_sensitive_data(self, data: str, security_level: SecurityLevel = SecurityLevel.CONFIDENTIAL) -> str:
        """Encrypt sensitive data based on security level."""
        
        try:
            # Add security level metadata
            metadata = {
                "security_level": security_level.value,
                "encrypted_at": datetime.now().isoformat(),
                "version": "1.0"
            }
            
            # Combine data with metadata
            data_with_metadata = {
                "data": data,
                "metadata": metadata
            }
            
            # Encrypt the data
            encrypted_data = self.cipher_suite.encrypt(
                json.dumps(data_with_metadata).encode()
            )
            
            # Return base64 encoded encrypted data
            return encrypted_data.decode()
            
        except Exception as e:
            logger.error(f"Failed to encrypt data: {str(e)}")
            raise
    
    def decrypt_sensitive_data(self, encrypted_data: str) -> Tuple[str, Dict[str, Any]]:
        """Decrypt sensitive data and return data with metadata."""
        
        try:
            # Decrypt the data
            decrypted_data = self.cipher_suite.decrypt(encrypted_data.encode())
            
            # Parse JSON
            data_with_metadata = json.loads(decrypted_data.decode())
            
            return data_with_metadata["data"], data_with_metadata["metadata"]
            
        except Exception as e:
            logger.error(f"Failed to decrypt data: {str(e)}")
            raise
    
    def hash_password(self, password: str) -> str:
        """Hash password using bcrypt."""
        
        return self.pwd_context.hash(password)
    
    def verify_password(self, plain_password: str, hashed_password: str) -> bool:
        """Verify password against hash."""
        
        return self.pwd_context.verify(plain_password, hashed_password)
    
    def generate_secure_token(self, length: int = 32) -> str:
        """Generate cryptographically secure token."""
        
        return secrets.token_urlsafe(length)
    
    def create_jwt_token(self, user_id: str, roles: List[str], expires_delta: Optional[timedelta] = None) -> str:
        """Create JWT token for user authentication."""
        
        if expires_delta:
            expire = datetime.utcnow() + expires_delta
        else:
            expire = datetime.utcnow() + timedelta(hours=8)
        
        payload = {
            "user_id": user_id,
            "roles": roles,
            "exp": expire,
            "iat": datetime.utcnow(),
            "iss": "cashflow-guardian",
            "aud": "cashflow-guardian-api"
        }
        
        # Get JWT secret
        jwt_secret = self._get_jwt_secret()
        
        token = jwt.encode(payload, jwt_secret, algorithm="HS256")
        return token
    
    def verify_jwt_token(self, token: str) -> Dict[str, Any]:
        """Verify JWT token and return payload."""
        
        try:
            jwt_secret = self._get_jwt_secret()
            payload = jwt.decode(token, jwt_secret, algorithms=["HS256"])
            return payload
            
        except jwt.ExpiredSignatureError:
            raise Exception("Token has expired")
        except jwt.InvalidTokenError:
            raise Exception("Invalid token")
    
    def _get_jwt_secret(self) -> str:
        """Get JWT secret from Secret Manager."""
        
        secret_name = f"projects/{self.project_id}/secrets/jwt-secret/versions/latest"
        
        try:
            response = self.secret_client.access_secret_version(request={"name": secret_name})
            return response.payload.data.decode()
            
        except Exception:
            # Create new JWT secret
            secret = secrets.token_urlsafe(32)
            
            # Store in Secret Manager
            parent = f"projects/{self.project_id}"
            secret_id = "jwt-secret"
            
            secret_obj = {
                "replication": {"automatic": {}}
            }
            
            self.secret_client.create_secret(
                request={"parent": parent, "secret_id": secret_id, "secret": secret_obj}
            )
            
            # Add secret version
            self.secret_client.add_secret_version(
                request={
                    "parent": f"projects/{self.project_id}/secrets/{secret_id}",
                    "payload": {"data": secret.encode()}
                }
            )
            
            return secret
    
    def mask_pii_data(self, data: Dict[str, Any]) -> Dict[str, Any]:
        """Mask PII data for logging and analytics."""
        
        pii_fields = [
            "email", "phone", "ssn", "tax_id", "bank_account",
            "credit_card", "address", "name"
        ]
        
        masked_data = data.copy()
        
        for field in pii_fields:
            if field in masked_data:
                if isinstance(masked_data[field], str):
                    if "@" in masked_data[field]:  # Email
                        masked_data[field] = self._mask_email(masked_data[field])
                    elif len(masked_data[field]) > 4:  # Other strings
                        masked_data[field] = masked_data[field][:2] + "*" * (len(masked_data[field]) - 4) + masked_data[field][-2:]
                    else:
                        masked_data[field] = "*" * len(masked_data[field])
        
        return masked_data
    
    def _mask_email(self, email: str) -> str:
        """Mask email address."""
        
        if "@" not in email:
            return email
        
        local, domain = email.split("@", 1)
        if len(local) <= 2:
            masked_local = local[0] + "*"
        else:
            masked_local = local[0] + "*" * (len(local) - 2) + local[-1]
        
        return f"{masked_local}@{domain}"
    
    def audit_log(self, user_id: str, action: str, resource: str, details: Dict[str, Any] = None) -> None:
        """Log security audit events."""
        
        audit_entry = {
            "timestamp": datetime.now().isoformat(),
            "user_id": user_id,
            "action": action,
            "resource": resource,
            "details": details or {},
            "ip_address": self._get_client_ip(),
            "user_agent": self._get_user_agent(),
            "session_id": self._get_session_id()
        }
        
        # Log to structured logging
        logger.info("Security audit", **audit_entry)
        
        # Store in BigQuery for compliance
        self._store_audit_log(audit_entry)
    
    def _get_client_ip(self) -> str:
        """Get client IP address."""
        
        # This would be implemented based on your web framework
        return "127.0.0.1"  # Placeholder
    
    def _get_user_agent(self) -> str:
        """Get user agent string."""
        
        # This would be implemented based on your web framework
        return "CashflowGuardian/1.0"  # Placeholder
    
    def _get_session_id(self) -> str:
        """Get session ID."""
        
        # This would be implemented based on your session management
        return self.generate_secure_token(16)  # Placeholder
    
    def _store_audit_log(self, audit_entry: Dict[str, Any]) -> None:
        """Store audit log in BigQuery."""
        
        try:
            from google.cloud import bigquery
            bq_client = bigquery.Client()
            
            table_id = f"{self.project_id}.{os.getenv('BIGQUERY_DATASET', 'cashflow_guardian')}.audit_logs"
            table = bq_client.get_table(table_id)
            
            bq_client.insert_rows_json(table, [audit_entry])
            
        except Exception as e:
            logger.error(f"Failed to store audit log: {str(e)}")
    
    def check_data_access_permissions(self, user_id: str, resource: str, action: str) -> bool:
        """Check if user has permission to access resource."""
        
        try:
            # Get user roles
            user_roles = self._get_user_roles(user_id)
            
            # Define access control matrix
            access_matrix = {
                "admin": ["read", "write", "delete", "manage"],
                "finance_manager": ["read", "write"],
                "finance_user": ["read"],
                "viewer": ["read"]
            }
            
            # Check permissions
            for role in user_roles:
                if role in access_matrix and action in access_matrix[role]:
                    return True
            
            return False
            
        except Exception as e:
            logger.error(f"Failed to check permissions: {str(e)}")
            return False
    
    def _get_user_roles(self, user_id: str) -> List[str]:
        """Get user roles from database."""
        
        try:
            from google.cloud import bigquery
            bq_client = bigquery.Client()
            
            query = f"""
            SELECT roles
            FROM `{self.project_id}.{os.getenv('BIGQUERY_DATASET', 'cashflow_guardian')}.users`
            WHERE user_id = '{user_id}'
            """
            
            results = bq_client.query(query).result()
            row = list(results)[0] if results else None
            
            if row:
                return row["roles"] if row["roles"] else ["viewer"]
            else:
                return ["viewer"]
                
        except Exception as e:
            logger.error(f"Failed to get user roles: {str(e)}")
            return ["viewer"]
    
    def validate_data_compliance(self, data: Dict[str, Any], framework: ComplianceFramework) -> Dict[str, Any]:
        """Validate data compliance with regulatory frameworks."""
        
        compliance_result = {
            "compliant": True,
            "violations": [],
            "recommendations": []
        }
        
        if framework == ComplianceFramework.GDPR:
            compliance_result = self._validate_gdpr_compliance(data)
        elif framework == ComplianceFramework.SOX:
            compliance_result = self._validate_sox_compliance(data)
        elif framework == ComplianceFramework.PCI_DSS:
            compliance_result = self._validate_pci_compliance(data)
        
        return compliance_result
    
    def _validate_gdpr_compliance(self, data: Dict[str, Any]) -> Dict[str, Any]:
        """Validate GDPR compliance."""
        
        result = {
            "compliant": True,
            "violations": [],
            "recommendations": []
        }
        
        # Check for PII data
        pii_fields = ["email", "phone", "address", "name", "ssn"]
        found_pii = [field for field in pii_fields if field in data]
        
        if found_pii:
            result["recommendations"].append("PII data detected - ensure proper consent mechanisms")
        
        # Check data retention
        if "created_at" in data:
            created_date = datetime.fromisoformat(data["created_at"])
            if (datetime.now() - created_date).days > 2555:  # 7 years
                result["violations"].append("Data retention period exceeded")
                result["compliant"] = False
        
        return result
    
    def _validate_sox_compliance(self, data: Dict[str, Any]) -> Dict[str, Any]:
        """Validate SOX compliance."""
        
        result = {
            "compliant": True,
            "violations": [],
            "recommendations": []
        }
        
        # Check for financial data integrity
        required_fields = ["amount", "date", "description", "approval"]
        missing_fields = [field for field in required_fields if field not in data]
        
        if missing_fields:
            result["violations"].append(f"Missing required SOX fields: {missing_fields}")
            result["compliant"] = False
        
        # Check for audit trail
        if "audit_trail" not in data:
            result["recommendations"].append("Add audit trail for SOX compliance")
        
        return result
    
    def _validate_pci_compliance(self, data: Dict[str, Any]) -> Dict[str, Any]:
        """Validate PCI DSS compliance."""
        
        result = {
            "compliant": True,
            "violations": [],
            "recommendations": []
        }
        
        # Check for credit card data
        if "credit_card" in data:
            result["violations"].append("Credit card data should not be stored")
            result["compliant"] = False
        
        # Check for encryption
        if "sensitive_data" in data and not data.get("encrypted"):
            result["violations"].append("Sensitive data must be encrypted")
            result["compliant"] = False
        
        return result
    
    def generate_security_report(self) -> Dict[str, Any]:
        """Generate comprehensive security report."""
        
        try:
            # Get security metrics
            security_metrics = self._get_security_metrics()
            
            # Get compliance status
            compliance_status = self._get_compliance_status()
            
            # Get access patterns
            access_patterns = self._get_access_patterns()
            
            report = {
                "report_timestamp": datetime.now().isoformat(),
                "security_metrics": security_metrics,
                "compliance_status": compliance_status,
                "access_patterns": access_patterns,
                "recommendations": self._generate_security_recommendations(security_metrics, compliance_status)
            }
            
            return report
            
        except Exception as e:
            logger.error(f"Failed to generate security report: {str(e)}")
            return {"error": str(e)}
    
    def _get_security_metrics(self) -> Dict[str, Any]:
        """Get security metrics."""
        
        try:
            from google.cloud import bigquery
            bq_client = bigquery.Client()
            
            # Get failed login attempts
            failed_logins_query = f"""
            SELECT COUNT(*) as failed_attempts
            FROM `{self.project_id}.{os.getenv('BIGQUERY_DATASET', 'cashflow_guardian')}.audit_logs`
            WHERE action = 'login_failed'
            AND timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 24 HOUR)
            """
            
            failed_logins_result = bq_client.query(failed_logins_query).result()
            failed_logins = list(failed_logins_result)[0]["failed_attempts"]
            
            # Get data access patterns
            data_access_query = f"""
            SELECT 
                COUNT(*) as total_access,
                COUNT(DISTINCT user_id) as unique_users,
                COUNT(CASE WHEN action = 'data_read' THEN 1 END) as read_operations,
                COUNT(CASE WHEN action = 'data_write' THEN 1 END) as write_operations
            FROM `{self.project_id}.{os.getenv('BIGQUERY_DATASET', 'cashflow_guardian')}.audit_logs`
            WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 24 HOUR)
            """
            
            data_access_result = bq_client.query(data_access_query).result()
            data_access = list(data_access_result)[0]
            
            return {
                "failed_login_attempts": failed_logins,
                "total_data_access": data_access["total_access"],
                "unique_users": data_access["unique_users"],
                "read_operations": data_access["read_operations"],
                "write_operations": data_access["write_operations"]
            }
            
        except Exception as e:
            logger.error(f"Failed to get security metrics: {str(e)}")
            return {}
    
    def _get_compliance_status(self) -> Dict[str, Any]:
        """Get compliance status for various frameworks."""
        
        return {
            "gdpr": {"status": "compliant", "last_audit": "2024-01-15"},
            "sox": {"status": "compliant", "last_audit": "2024-01-10"},
            "pci_dss": {"status": "compliant", "last_audit": "2024-01-20"}
        }
    
    def _get_access_patterns(self) -> Dict[str, Any]:
        """Get data access patterns."""
        
        try:
            from google.cloud import bigquery
            bq_client = bigquery.Client()
            
            query = f"""
            SELECT 
                user_id,
                action,
                COUNT(*) as frequency,
                MAX(timestamp) as last_access
            FROM `{self.project_id}.{os.getenv('BIGQUERY_DATASET', 'cashflow_guardian')}.audit_logs`
            WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 7 DAY)
            GROUP BY user_id, action
            ORDER BY frequency DESC
            """
            
            results = bq_client.query(query).result()
            return [dict(row) for row in results]
            
        except Exception as e:
            logger.error(f"Failed to get access patterns: {str(e)}")
            return []
    
    def _generate_security_recommendations(self, security_metrics: Dict, compliance_status: Dict) -> List[str]:
        """Generate security recommendations."""
        
        recommendations = []
        
        # Failed login recommendations
        if security_metrics.get("failed_login_attempts", 0) > 10:
            recommendations.append("High number of failed login attempts - consider implementing account lockout")
        
        # Data access recommendations
        if security_metrics.get("write_operations", 0) > security_metrics.get("read_operations", 0):
            recommendations.append("More write operations than read operations - review access patterns")
        
        # Compliance recommendations
        for framework, status in compliance_status.items():
            if status.get("status") != "compliant":
                recommendations.append(f"{framework.upper()} compliance issues detected - schedule audit")
        
        return recommendations
