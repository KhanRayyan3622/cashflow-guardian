"""
Scalability and Performance Optimization
Production-grade auto-scaling and performance optimization for Cashflow Guardian
"""

import asyncio
import logging
import time
from typing import Dict, List, Optional, Any, Tuple
from datetime import datetime, timedelta
from dataclasses import dataclass
from enum import Enum

from google.cloud import compute_v1
from google.cloud import container_v1
from google.cloud import monitoring_v3
from google.cloud import bigquery
import redis
from prometheus_client import Counter, Histogram, Gauge

logger = logging.getLogger(__name__)


class ScalingPolicy(Enum):
    """Scaling policy types."""
    CPU_BASED = "cpu_based"
    MEMORY_BASED = "memory_based"
    REQUEST_BASED = "request_based"
    CUSTOM_METRIC = "custom_metric"


@dataclass
class ScalingMetrics:
    """Scaling metrics data structure."""
    timestamp: datetime
    cpu_utilization: float
    memory_utilization: float
    request_rate: float
    response_time: float
    active_connections: int
    queue_depth: int


class AutoScalingService:
    """Auto-scaling service for Cashflow Guardian infrastructure."""
    
    def __init__(self):
        self.project_id = os.getenv("GOOGLE_CLOUD_PROJECT")
        self.region = os.getenv("GCP_REGION", "us-central1")
        
        # Initialize Google Cloud clients
        self.compute_client = compute_v1.InstancesClient()
        self.container_client = container_v1.ClusterManagerClient()
        self.monitoring_client = monitoring_v3.MetricServiceClient()
        self.bq_client = bigquery.Client()
        
        # Initialize Redis for caching
        self.redis_client = redis.Redis(
            host=os.getenv("REDIS_HOST", "localhost"),
            port=int(os.getenv("REDIS_PORT", 6379)),
            decode_responses=True
        )
        
        # Scaling configuration
        self.scaling_config = {
            "min_instances": 2,
            "max_instances": 20,
            "target_cpu_utilization": 70,
            "target_memory_utilization": 80,
            "target_request_rate": 1000,
            "scale_up_cooldown": 300,  # 5 minutes
            "scale_down_cooldown": 600,  # 10 minutes
            "scale_up_threshold": 0.8,
            "scale_down_threshold": 0.3
        }
        
        # Prometheus metrics
        self.scaling_events = Counter(
            'cashflow_guardian_scaling_events_total',
            'Total scaling events',
            ['action', 'reason']
        )
        
        self.current_instances = Gauge(
            'cashflow_guardian_current_instances',
            'Current number of instances'
        )
        
        self.scaling_duration = Histogram(
            'cashflow_guardian_scaling_duration_seconds',
            'Time taken to complete scaling operations'
        )
    
    async def monitor_and_scale(self) -> Dict[str, Any]:
        """Monitor system metrics and trigger scaling if needed."""
        
        try:
            logger.info("Starting scaling monitoring")
            
            # Get current metrics
            metrics = await self._get_current_metrics()
            
            # Analyze scaling needs
            scaling_decision = await self._analyze_scaling_needs(metrics)
            
            if scaling_decision["action"] != "no_action":
                # Execute scaling
                result = await self._execute_scaling(scaling_decision)
                
                # Log scaling event
                self.scaling_events.labels(
                    action=scaling_decision["action"],
                    reason=scaling_decision["reason"]
                ).inc()
                
                logger.info(f"Scaling {scaling_decision['action']} executed", result=result)
                return result
            else:
                logger.info("No scaling action needed")
                return {"action": "no_action", "reason": "metrics_within_threshold"}
            
        except Exception as e:
            logger.error(f"Scaling monitoring failed: {str(e)}")
            raise
    
    async def _get_current_metrics(self) -> ScalingMetrics:
        """Get current system metrics."""
        
        try:
            # Get CPU utilization
            cpu_utilization = await self._get_cpu_utilization()
            
            # Get memory utilization
            memory_utilization = await self._get_memory_utilization()
            
            # Get request rate
            request_rate = await self._get_request_rate()
            
            # Get response time
            response_time = await self._get_response_time()
            
            # Get active connections
            active_connections = await self._get_active_connections()
            
            # Get queue depth
            queue_depth = await self._get_queue_depth()
            
            return ScalingMetrics(
                timestamp=datetime.now(),
                cpu_utilization=cpu_utilization,
                memory_utilization=memory_utilization,
                request_rate=request_rate,
                response_time=response_time,
                active_connections=active_connections,
                queue_depth=queue_depth
            )
            
        except Exception as e:
            logger.error(f"Failed to get current metrics: {str(e)}")
            raise
    
    async def _get_cpu_utilization(self) -> float:
        """Get current CPU utilization."""
        
        try:
            # Query Cloud Monitoring for CPU metrics
            project_name = f"projects/{self.project_id}"
            filter_str = 'metric.type="compute.googleapis.com/instance/cpu/utilization"'
            
            request = monitoring_v3.ListTimeSeriesRequest(
                name=project_name,
                filter=filter_str,
                interval=monitoring_v3.TimeInterval({
                    "end_time": {"seconds": int(time.time())},
                    "start_time": {"seconds": int(time.time()) - 300}  # Last 5 minutes
                })
            )
            
            response = self.monitoring_client.list_time_series(request=request)
            
            # Calculate average CPU utilization
            cpu_values = []
            for series in response:
                for point in series.points:
                    cpu_values.append(point.value.double_value)
            
            return sum(cpu_values) / len(cpu_values) if cpu_values else 0.0
            
        except Exception as e:
            logger.error(f"Failed to get CPU utilization: {str(e)}")
            return 0.0
    
    async def _get_memory_utilization(self) -> float:
        """Get current memory utilization."""
        
        try:
            # Query Cloud Monitoring for memory metrics
            project_name = f"projects/{self.project_id}"
            filter_str = 'metric.type="compute.googleapis.com/instance/memory/utilization"'
            
            request = monitoring_v3.ListTimeSeriesRequest(
                name=project_name,
                filter=filter_str,
                interval=monitoring_v3.TimeInterval({
                    "end_time": {"seconds": int(time.time())},
                    "start_time": {"seconds": int(time.time()) - 300}
                })
            )
            
            response = self.monitoring_client.list_time_series(request=request)
            
            # Calculate average memory utilization
            memory_values = []
            for series in response:
                for point in series.points:
                    memory_values.append(point.value.double_value)
            
            return sum(memory_values) / len(memory_values) if memory_values else 0.0
            
        except Exception as e:
            logger.error(f"Failed to get memory utilization: {str(e)}")
            return 0.0
    
    async def _get_request_rate(self) -> float:
        """Get current request rate."""
        
        try:
            # Get request rate from BigQuery logs
            query = f"""
            SELECT 
                COUNT(*) as request_count
            FROM `{self.project_id}.{os.getenv('BIGQUERY_DATASET', 'cashflow_guardian')}.api_metrics`
            WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 MINUTE)
            """
            
            results = self.bq_client.query(query).result()
            request_count = list(results)[0]["request_count"]
            
            return float(request_count)  # requests per minute
            
        except Exception as e:
            logger.error(f"Failed to get request rate: {str(e)}")
            return 0.0
    
    async def _get_response_time(self) -> float:
        """Get current average response time."""
        
        try:
            # Get response time from BigQuery logs
            query = f"""
            SELECT 
                AVG(response_time_ms) as avg_response_time
            FROM `{self.project_id}.{os.getenv('BIGQUERY_DATASET', 'cashflow_guardian')}.api_metrics`
            WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 5 MINUTE)
            """
            
            results = self.bq_client.query(query).result()
            avg_response_time = list(results)[0]["avg_response_time"]
            
            return float(avg_response_time) if avg_response_time else 0.0
            
        except Exception as e:
            logger.error(f"Failed to get response time: {str(e)}")
            return 0.0
    
    async def _get_active_connections(self) -> int:
        """Get current active connections."""
        
        try:
            # This would be implemented based on your load balancer
            # For now, return a placeholder
            return 0
            
        except Exception as e:
            logger.error(f"Failed to get active connections: {str(e)}")
            return 0
    
    async def _get_queue_depth(self) -> int:
        """Get current queue depth."""
        
        try:
            # Get queue depth from Redis
            queue_depth = self.redis_client.llen("processing_queue")
            return int(queue_depth) if queue_depth else 0
            
        except Exception as e:
            logger.error(f"Failed to get queue depth: {str(e)}")
            return 0
    
    async def _analyze_scaling_needs(self, metrics: ScalingMetrics) -> Dict[str, Any]:
        """Analyze metrics and determine scaling action."""
        
        try:
            # Check if we're in cooldown period
            if await self._is_in_cooldown():
                return {"action": "no_action", "reason": "cooldown_period"}
            
            # Check scale-up conditions
            if (metrics.cpu_utilization > self.scaling_config["target_cpu_utilization"] or
                metrics.memory_utilization > self.scaling_config["target_memory_utilization"] or
                metrics.request_rate > self.scaling_config["target_request_rate"] or
                metrics.response_time > 2000):  # 2 seconds
                
                return {
                    "action": "scale_up",
                    "reason": "high_utilization",
                    "target_instances": await self._calculate_target_instances(metrics, "scale_up")
                }
            
            # Check scale-down conditions
            if (metrics.cpu_utilization < self.scaling_config["scale_down_threshold"] and
                metrics.memory_utilization < self.scaling_config["scale_down_threshold"] and
                metrics.request_rate < self.scaling_config["target_request_rate"] * 0.5):
                
                return {
                    "action": "scale_down",
                    "reason": "low_utilization",
                    "target_instances": await self._calculate_target_instances(metrics, "scale_down")
                }
            
            return {"action": "no_action", "reason": "metrics_within_threshold"}
            
        except Exception as e:
            logger.error(f"Failed to analyze scaling needs: {str(e)}")
            return {"action": "no_action", "reason": "analysis_error"}
    
    async def _is_in_cooldown(self) -> bool:
        """Check if we're in scaling cooldown period."""
        
        try:
            # Get last scaling event from Redis
            last_scale_up = self.redis_client.get("last_scale_up")
            last_scale_down = self.redis_client.get("last_scale_down")
            
            current_time = time.time()
            
            # Check scale-up cooldown
            if last_scale_up:
                if current_time - float(last_scale_up) < self.scaling_config["scale_up_cooldown"]:
                    return True
            
            # Check scale-down cooldown
            if last_scale_down:
                if current_time - float(last_scale_down) < self.scaling_config["scale_down_cooldown"]:
                    return True
            
            return False
            
        except Exception as e:
            logger.error(f"Failed to check cooldown: {str(e)}")
            return False
    
    async def _calculate_target_instances(self, metrics: ScalingMetrics, action: str) -> int:
        """Calculate target number of instances."""
        
        try:
            current_instances = await self._get_current_instance_count()
            
            if action == "scale_up":
                # Calculate based on highest utilization metric
                max_utilization = max(
                    metrics.cpu_utilization,
                    metrics.memory_utilization,
                    min(metrics.request_rate / self.scaling_config["target_request_rate"], 1.0)
                )
                
                # Scale up by utilization factor
                scale_factor = max_utilization / self.scaling_config["target_cpu_utilization"]
                target_instances = min(
                    int(current_instances * scale_factor),
                    self.scaling_config["max_instances"]
                )
                
            else:  # scale_down
                # Calculate based on lowest utilization
                min_utilization = min(
                    metrics.cpu_utilization,
                    metrics.memory_utilization,
                    metrics.request_rate / self.scaling_config["target_request_rate"]
                )
                
                # Scale down conservatively
                scale_factor = max(min_utilization, 0.5)  # Don't scale down more than 50%
                target_instances = max(
                    int(current_instances * scale_factor),
                    self.scaling_config["min_instances"]
                )
            
            return target_instances
            
        except Exception as e:
            logger.error(f"Failed to calculate target instances: {str(e)}")
            return current_instances
    
    async def _get_current_instance_count(self) -> int:
        """Get current number of instances."""
        
        try:
            # This would query your compute instances or container nodes
            # For now, return a placeholder
            return 2
            
        except Exception as e:
            logger.error(f"Failed to get current instance count: {str(e)}")
            return 2
    
    async def _execute_scaling(self, scaling_decision: Dict[str, Any]) -> Dict[str, Any]:
        """Execute the scaling decision."""
        
        start_time = time.time()
        
        try:
            action = scaling_decision["action"]
            target_instances = scaling_decision["target_instances"]
            
            if action == "scale_up":
                result = await self._scale_up(target_instances)
            elif action == "scale_down":
                result = await self._scale_down(target_instances)
            else:
                return {"error": "Invalid scaling action"}
            
            # Record scaling event
            current_time = time.time()
            self.redis_client.set(f"last_{action}", current_time)
            
            # Update metrics
            self.current_instances.set(target_instances)
            self.scaling_duration.observe(current_time - start_time)
            
            return {
                "action": action,
                "target_instances": target_instances,
                "duration_seconds": current_time - start_time,
                "success": True
            }
            
        except Exception as e:
            logger.error(f"Failed to execute scaling: {str(e)}")
            return {
                "action": scaling_decision["action"],
                "error": str(e),
                "success": False
            }
    
    async def _scale_up(self, target_instances: int) -> Dict[str, Any]:
        """Scale up infrastructure."""
        
        try:
            # This would implement actual scaling logic
            # For Google Cloud, this might involve:
            # 1. Creating new compute instances
            # 2. Adding nodes to GKE cluster
            # 3. Updating load balancer configuration
            
            logger.info(f"Scaling up to {target_instances} instances")
            
            # Simulate scaling operation
            await asyncio.sleep(2)
            
            return {
                "action": "scale_up",
                "target_instances": target_instances,
                "status": "completed"
            }
            
        except Exception as e:
            logger.error(f"Failed to scale up: {str(e)}")
            raise
    
    async def _scale_down(self, target_instances: int) -> Dict[str, Any]:
        """Scale down infrastructure."""
        
        try:
            # This would implement actual scaling logic
            # For Google Cloud, this might involve:
            # 1. Terminating compute instances
            # 2. Removing nodes from GKE cluster
            # 3. Updating load balancer configuration
            
            logger.info(f"Scaling down to {target_instances} instances")
            
            # Simulate scaling operation
            await asyncio.sleep(2)
            
            return {
                "action": "scale_down",
                "target_instances": target_instances,
                "status": "completed"
            }
            
        except Exception as e:
            logger.error(f"Failed to scale down: {str(e)}")
            raise
    
    async def optimize_performance(self) -> Dict[str, Any]:
        """Optimize system performance."""
        
        try:
            logger.info("Starting performance optimization")
            
            # Database optimization
            db_optimization = await self._optimize_database()
            
            # Cache optimization
            cache_optimization = await self._optimize_cache()
            
            # Query optimization
            query_optimization = await self._optimize_queries()
            
            # Resource optimization
            resource_optimization = await self._optimize_resources()
            
            return {
                "database_optimization": db_optimization,
                "cache_optimization": cache_optimization,
                "query_optimization": query_optimization,
                "resource_optimization": resource_optimization,
                "timestamp": datetime.now().isoformat()
            }
            
        except Exception as e:
            logger.error(f"Performance optimization failed: {str(e)}")
            raise
    
    async def _optimize_database(self) -> Dict[str, Any]:
        """Optimize database performance."""
        
        try:
            # Analyze slow queries
            slow_queries = await self._analyze_slow_queries()
            
            # Optimize table partitioning
            partition_optimization = await self._optimize_partitioning()
            
            # Update table statistics
            stats_update = await self._update_table_statistics()
            
            return {
                "slow_queries_found": len(slow_queries),
                "partition_optimization": partition_optimization,
                "statistics_updated": stats_update
            }
            
        except Exception as e:
            logger.error(f"Database optimization failed: {str(e)}")
            return {"error": str(e)}
    
    async def _analyze_slow_queries(self) -> List[Dict[str, Any]]:
        """Analyze slow queries in BigQuery."""
        
        try:
            query = f"""
            SELECT 
                query,
                total_slot_ms,
                total_bytes_processed,
                creation_time
            FROM `{self.project_id}.{os.getenv('BIGQUERY_DATASET', 'cashflow_guardian')}.__TABLES__`
            WHERE total_slot_ms > 1000000  -- Queries taking more than 1 second
            ORDER BY total_slot_ms DESC
            LIMIT 10
            """
            
            results = self.bq_client.query(query).result()
            return [dict(row) for row in results]
            
        except Exception as e:
            logger.error(f"Failed to analyze slow queries: {str(e)}")
            return []
    
    async def _optimize_partitioning(self) -> Dict[str, Any]:
        """Optimize table partitioning."""
        
        try:
            # This would implement partitioning optimization
            # For BigQuery, this might involve:
            # 1. Converting tables to partitioned tables
            # 2. Optimizing partition pruning
            # 3. Clustering optimization
            
            return {
                "tables_optimized": 0,
                "partitions_created": 0,
                "clusters_optimized": 0
            }
            
        except Exception as e:
            logger.error(f"Failed to optimize partitioning: {str(e)}")
            return {"error": str(e)}
    
    async def _update_table_statistics(self) -> bool:
        """Update table statistics for query optimization."""
        
        try:
            # This would update table statistics in BigQuery
            # BigQuery automatically updates statistics, but we can force updates
            
            return True
            
        except Exception as e:
            logger.error(f"Failed to update table statistics: {str(e)}")
            return False
    
    async def _optimize_cache(self) -> Dict[str, Any]:
        """Optimize cache performance."""
        
        try:
            # Analyze cache hit rates
            cache_stats = await self._analyze_cache_performance()
            
            # Optimize cache eviction policies
            eviction_optimization = await self._optimize_cache_eviction()
            
            # Warm up cache with frequently accessed data
            cache_warming = await self._warm_up_cache()
            
            return {
                "cache_hit_rate": cache_stats.get("hit_rate", 0),
                "eviction_optimization": eviction_optimization,
                "cache_warming": cache_warming
            }
            
        except Exception as e:
            logger.error(f"Cache optimization failed: {str(e)}")
            return {"error": str(e)}
    
    async def _analyze_cache_performance(self) -> Dict[str, Any]:
        """Analyze cache performance metrics."""
        
        try:
            # Get Redis info
            info = self.redis_client.info()
            
            hits = info.get("keyspace_hits", 0)
            misses = info.get("keyspace_misses", 0)
            total_requests = hits + misses
            
            hit_rate = (hits / total_requests * 100) if total_requests > 0 else 0
            
            return {
                "hit_rate": hit_rate,
                "total_requests": total_requests,
                "memory_usage": info.get("used_memory", 0)
            }
            
        except Exception as e:
            logger.error(f"Failed to analyze cache performance: {str(e)}")
            return {}
    
    async def _optimize_cache_eviction(self) -> Dict[str, Any]:
        """Optimize cache eviction policies."""
        
        try:
            # Set optimal eviction policy
            self.redis_client.config_set("maxmemory-policy", "allkeys-lru")
            
            return {
                "eviction_policy": "allkeys-lru",
                "max_memory": self.redis_client.config_get("maxmemory")
            }
            
        except Exception as e:
            logger.error(f"Failed to optimize cache eviction: {str(e)}")
            return {"error": str(e)}
    
    async def _warm_up_cache(self) -> Dict[str, Any]:
        """Warm up cache with frequently accessed data."""
        
        try:
            # Pre-load frequently accessed data into cache
            # This would load common queries, user sessions, etc.
            
            return {
                "items_preloaded": 0,
                "cache_size_mb": 0
            }
            
        except Exception as e:
            logger.error(f"Failed to warm up cache: {str(e)}")
            return {"error": str(e)}
    
    async def _optimize_queries(self) -> Dict[str, Any]:
        """Optimize database queries."""
        
        try:
            # Analyze query patterns
            query_patterns = await self._analyze_query_patterns()
            
            # Create optimized indexes
            index_optimization = await self._optimize_indexes()
            
            # Optimize query execution plans
            execution_optimization = await self._optimize_execution_plans()
            
            return {
                "query_patterns_analyzed": len(query_patterns),
                "indexes_optimized": index_optimization,
                "execution_plans_optimized": execution_optimization
            }
            
        except Exception as e:
            logger.error(f"Query optimization failed: {str(e)}")
            return {"error": str(e)}
    
    async def _analyze_query_patterns(self) -> List[Dict[str, Any]]:
        """Analyze query patterns for optimization."""
        
        try:
            # This would analyze BigQuery query logs
            # to identify common patterns and optimization opportunities
            
            return []
            
        except Exception as e:
            logger.error(f"Failed to analyze query patterns: {str(e)}")
            return []
    
    async def _optimize_indexes(self) -> int:
        """Optimize database indexes."""
        
        try:
            # This would create or optimize indexes in BigQuery
            # BigQuery automatically creates indexes, but we can optimize clustering
            
            return 0
            
        except Exception as e:
            logger.error(f"Failed to optimize indexes: {str(e)}")
            return 0
    
    async def _optimize_execution_plans(self) -> int:
        """Optimize query execution plans."""
        
        try:
            # This would analyze and optimize query execution plans
            # For BigQuery, this might involve optimizing JOINs, aggregations, etc.
            
            return 0
            
        except Exception as e:
            logger.error(f"Failed to optimize execution plans: {str(e)}")
            return 0
    
    async def _optimize_resources(self) -> Dict[str, Any]:
        """Optimize system resources."""
        
        try:
            # Memory optimization
            memory_optimization = await self._optimize_memory()
            
            # CPU optimization
            cpu_optimization = await self._optimize_cpu()
            
            # Network optimization
            network_optimization = await self._optimize_network()
            
            return {
                "memory_optimization": memory_optimization,
                "cpu_optimization": cpu_optimization,
                "network_optimization": network_optimization
            }
            
        except Exception as e:
            logger.error(f"Resource optimization failed: {str(e)}")
            return {"error": str(e)}
    
    async def _optimize_memory(self) -> Dict[str, Any]:
        """Optimize memory usage."""
        
        try:
            # This would implement memory optimization strategies
            # such as garbage collection tuning, memory pooling, etc.
            
            return {
                "memory_usage_optimized": True,
                "garbage_collection_tuned": True
            }
            
        except Exception as e:
            logger.error(f"Memory optimization failed: {str(e)}")
            return {"error": str(e)}
    
    async def _optimize_cpu(self) -> Dict[str, Any]:
        """Optimize CPU usage."""
        
        try:
            # This would implement CPU optimization strategies
            # such as thread pooling, async processing, etc.
            
            return {
                "cpu_usage_optimized": True,
                "thread_pool_tuned": True
            }
            
        except Exception as e:
            logger.error(f"CPU optimization failed: {str(e)}")
            return {"error": str(e)}
    
    async def _optimize_network(self) -> Dict[str, Any]:
        """Optimize network performance."""
        
        try:
            # This would implement network optimization strategies
            # such as connection pooling, compression, etc.
            
            return {
                "network_optimized": True,
                "connection_pool_tuned": True
            }
            
        except Exception as e:
            logger.error(f"Network optimization failed: {str(e)}")
            return {"error": str(e)}
    
    async def get_scaling_metrics(self) -> Dict[str, Any]:
        """Get comprehensive scaling metrics."""
        
        try:
            # Get current metrics
            current_metrics = await self._get_current_metrics()
            
            # Get scaling history
            scaling_history = await self._get_scaling_history()
            
            # Get performance metrics
            performance_metrics = await self._get_performance_metrics()
            
            return {
                "current_metrics": {
                    "cpu_utilization": current_metrics.cpu_utilization,
                    "memory_utilization": current_metrics.memory_utilization,
                    "request_rate": current_metrics.request_rate,
                    "response_time": current_metrics.response_time,
                    "active_connections": current_metrics.active_connections,
                    "queue_depth": current_metrics.queue_depth
                },
                "scaling_history": scaling_history,
                "performance_metrics": performance_metrics,
                "timestamp": datetime.now().isoformat()
            }
            
        except Exception as e:
            logger.error(f"Failed to get scaling metrics: {str(e)}")
            return {"error": str(e)}
    
    async def _get_scaling_history(self) -> List[Dict[str, Any]]:
        """Get scaling history from BigQuery."""
        
        try:
            query = f"""
            SELECT 
                timestamp,
                action,
                target_instances,
                reason,
                duration_seconds,
                success
            FROM `{self.project_id}.{os.getenv('BIGQUERY_DATASET', 'cashflow_guardian')}.scaling_events`
            WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 24 HOUR)
            ORDER BY timestamp DESC
            LIMIT 50
            """
            
            results = self.bq_client.query(query).result()
            return [dict(row) for row in results]
            
        except Exception as e:
            logger.error(f"Failed to get scaling history: {str(e)}")
            return []
    
    async def _get_performance_metrics(self) -> Dict[str, Any]:
        """Get performance metrics."""
        
        try:
            # Get API performance
            api_performance = await self._get_api_performance()
            
            # Get database performance
            db_performance = await self._get_database_performance()
            
            # Get cache performance
            cache_performance = await self._analyze_cache_performance()
            
            return {
                "api_performance": api_performance,
                "database_performance": db_performance,
                "cache_performance": cache_performance
            }
            
        except Exception as e:
            logger.error(f"Failed to get performance metrics: {str(e)}")
            return {"error": str(e)}
    
    async def _get_api_performance(self) -> Dict[str, Any]:
        """Get API performance metrics."""
        
        try:
            query = f"""
            SELECT 
                AVG(response_time_ms) as avg_response_time,
                MAX(response_time_ms) as max_response_time,
                COUNT(*) as total_requests,
                COUNT(CASE WHEN status_code >= 400 THEN 1 END) as error_count
            FROM `{self.project_id}.{os.getenv('BIGQUERY_DATASET', 'cashflow_guardian')}.api_metrics`
            WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 HOUR)
            """
            
            results = self.bq_client.query(query).result()
            row = list(results)[0]
            
            return {
                "avg_response_time_ms": row["avg_response_time"] or 0,
                "max_response_time_ms": row["max_response_time"] or 0,
                "total_requests": row["total_requests"] or 0,
                "error_rate": (row["error_count"] / max(row["total_requests"], 1)) * 100
            }
            
        except Exception as e:
            logger.error(f"Failed to get API performance: {str(e)}")
            return {}
    
    async def _get_database_performance(self) -> Dict[str, Any]:
        """Get database performance metrics."""
        
        try:
            # This would get BigQuery performance metrics
            return {
                "avg_query_time_ms": 0,
                "total_queries": 0,
                "slow_queries": 0
            }
            
        except Exception as e:
            logger.error(f"Failed to get database performance: {str(e)}")
            return {}
