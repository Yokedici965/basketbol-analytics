# 🔧 Operations Runbook

> Basketball Analytics Platform - Production Operations Manual

---

## Table of Contents

- [Quick Reference](#quick-reference)
- [System Overview](#system-overview)
- [Daily Operations](#daily-operations)
- [Job Management](#job-management)
- [Incident Response](#incident-response)
- [Maintenance Procedures](#maintenance-procedures)
- [Backup & Recovery](#backup--recovery)
- [Monitoring & Alerting](#monitoring--alerting)
- [Scaling & Capacity](#scaling--capacity)

---

## Quick Reference

### Critical Commands

```bash
# System Status
docker compose -f infra/docker-compose.worker.yml ps
nvidia-smi
htop
df -h

# Service Logs
docker compose logs -f --tail=100 vision-core-gpu
docker compose logs -f api-gateway | jq

# Restart Services
docker compose -f infra/docker-compose.worker.yml restart vision-core-gpu
docker compose -f infra/docker-compose.worker.yml up -d --build api-gateway

# Database Access
docker compose exec timescale psql -U postgres -d basketball

# Redis Access
docker compose exec redis redis-cli
```

### Emergency Contacts

| Role | Contact | Escalation |
|------|---------|------------|
| On-call Engineer | @oncall | PagerDuty |
| Platform Lead | @lead | Slack + Phone |
| Database Admin | @dba | Slack |

### Service Ports

| Service | Internal Port | External Port |
|---------|---------------|---------------|
| API Gateway | 8000 | 443 (via proxy) |
| Dashboard | 3000 | 443 (via proxy) |
| TimescaleDB | 5432 | - |
| Redis | 6379 | - |
| Prometheus | 9090 | - |
| Grafana | 3001 | 3001 |

---

## System Overview

### Architecture Diagram

```
┌─────────────────────────────────────────────────────────────────────┐
│                        GPU Node (Production)                         │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  ┌─────────────────────────────────────────────────────────────┐  │
│  │              nginx (reverse proxy + TLS)                      │  │
│  │                    Port 80/443                                │  │
│  └──────────────────────────┬──────────────────────────────────┘  │
│                              │                                      │
│  ┌──────────────────────────┼──────────────────────────────────┐  │
│  │                   Docker Network                              │  │
│  │                                                               │  │
│  │  ┌─────────┐  ┌─────────┐  ┌─────────┐  ┌─────────────┐    │  │
│  │  │   API   │  │Dashboard│  │ HITL UI │  │ Job Scheduler│    │  │
│  │  │ Gateway │  │   Web   │  │         │  │              │    │  │
│  │  └────┬────┘  └─────────┘  └─────────┘  └──────┬───────┘    │  │
│  │       │                                         │             │  │
│  │       ▼                                         ▼             │  │
│  │  ┌─────────┐                           ┌─────────────┐       │  │
│  │  │Timescale│◀─────────────────────────▶│   Workers   │       │  │
│  │  │   DB    │                           │  (GPU)      │       │  │
│  │  └─────────┘                           └──────┬──────┘       │  │
│  │       ▲                                       │               │  │
│  │       │                                       ▼               │  │
│  │  ┌─────────┐                           ┌─────────────┐       │  │
│  │  │  Redis  │◀─────────────────────────▶│  /dev/shm   │       │  │
│  │  │ Streams │                           │ Ring Buffer │       │  │
│  │  └─────────┘                           └─────────────┘       │  │
│  └───────────────────────────────────────────────────────────────┘  │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

### Service Dependencies

```
                    ┌─────────────┐
                    │   nginx     │
                    └──────┬──────┘
                           │
              ┌────────────┼────────────┐
              ▼            ▼            ▼
        ┌─────────┐  ┌─────────┐  ┌─────────┐
        │   API   │  │Dashboard│  │  HITL   │
        └────┬────┘  └─────────┘  └─────────┘
             │
     ┌───────┼───────┐
     ▼       ▼       ▼
┌────────┐┌─────┐┌─────────────┐
│Timescale││Redis││Job Scheduler│
└────────┘└──┬──┘└──────┬──────┘
             │          │
             ▼          ▼
        ┌────────────────────┐
        │   GPU Workers      │
        │ (ingest, vision,   │
        │  tracking, events) │
        └────────────────────┘
```

---

## Daily Operations

### Morning Checklist

```markdown
## Daily Health Check - [DATE]

### System Status
- [ ] All containers running: `docker compose ps`
- [ ] GPU healthy: `nvidia-smi` shows no errors
- [ ] Disk usage < 80%: `df -h /app/data`
- [ ] Memory usage normal: `free -h`

### Service Health
- [ ] API responds: `curl -s http://localhost:8000/health | jq`
- [ ] Dashboard loads: Browser check
- [ ] Grafana accessible: `http://localhost:3001`

### Job Queue
- [ ] No stuck jobs: Check jobs with status='running' > 2 hours
- [ ] Queue depth acceptable: < 10 queued jobs

### Errors
- [ ] Check error logs: `docker compose logs --since=24h | grep -i error`
- [ ] Review failed jobs from last 24h

### Notes
[Any observations or actions taken]
```

### Weekly Checklist

```markdown
## Weekly Maintenance - [WEEK]

### Performance Review
- [ ] Review avg job processing time
- [ ] Check GPU utilization trends
- [ ] Analyze Redis stream lag patterns

### Cleanup
- [ ] Run docker cleanup: `docker system prune -f`
- [ ] Archive old matches (> 30 days)
- [ ] Rotate logs if needed

### Backups
- [ ] Verify daily backups exist
- [ ] Test restore on staging (monthly)

### Capacity
- [ ] Check disk growth rate
- [ ] Review upcoming job estimates

### Documentation
- [ ] Update runbook if needed
- [ ] Document any incidents
```

---

## Job Management

### Starting a New Job

#### Via CLI (Direct)
```bash
# SSH to GPU node
ssh gpu-node

# Run job
cd basketball-analytics
python scripts/run_offline_job.py \
    --youtube-url "https://youtube.com/watch?v=..." \
    --job-name "Lakers vs Celtics 2024-01-15"
```

#### Via API
```bash
# Get auth token
TOKEN=$(curl -s -X POST http://localhost:8000/auth/login \
    -H "Content-Type: application/json" \
    -d '{"email":"admin@example.com","password":"..."}' | jq -r '.access_token')

# Create job
curl -X POST http://localhost:8000/v1/jobs \
    -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/json" \
    -d '{
        "youtube_url": "https://youtube.com/watch?v=...",
        "name": "Lakers vs Celtics 2024-01-15"
    }'
```

### Monitoring Job Progress

```bash
# Check job status via API
curl -s http://localhost:8000/v1/jobs/{job_id} \
    -H "Authorization: Bearer $TOKEN" | jq

# Watch job logs
docker compose logs -f job-worker 2>&1 | grep "job_id.*{job_id}"

# Check pipeline stages
docker compose logs --since=5m | grep -E "(ingest|vision|tracking|events)"
```

### Handling Stuck Jobs

#### Symptoms
- Job status='running' for > 2x normal duration
- No log output for > 10 minutes
- GPU utilization at 0% or 100% stuck

#### Diagnosis
```bash
# Check job details
curl -s http://localhost:8000/v1/jobs/{job_id} | jq

# Check worker container
docker compose ps | grep worker
docker compose logs --tail=100 job-worker

# Check GPU status
nvidia-smi

# Check SHM usage
df -h /dev/shm
ls -la /dev/shm/psm_*  # Orphan shared memory

# Check Redis streams
docker compose exec redis redis-cli XPENDING detections tracking-group
```

#### Resolution

**Option 1: Restart Worker (Soft)**
```bash
docker compose restart job-worker
# Job should resume from last checkpoint
```

**Option 2: Kill and Retry (Medium)**
```bash
# Stop worker
docker compose stop job-worker

# Clean up SHM
rm -f /dev/shm/psm_*

# Update job status
docker compose exec timescale psql -U postgres -d basketball -c \
    "UPDATE jobs SET status='queued' WHERE id='{job_id}'"

# Restart worker
docker compose start job-worker
```

**Option 3: Force Fail and Refund (Hard)**
```bash
# Mark job as failed
docker compose exec timescale psql -U postgres -d basketball -c \
    "UPDATE jobs SET status='failed', 
     error_message='Manually failed due to stuck state' 
     WHERE id='{job_id}'"

# Refund credits if needed
docker compose exec timescale psql -U postgres -d basketball -c \
    "UPDATE users SET credits = credits + 1 
     WHERE id = (SELECT user_id FROM jobs WHERE id='{job_id}')"
```

### Canceling a Job

```bash
# Via API
curl -X DELETE http://localhost:8000/v1/jobs/{job_id} \
    -H "Authorization: Bearer $TOKEN"

# Via CLI (force)
docker compose stop job-worker
docker compose exec timescale psql -U postgres -d basketball -c \
    "UPDATE jobs SET status='cancelled' WHERE id='{job_id}'"
docker compose start job-worker
```

---

## Incident Response

### Severity Levels

| Level | Description | Response Time | Examples |
|-------|-------------|---------------|----------|
| P1 | System down | < 15 min | All services unreachable |
| P2 | Major degradation | < 1 hour | Job processing stopped |
| P3 | Minor issue | < 4 hours | Slow performance |
| P4 | Low priority | < 24 hours | UI cosmetic issues |

### P1: Complete System Outage

```bash
# 1. Verify outage
curl -v http://localhost:8000/health
docker compose ps

# 2. Check host system
systemctl status docker
nvidia-smi
df -h
free -h

# 3. Check logs
docker compose logs --since=15m | tail -100

# 4. Attempt restart
docker compose down
docker compose up -d

# 5. If Docker issues
sudo systemctl restart docker
docker compose up -d

# 6. If persistent
# Check disk space, memory, GPU driver
# May need host reboot as last resort
sudo reboot
```

### P2: Job Processing Stopped

```bash
# 1. Check worker status
docker compose ps | grep worker

# 2. Check GPU
nvidia-smi

# 3. Check SHM
df -h /dev/shm
ls -la /dev/shm/psm_*

# 4. Clear orphan SHM
rm -f /dev/shm/psm_*

# 5. Restart workers
docker compose restart vision-core-gpu tracking-association event-reasoning

# 6. Check Redis backlog
docker compose exec redis redis-cli INFO | grep used_memory
docker compose exec redis redis-cli XLEN detections
```

### P3: Slow Performance

```bash
# 1. Check GPU utilization
nvidia-smi --query-gpu=utilization.gpu,memory.used --format=csv -l 1

# 2. Check CPU/Memory
htop

# 3. Check Redis lag
docker compose exec redis redis-cli XPENDING detections tracking-group

# 4. Check DB performance
docker compose exec timescale psql -U postgres -d basketball -c \
    "SELECT query, calls, mean_time FROM pg_stat_statements 
     ORDER BY mean_time DESC LIMIT 10;"

# 5. Check for compression backlog
docker compose exec timescale psql -U postgres -d basketball -c \
    "SELECT hypertable_name, compression_status 
     FROM timescaledb_information.chunk_compression_settings;"
```

### Incident Post-Mortem Template

```markdown
## Incident Report: [TITLE]

**Date**: YYYY-MM-DD
**Duration**: HH:MM - HH:MM (X hours)
**Severity**: P1/P2/P3/P4
**Impact**: [Description of user impact]

### Timeline
- HH:MM - Issue detected
- HH:MM - Investigation started
- HH:MM - Root cause identified
- HH:MM - Fix implemented
- HH:MM - Verification complete
- HH:MM - All clear

### Root Cause
[Detailed description]

### Resolution
[What was done to fix it]

### Action Items
- [ ] [Preventive measure 1]
- [ ] [Preventive measure 2]
- [ ] [Documentation update]

### Lessons Learned
[Key takeaways]
```

---

## Maintenance Procedures

### Updating Application Code

```bash
# 1. Pull latest changes
cd basketball-analytics
git fetch origin
git log HEAD..origin/main --oneline  # Review changes

# 2. Backup current state
docker compose exec timescale pg_dump -U postgres basketball > backup_$(date +%Y%m%d).sql

# 3. Pull and rebuild
git pull origin main
docker compose -f infra/docker-compose.worker.yml build

# 4. Apply database migrations (if any)
docker compose exec api-gateway alembic upgrade head

# 5. Rolling restart
docker compose up -d --no-deps api-gateway
docker compose up -d --no-deps dashboard-web
# Wait for API to be healthy
curl http://localhost:8000/health
# Then restart workers
docker compose up -d --no-deps vision-core-gpu tracking-association

# 6. Verify
docker compose ps
curl http://localhost:8000/health
```

### Database Maintenance

#### Manual Vacuum
```bash
docker compose exec timescale psql -U postgres -d basketball -c "VACUUM ANALYZE;"
```

#### Compression Check
```bash
docker compose exec timescale psql -U postgres -d basketball -c "
SELECT hypertable_name, 
       pg_size_pretty(before_compression_total_bytes) as before,
       pg_size_pretty(after_compression_total_bytes) as after,
       round(100 - (after_compression_total_bytes::numeric / 
                    before_compression_total_bytes::numeric) * 100, 2) as savings_pct
FROM timescaledb_information.hypertable_compression_stats;
"
```

#### Manual Compression
```bash
docker compose exec timescale psql -U postgres -d basketball -c "
SELECT compress_chunk(c.chunk_schema || '.' || c.chunk_name)
FROM timescaledb_information.chunks c
WHERE c.hypertable_name = 'tracking_data'
  AND c.range_end < NOW() - INTERVAL '3 days'
  AND c.is_compressed = false;
"
```

### Disk Cleanup

```bash
# Check disk usage
df -h /app/data
du -sh /app/data/*

# Docker cleanup
docker system prune -f
docker volume prune -f

# Old match cleanup (> 90 days, adjust as needed)
find /app/data/matches -type d -mtime +90 -exec rm -rf {} \;

# Log rotation (if not using Docker log driver)
find /var/log -name "*.log" -mtime +7 -delete
```

### TensorRT Engine Rebuild

```bash
# After CUDA/TRT update or new model
python scripts/build_engine.py \
    --model yolov8x \
    --version 1.1.0 \
    --target-gpu a100 \
    --fp16

# Update model registry
docker compose exec timescale psql -U postgres -d basketball -c "
UPDATE model_registry 
SET engine_path = '/app/data/models/engines/yolov8x/1.1.0/a100.engine',
    version = '1.1.0',
    updated_at = NOW()
WHERE model_name = 'yolov8x' AND target_gpu = 'a100';
"

# Restart vision workers
docker compose restart vision-core-gpu
```

---

## Backup & Recovery

### Automated Backup Schedule

```bash
# /etc/cron.d/basketball-backup

# Daily database backup at 3 AM
0 3 * * * root /opt/basketball-analytics/scripts/backup_db.sh

# Weekly full backup on Sunday at 4 AM
0 4 * * 0 root /opt/basketball-analytics/scripts/backup_full.sh
```

### Manual Database Backup

```bash
#!/bin/bash
# scripts/backup_db.sh

BACKUP_DIR="/app/data/backups/daily"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_FILE="${BACKUP_DIR}/basketball_${TIMESTAMP}.sql.gz"

# Create backup directory
mkdir -p $BACKUP_DIR

# Dump and compress
docker compose exec -T timescale pg_dump -U postgres basketball | gzip > $BACKUP_FILE

# Keep only last 7 days
find $BACKUP_DIR -name "*.sql.gz" -mtime +7 -delete

# Sync to remote (optional)
# rclone copy $BACKUP_FILE remote:backups/
```

### Restore Database

```bash
# Stop services that write to DB
docker compose stop api-gateway job-scheduler job-worker

# Restore from backup
gunzip -c /app/data/backups/daily/basketball_20240115_030000.sql.gz | \
    docker compose exec -T timescale psql -U postgres -d basketball

# Restart services
docker compose start api-gateway job-scheduler job-worker

# Verify
curl http://localhost:8000/health
```

### Full System Backup

```bash
#!/bin/bash
# scripts/backup_full.sh

BACKUP_DIR="/app/data/backups/weekly"
TIMESTAMP=$(date +%Y%m%d)

# Database
pg_dump -U postgres basketball > ${BACKUP_DIR}/db_${TIMESTAMP}.sql

# Redis RDB
cp /app/data/redis/dump.rdb ${BACKUP_DIR}/redis_${TIMESTAMP}.rdb

# Config files
tar -czf ${BACKUP_DIR}/config_${TIMESTAMP}.tar.gz \
    /app/data/.env \
    /app/data/models/config.yaml

# Model engines (optional, can be rebuilt)
# tar -czf ${BACKUP_DIR}/models_${TIMESTAMP}.tar.gz /app/data/models/engines/
```

### Disaster Recovery

```bash
# 1. Bootstrap new node
curl -fsSL https://raw.githubusercontent.com/org/basketball-analytics/main/infra/bootstrap.sh | bash

# 2. Restore config
tar -xzf config_backup.tar.gz -C /app/data/

# 3. Restore database
docker compose up -d timescale
cat db_backup.sql | docker compose exec -T timescale psql -U postgres -d basketball

# 4. Restore Redis (optional, streams will rebuild)
cp redis_backup.rdb /app/data/redis/dump.rdb
docker compose up -d redis

# 5. Rebuild TensorRT engines (GPU-specific)
python scripts/build_engine.py --model yolov8x --target-gpu a100

# 6. Start all services
docker compose up -d
```

---

## Monitoring & Alerting

### Key Metrics to Watch

| Metric | Normal | Warning | Critical |
|--------|--------|---------|----------|
| GPU Utilization | 60-90% | <30% or >95% | 0% or 100% stuck |
| GPU Memory | <70GB | >75GB | >78GB |
| CPU Usage | <70% | >80% | >95% |
| Memory Usage | <80% | >85% | >95% |
| Disk Usage | <70% | >80% | >90% |
| Redis Memory | <4GB | >6GB | >7GB |
| Stream Lag | <10s | >30s | >60s |
| Job Duration | <30min | >45min | >60min |

### Grafana Dashboards

1. **System Overview**
   - CPU, Memory, Disk, Network
   - Container status
   - Error rates

2. **GPU Dashboard**
   - Utilization, Memory, Temperature
   - Per-process breakdown
   - TensorRT inference latency

3. **Pipeline Dashboard**
   - Frame processing rate
   - Stage latencies
   - Queue depths

4. **Business Dashboard**
   - Jobs per day
   - Processing time trends
   - Cost per match

### Alert Rules (Prometheus)

```yaml
# prometheus/alerts.yml
groups:
  - name: basketball-alerts
    rules:
      - alert: HighGPUTemperature
        expr: nvidia_smi_temperature_gpu > 80
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "GPU temperature high"
          
      - alert: GPUMemoryFull
        expr: nvidia_smi_memory_used_bytes / nvidia_smi_memory_total_bytes > 0.95
        for: 2m
        labels:
          severity: critical
          
      - alert: HighRedisMemory
        expr: redis_memory_used_bytes > 7e9
        for: 10m
        labels:
          severity: warning
          
      - alert: StreamLagHigh
        expr: redis_stream_lag_seconds > 60
        for: 5m
        labels:
          severity: critical
          
      - alert: JobStuck
        expr: job_running_duration_seconds > 3600
        for: 10m
        labels:
          severity: warning
          
      - alert: DiskSpaceLow
        expr: node_filesystem_avail_bytes{mountpoint="/app/data"} / node_filesystem_size_bytes < 0.1
        for: 15m
        labels:
          severity: critical
```

---

## Scaling & Capacity

### Current Capacity (Single A100 Node)

| Metric | Capacity |
|--------|----------|
| Concurrent jobs | 1 |
| Jobs per day | ~40-50 |
| Matches stored | ~500 (with 1TB disk) |
| API requests/sec | ~100 |

### Scaling Options

#### Vertical Scaling
- Upgrade A100 → H100 (1.5-2x throughput)
- Add more RAM (helps DB caching)
- Add NVMe storage

#### Horizontal Scaling (Future)

```
┌─────────────────────────────────────────────────────────────────────┐
│                     Multi-Node Architecture                          │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  ┌─────────────────────────────────────────────────────────────┐  │
│  │                    Load Balancer                              │  │
│  └──────────────────────────┬──────────────────────────────────┘  │
│                              │                                      │
│         ┌────────────────────┼────────────────────┐                │
│         ▼                    ▼                    ▼                │
│    ┌─────────┐          ┌─────────┐          ┌─────────┐          │
│    │  API 1  │          │  API 2  │          │  API 3  │          │
│    └────┬────┘          └────┬────┘          └────┬────┘          │
│         └────────────────────┼────────────────────┘                │
│                              │                                      │
│                              ▼                                      │
│  ┌─────────────────────────────────────────────────────────────┐  │
│  │              Shared PostgreSQL (TimescaleDB)                  │  │
│  │              + Redis Cluster                                  │  │
│  └─────────────────────────────────────────────────────────────┘  │
│                              │                                      │
│         ┌────────────────────┼────────────────────┐                │
│         ▼                    ▼                    ▼                │
│    ┌─────────┐          ┌─────────┐          ┌─────────┐          │
│    │ GPU 1   │          │ GPU 2   │          │ GPU 3   │          │
│    │(Worker) │          │(Worker) │          │(Worker) │          │
│    └─────────┘          └─────────┘          └─────────┘          │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

### Capacity Planning

```bash
# Current usage metrics
du -sh /app/data/matches  # Storage per match
# Typical: 2-5 GB per match

# Estimate future needs
# 100 matches/month × 3 GB average = 300 GB/month
# Annual: ~3.6 TB

# Database growth
docker compose exec timescale psql -U postgres -d basketball -c "
SELECT hypertable_name, 
       pg_size_pretty(total_bytes) as total_size,
       pg_size_pretty(total_bytes / 
           (SELECT count(*) FROM matches)) as per_match
FROM timescaledb_information.hypertable_compression_stats;
"
```

---

## Appendix

### Useful SQL Queries

```sql
-- Jobs summary
SELECT status, count(*) as count,
       avg(total_runtime_seconds) as avg_runtime,
       sum(total_runtime_seconds) / 3600 as total_hours
FROM jobs
WHERE created_at > NOW() - INTERVAL '7 days'
GROUP BY status;

-- Slowest matches
SELECT j.id, j.youtube_url, j.total_runtime_seconds,
       j.gpu_runtime_seconds, j.finished_at - j.started_at as wall_time
FROM jobs j
WHERE j.status = 'done'
ORDER BY j.total_runtime_seconds DESC
LIMIT 10;

-- Events by type
SELECT event_type, count(*) as count,
       avg(confidence) as avg_confidence
FROM events
WHERE match_id = '{match_id}'
GROUP BY event_type
ORDER BY count DESC;

-- Storage usage by match
SELECT m.id, m.name, 
       pg_size_pretty(sum(pg_column_size(t.*))) as tracking_size,
       (SELECT count(*) FROM events e WHERE e.match_id = m.id) as event_count
FROM matches m
JOIN tracking_data t ON t.match_id = m.id
GROUP BY m.id, m.name
ORDER BY sum(pg_column_size(t.*)) DESC
LIMIT 20;
```

### Redis Commands

```bash
# Stream info
XINFO STREAM detections
XINFO GROUPS detections
XLEN detections

# Consumer lag
XPENDING detections tracking-group

# Memory usage
INFO memory
MEMORY DOCTOR

# Slow log
SLOWLOG GET 10
```

### Docker Commands

```bash
# Resource usage
docker stats --no-stream

# Container details
docker inspect basketball-vision-core-gpu | jq '.[0].State'

# Network debugging
docker network inspect basketball_default

# Volume management
docker volume ls
docker volume inspect basketball_postgres_data
```

---

## Change Log

| Date | Author | Changes |
|------|--------|---------|
| 2024-01-15 | @author | Initial version |
| | | |

