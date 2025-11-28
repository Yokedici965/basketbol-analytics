# 🏗️ System Architecture

> Basketball Analytics Platform - Technical Architecture Documentation

---

## Table of Contents

- [Overview](#overview)
- [Design Principles](#design-principles)
- [Hardware Architecture](#hardware-architecture)
- [Service Architecture](#service-architecture)
- [Data Architecture](#data-architecture)
- [Communication Patterns](#communication-patterns)
- [Storage Architecture](#storage-architecture)
- [Security Architecture](#security-architecture)
- [Deployment Topologies](#deployment-topologies)

---

## Overview

Basketball Analytics is designed as a **single GPU node** platform that can process offline basketball matches from YouTube, extract tracking data, detect game events, and provide tactical analysis through a SaaS interface.

### Core Objectives

1. **Offline-First**: Process recorded matches, not live streams (initially)
2. **Single Node**: All services run on one GPU node (A100/H100)
3. **Portable**: Easy migration between cloud providers/hardware
4. **Cost-Effective**: Optimize GPU utilization per match
5. **Scalable Design**: Architecture supports future multi-node expansion

---

## Design Principles

### 1. Monorepo Structure
All services, models, scripts, and infrastructure in one repository for:
- Atomic commits across service boundaries
- Simplified dependency management
- Unified CI/CD pipeline

### 2. Container-First
Every service runs in Docker containers:
- Reproducible environments
- Easy scaling and orchestration
- GPU resource isolation

### 3. Stream-Based Processing
Redis Streams for inter-service communication:
- Decoupled services
- Backpressure handling
- Replay capability

### 4. Configuration via Environment
All configuration through `.env` files:
- No secrets in code
- Environment-specific configs
- Easy topology changes

---

## Hardware Architecture

### Single GPU Node (Production)

```
┌─────────────────────────────────────────────────────────┐
│                    GPU Node (A100/H100)                 │
├─────────────────────────────────────────────────────────┤
│  CPU: AMD EPYC / Intel Xeon (32+ cores)                │
│  RAM: 96-128 GB DDR4/DDR5                              │
│  GPU: NVIDIA A100-80GB or H100-80GB                    │
│  Storage: 1-2 TB NVMe (RAID0 recommended)              │
│  Network: 10 Gbps                                       │
│  OS: Ubuntu 22.04 LTS                                   │
├─────────────────────────────────────────────────────────┤
│  Software Stack:                                        │
│  ├─ NVIDIA Driver 535+                                 │
│  ├─ CUDA 12.x                                          │
│  ├─ NVIDIA Container Toolkit                           │
│  ├─ Docker 24.0+ with Compose Plugin                   │
│  └─ TensorRT 8.6+                                      │
└─────────────────────────────────────────────────────────┘
```

### Memory Architecture

```
┌─────────────────────────────────────────────────────────┐
│                    Memory Layout                         │
├─────────────────────────────────────────────────────────┤
│                                                         │
│  System RAM (128 GB)                                    │
│  ├─ OS & Services: ~8 GB                               │
│  ├─ TimescaleDB: ~16 GB (shared_buffers)               │
│  ├─ Redis: ~8 GB                                       │
│  └─ /dev/shm Ring Buffer: 32 GB                        │
│                                                         │
│  GPU VRAM (80 GB)                                       │
│  ├─ YOLO TRT Engine: ~2 GB                             │
│  ├─ Pose Model: ~1 GB                                  │
│  ├─ ReID Model: ~0.5 GB                                │
│  ├─ OCR Model: ~0.5 GB                                 │
│  ├─ ST-GCN: ~1 GB                                      │
│  ├─ ActionFormer: ~4 GB                                │
│  └─ Inference Workspace: ~60 GB                        │
│                                                         │
└─────────────────────────────────────────────────────────┘
```

### Shared Memory (Critical Configuration)

⚠️ **Docker containers default to 64MB shm_size which is insufficient!**

```yaml
# docker-compose.worker.yml
services:
  vision-core-gpu:
    shm_size: '32g'
    ipc: host
    ulimits:
      memlock: -1
    volumes:
      - /dev/shm:/dev/shm
```

**SHM Reaper Script** (prevents zombie memory segments):
```python
# Runs at service startup
import os, glob
for f in glob.glob("/dev/shm/psm_*"):
    try:
        os.unlink(f)
    except OSError:
        pass
```

---

## Service Architecture

### Service Catalog

| Service | Purpose | GPU | Port |
|---------|---------|-----|------|
| `video-ingest` | YouTube download, NVDEC decode | ✓ | - |
| `vision-core-gpu` | YOLO detection (TensorRT) | ✓ | - |
| `tracking-association` | ByteTrack/BoT-SORT | ✗ | - |
| `ocr-worker` | Jersey number OCR | ✓ | - |
| `event-reasoning` | Event detection logic | ✗ | - |
| `court-mapper` | Calibration & zones | ✗ | - |
| `tactical-analytics` | ST-GCN + ActionFormer | ✓ | - |
| `db-writer` | Batch DB inserts | ✗ | - |
| `data-api-gateway` | REST API (FastAPI) | ✗ | 8000 |
| `dashboard-web` | React frontend | ✗ | 3000 |
| `hitl-review-ui` | Review interface | ✗ | 3001 |
| `job-scheduler` | Job orchestration | ✗ | - |

### Service Communication Flow

```
                    ┌─────────────────────────────────────┐
                    │           YouTube URL                │
                    └───────────────┬─────────────────────┘
                                    │
                                    ▼
┌───────────────────────────────────────────────────────────────────────┐
│                          VIDEO INGEST                                  │
│  yt-dlp download → FFmpeg segment (10-15min) → NVDEC decode           │
│                                                                        │
│  Output: Frame batches → /dev/shm ring buffer                         │
│  Stream: raw_frames_meta (shm_key, shape, pts)                        │
└───────────────────────────────────┬───────────────────────────────────┘
                                    │
                                    ▼
┌───────────────────────────────────────────────────────────────────────┐
│                        VISION CORE (GPU)                               │
│  TensorRT YOLO → FP16 → batch_size=64 → ~180 FPS (A100)               │
│                                                                        │
│  Input: /dev/shm frames (zero-copy to GPU)                            │
│  Output: detections stream (bbox, class, confidence)                   │
└───────────────────────────────────┬───────────────────────────────────┘
                                    │
                    ┌───────────────┴───────────────┐
                    ▼                               ▼
┌─────────────────────────────┐   ┌─────────────────────────────┐
│    TRACKING ASSOCIATION      │   │        OCR WORKER           │
│  ByteTrack → BoT-SORT        │   │  Keyframe select → STN      │
│  +CMC +ReID                  │   │  → PARSeq → Voting          │
│                              │   │                             │
│  Output: tracks stream       │   │  Output: jersey numbers     │
│  (track_id, team_id)         │   │  (player_id, number)        │
└──────────────┬───────────────┘   └─────────────────────────────┘
               │
               ▼
┌───────────────────────────────────────────────────────────────────────┐
│                        EVENT REASONING                                 │
│  Heuristics + ML → shot_attempt, steal, block, assist                  │
│                                                                        │
│  Input: tracks, court_coords, possessor_id                            │
│  Output: events stream (type, confidence, zone)                        │
└───────────────────────────────────┬───────────────────────────────────┘
                                    │
                                    ▼
┌───────────────────────────────────────────────────────────────────────┐
│                         DB WRITER                                      │
│  Batch INSERT → TimescaleDB Hypertables                               │
│  Idempotent UPSERT (crash recovery)                                   │
│                                                                        │
│  Tables: tracking_data, events, tactical_events                        │
└───────────────────────────────────────────────────────────────────────┘
```

---

## Data Architecture

### Database Schema (TimescaleDB)

```sql
-- Tracking data hypertable (frame-level)
CREATE TABLE tracking_data (
    time           TIMESTAMPTZ NOT NULL,
    match_id       UUID NOT NULL,
    frame_idx      INTEGER NOT NULL,
    track_id       INTEGER NOT NULL,
    class          VARCHAR(20),  -- player, ball, referee
    bbox           FLOAT[4],     -- x, y, w, h
    team_id        INTEGER,
    player_id      UUID,
    jersey_number  INTEGER,
    possessor_id   INTEGER,
    court_x        FLOAT,
    court_y        FLOAT,
    pose_keypoints JSONB,
    confidence     FLOAT
);

SELECT create_hypertable('tracking_data', 'time', 
    chunk_time_interval => INTERVAL '1 day');

-- Compression policy
ALTER TABLE tracking_data SET (
    timescaledb.compress,
    timescaledb.compress_segmentby = 'match_id'
);
SELECT add_compression_policy('tracking_data', INTERVAL '3 days');

-- Events hypertable
CREATE TABLE events (
    time           TIMESTAMPTZ NOT NULL,
    match_id       UUID NOT NULL,
    event_type     VARCHAR(50) NOT NULL,
    player_id      UUID,
    team_id        INTEGER,
    zone_id        VARCHAR(20),
    confidence     FLOAT,
    court_x        FLOAT,
    court_y        FLOAT,
    metadata       JSONB
);

SELECT create_hypertable('events', 'time');

-- Tactical events
CREATE TABLE tactical_events (
    time           TIMESTAMPTZ NOT NULL,
    match_id       UUID NOT NULL,
    set_type       VARCHAR(50),  -- pnr, horns, iso, press, ato
    start_ts       TIMESTAMPTZ,
    end_ts         TIMESTAMPTZ,
    result         VARCHAR(20),  -- score, turnover, foul
    defense_type   VARCHAR(50),
    metadata       JSONB
);

SELECT create_hypertable('tactical_events', 'time');

-- Jobs table
CREATE TABLE jobs (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id               UUID REFERENCES users(id),
    match_id              UUID,
    youtube_url           TEXT NOT NULL,
    status                VARCHAR(20) DEFAULT 'queued',
    priority              INTEGER DEFAULT 0,
    created_at            TIMESTAMPTZ DEFAULT NOW(),
    started_at            TIMESTAMPTZ,
    finished_at           TIMESTAMPTZ,
    gpu_runtime_seconds   FLOAT,
    total_runtime_seconds FLOAT,
    error_message         TEXT
);

-- Users table
CREATE TABLE users (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email         VARCHAR(255) UNIQUE NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    role          VARCHAR(20) DEFAULT 'user',
    credits       INTEGER DEFAULT 0,
    plan          VARCHAR(50),
    created_at    TIMESTAMPTZ DEFAULT NOW()
);

-- Indexes
CREATE INDEX idx_tracking_match_frame ON tracking_data (match_id, frame_idx);
CREATE INDEX idx_tracking_match_player ON tracking_data (match_id, player_id, time);
CREATE INDEX idx_events_match_type ON events (match_id, event_type);
CREATE INDEX idx_jobs_status ON jobs (status, created_at);
```

### Redis Streams Schema

```
┌─────────────────────────────────────────────────────────────────────┐
│                      Redis Streams                                   │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  raw_frames_meta                                                    │
│  └─ {match_id, segment_id, batch_id, shm_key, shape, dtype,        │
│      pts_start, pts_end}                                            │
│                                                                     │
│  detections                                                         │
│  └─ {match_id, frame_idx, pts, resize_scale,                       │
│      detections: [{class, conf, bbox}...]}                          │
│                                                                     │
│  tracks                                                             │
│  └─ {match_id, frame_idx, pts,                                     │
│      tracks: [{track_id, class, bbox, score, team_id}...]}         │
│                                                                     │
│  tracks_enriched                                                    │
│  └─ {match_id, frame_idx, pts,                                     │
│      tracks: [{...track, jersey_number, court_x, court_y}...]}     │
│                                                                     │
│  audio_events                                                       │
│  └─ {match_id, ts, event_type, confidence}                         │
│                                                                     │
│  events                                                             │
│  └─ {match_id, ts, event_type, player_id, team_id,                 │
│      zone_id, confidence, metadata}                                 │
│                                                                     │
│  tactical_events                                                    │
│  └─ {match_id, start_ts, end_ts, set_type, result}                 │
│                                                                     │
│  human_review_queue                                                 │
│  └─ {event_id, match_id, confidence, priority}                     │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

### Consumer Group Pattern

```python
# Each worker uses consumer groups for reliability
import redis.asyncio as redis

async def consume_stream(stream_name: str, group: str, consumer: str):
    r = redis.Redis()
    
    # Create group if not exists
    try:
        await r.xgroup_create(stream_name, group, id='0', mkstream=True)
    except redis.ResponseError:
        pass  # Group exists
    
    while True:
        # Read with blocking
        messages = await r.xreadgroup(
            groupname=group,
            consumername=consumer,
            streams={stream_name: '>'},
            count=100,
            block=5000
        )
        
        for stream, items in messages:
            for msg_id, data in items:
                try:
                    await process_message(data)
                    await r.xack(stream_name, group, msg_id)
                except RetriableError:
                    # Will be claimed later
                    pass
                except FatalError:
                    await r.xack(stream_name, group, msg_id)
                    await log_error(msg_id, data)
```

---

## Communication Patterns

### Zero-Copy Frame Transfer

```
┌─────────────────────────────────────────────────────────────────────┐
│                    /dev/shm Ring Buffer                              │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  video-ingest                     vision-core-gpu                   │
│       │                                  │                          │
│       │  1. Decode frame                 │                          │
│       │                                  │                          │
│       │  2. Write to SHM slot            │                          │
│       │     (numpy → shared_memory)      │                          │
│       │                                  │                          │
│       │  3. Publish metadata             │                          │
│       │     to Redis                     │                          │
│       │─────────────────────────────────▶│                          │
│       │                                  │                          │
│       │                                  │  4. Read metadata        │
│       │                                  │                          │
│       │                                  │  5. Map SHM to numpy     │
│       │                                  │     (zero-copy)          │
│       │                                  │                          │
│       │                                  │  6. GPU transfer         │
│       │                                  │     (cudaMemcpy)         │
│       │                                  │                          │
└─────────────────────────────────────────────────────────────────────┘

Ring Buffer Structure:
┌──────┬──────┬──────┬──────┬──────┬──────┬──────┬──────┐
│Slot 0│Slot 1│Slot 2│Slot 3│Slot 4│Slot 5│Slot 6│Slot 7│
└──────┴──────┴──────┴──────┴──────┴──────┴──────┴──────┘
   ▲                                              │
   └──────────────── Circular ────────────────────┘

Backpressure: When usage > 80%, ingest throttles or drops frames
```

### Batch Processing Strategy

**❌ Don't: Frame-by-frame Redis writes**
```python
# Bad: 30 writes/second per stream
for frame in frames:
    redis.xadd('detections', frame_data)
```

**✅ Do: Batch writes**
```python
# Good: 1 write per 30 frames
batch = []
for frame in frames:
    batch.append(frame_data)
    if len(batch) >= 30:
        redis.xadd('detections', {'batch': json.dumps(batch)})
        batch = []
```

---

## Storage Architecture

### Directory Structure

```
/app/data/                          # STORAGE_ROOT
├── postgres/                       # TimescaleDB data directory
│   └── pgdata/
├── redis/                          # Redis persistence
│   ├── dump.rdb
│   └── appendonly.aof
├── matches/                        # Processed match data
│   └── {match_id}/
│       ├── raw/                    # Original segments
│       │   ├── segment_01.mp4
│       │   └── segment_02.mp4
│       ├── frames/                 # Extracted keyframes
│       ├── tracks/                 # Tracking output
│       ├── events/                 # Event JSON
│       └── highlights/             # Highlight clips
├── models/                         # Model weights
│   └── engines/
│       ├── yolov8/
│       │   └── a100.engine
│       ├── pose/
│       ├── reid/
│       └── ocr/
└── backups/                        # Database backups
    ├── daily/
    └── weekly/
```

### Storage Abstraction

```python
# packages/core/storage.py
from pathlib import Path
from config import settings

class StorageManager:
    def __init__(self):
        self.root = Path(settings.STORAGE_ROOT)
    
    def get_match_path(self, match_id: str) -> Path:
        path = self.root / "matches" / match_id
        path.mkdir(parents=True, exist_ok=True)
        return path
    
    def get_model_path(self, name: str, version: str, gpu: str = "a100") -> Path:
        return self.root / "models" / "engines" / name / f"{gpu}.engine"
    
    def get_backup_path(self, backup_type: str = "daily") -> Path:
        return self.root / "backups" / backup_type
```

### Sync Strategy (rclone)

```bash
# GPU Node → Local PC (replaces rsync for better performance)
rclone sync \
    --transfers=16 \
    --multi-thread-streams=4 \
    --progress \
    gpu:/app/data/matches \
    local:/archive/matches

# Performance: 4-10x faster than rsync for high-latency connections
```

---

## Security Architecture

### Network Isolation

```
┌─────────────────────────────────────────────────────────────────────┐
│                       External Network                               │
│                                                                     │
│  ┌───────────────────────────────────────────────────────────────┐ │
│  │                     Reverse Proxy                              │ │
│  │                    (Nginx/Traefik)                             │ │
│  │                                                                │ │
│  │  Port 80 ──────▶ HTTPS Redirect                               │ │
│  │  Port 443 ─────▶ TLS Termination ──▶ Internal Network         │ │
│  │                                                                │ │
│  └───────────────────────────────────────────────────────────────┘ │
│                              │                                      │
│                              ▼                                      │
│  ┌───────────────────────────────────────────────────────────────┐ │
│  │                   Docker Internal Network                      │ │
│  │                                                                │ │
│  │  ┌─────────┐   ┌─────────┐   ┌─────────┐   ┌─────────┐       │ │
│  │  │   API   │   │  Redis  │   │Timescale│   │ Workers │       │ │
│  │  │  :8000  │   │  :6379  │   │  :5432  │   │         │       │ │
│  │  └─────────┘   └─────────┘   └─────────┘   └─────────┘       │ │
│  │       ▲              │              │                         │ │
│  │       │              └──────────────┴─── Internal Only ───────│ │
│  │       │                                                       │ │
│  └───────│───────────────────────────────────────────────────────┘ │
│          │                                                         │
│          └─ Only exposed service                                   │
└─────────────────────────────────────────────────────────────────────┘
```

### Authentication Flow

```
┌─────────────────────────────────────────────────────────────────────┐
│                        JWT Authentication                            │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  1. Login                                                           │
│     POST /auth/login {email, password}                              │
│           │                                                         │
│           ▼                                                         │
│     Validate credentials                                            │
│           │                                                         │
│           ▼                                                         │
│     Generate tokens:                                                │
│     ├─ Access Token (15 min, in response body)                     │
│     └─ Refresh Token (7 days, HttpOnly cookie)                     │
│                                                                     │
│  2. API Request                                                     │
│     GET /matches                                                    │
│     Authorization: Bearer <access_token>                            │
│           │                                                         │
│           ▼                                                         │
│     Validate JWT signature + expiry                                 │
│           │                                                         │
│           ▼                                                         │
│     Extract user_id, role                                          │
│           │                                                         │
│           ▼                                                         │
│     Role-based access control                                       │
│                                                                     │
│  3. Token Refresh                                                   │
│     POST /auth/refresh (with HttpOnly cookie)                       │
│           │                                                         │
│           ▼                                                         │
│     Validate refresh token                                          │
│           │                                                         │
│           ▼                                                         │
│     Issue new access token                                          │
│     Rotate refresh token                                            │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

### Redis Security

```yaml
# redis.conf
requirepass ${REDIS_PASSWORD}
bind 127.0.0.1  # Internal only

# Future: TLS configuration (when multi-node)
# tls-port 6379
# tls-cert-file /path/to/redis.crt
# tls-key-file /path/to/redis.key
# tls-ca-cert-file /path/to/ca.crt
```

---

## Deployment Topologies

### Topology 1: Single Node (Default)

```
┌─────────────────────────────────────────────────────────────────────┐
│                        GPU Node (A100/H100)                         │
│                                                                     │
│  ┌─────────────────────────────────────────────────────────────┐  │
│  │                    docker-compose.worker.yml                  │  │
│  │                                                               │  │
│  │  ┌─────────┐ ┌─────────┐ ┌─────────┐ ┌─────────┐           │  │
│  │  │Timescale│ │  Redis  │ │   API   │ │Dashboard│           │  │
│  │  └─────────┘ └─────────┘ └─────────┘ └─────────┘           │  │
│  │                                                               │  │
│  │  ┌─────────┐ ┌─────────┐ ┌─────────┐ ┌─────────┐           │  │
│  │  │ Ingest  │ │ Vision  │ │Tracking │ │ Events  │           │  │
│  │  └─────────┘ └─────────┘ └─────────┘ └─────────┘           │  │
│  └─────────────────────────────────────────────────────────────┘  │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

### Topology 2: Separated Web + GPU

```
┌─────────────────────────────┐      ┌─────────────────────────────┐
│        VPS (Web Node)       │      │      GPU Node (Workers)      │
│                             │      │                             │
│  ┌───────────────────────┐ │      │  ┌───────────────────────┐ │
│  │ docker-compose.dev.yml │ │      │  │docker-compose.worker │ │
│  │                       │ │      │  │                       │ │
│  │  ┌─────┐ ┌─────────┐ │ │      │  │  ┌─────────┐         │ │
│  │  │ API │ │Dashboard│ │ │      │  │  │ Ingest  │         │ │
│  │  └─────┘ └─────────┘ │ │      │  │  └─────────┘         │ │
│  │                       │ │      │  │                       │ │
│  │  ┌───────────────────┐│ │      │  │  ┌─────────┐         │ │
│  │  │    Timescale      ││ │◀────▶│  │  │ Vision  │ (GPU)   │ │
│  │  └───────────────────┘│ │      │  │  └─────────┘         │ │
│  │                       │ │      │  │                       │ │
│  │  ┌───────────────────┐│ │      │  │  ┌─────────┐         │ │
│  │  │      Redis        ││ │◀────▶│  │  │Tracking │         │ │
│  │  └───────────────────┘│ │      │  │  └─────────┘         │ │
│  └───────────────────────┘ │      │  └───────────────────────┘ │
│                             │      │                             │
└─────────────────────────────┘      └─────────────────────────────┘

Configuration:
- VPS .env: DB_HOST=localhost, REDIS_HOST=localhost
- GPU .env: DB_HOST=vps_ip, REDIS_HOST=vps_ip (over VPN/TLS)
```

### Environment Configuration

```bash
# .env.example

# === Database ===
DB_HOST=timescale
DB_PORT=5432
DB_NAME=basketball
DB_USER=postgres
DB_PASSWORD=

# === Redis ===
REDIS_HOST=redis
REDIS_PORT=6379
REDIS_PASSWORD=

# === Storage ===
STORAGE_ROOT=/app/data

# === GPU ===
GPU_DEVICE=0
BATCH_SIZE=32
SHM_SIZE=8g

# === Auth ===
JWT_SECRET=
JWT_ACCESS_EXPIRE_MINUTES=15
JWT_REFRESH_EXPIRE_DAYS=7

# === Costs ===
GPU_HOURLY_COST=2.50
```

---

## Performance Considerations

### GPU Utilization Targets

| Stage | Target GPU% | Notes |
|-------|-------------|-------|
| YOLO Detection | 70-85% | Batch size tuning critical |
| Pose Estimation | 60-75% | Run in parallel with detection |
| ReID | 40-50% | Triggered on ID loss only |
| OCR | 30-40% | Keyframes only |
| ST-GCN | 50-60% | Downsampled FPS |
| ActionFormer | 70-80% | Offline batch processing |

### Bottleneck Analysis

1. **Video Decode**: NVDEC removes CPU bottleneck
2. **Host→GPU Transfer**: /dev/shm zero-copy minimizes
3. **Redis**: Batch writes prevent throughput limit
4. **DB Writes**: Async batched inserts
5. **Network I/O**: rclone parallel transfers

### H100 vs A100 Recommendations

| Workload | A100 | H100 | Recommendation |
|----------|------|------|----------------|
| YOLO Detection | ✓ | ✓ | A100 sufficient |
| ByteTrack | ✓ | ✓ | CPU-bound |
| BoT-SORT + ReID | ✓ | ✓ | A100 sufficient |
| OCR (PARSeq) | ✓ | ✓ | A100 sufficient |
| **ST-GCN Training** | ✓ | ✓✓ | H100 2x faster |
| **ActionFormer** | ✓ | ✓✓✓ | H100 3x faster (FP8) |

> **Note**: H100's Transformer Engine with FP8 provides significant speedup for ActionFormer. Consider H100 if tactical analysis is primary use case.

---

## Future Considerations

### Multi-GPU Scaling

```
Future: Multi-GPU data parallelism
┌─────────────────────────────────────────────────────────────────────┐
│  GPU 0: Detection + Tracking                                        │
│  GPU 1: Pose + ReID + OCR                                           │
│  GPU 2: ST-GCN + ActionFormer                                       │
│  GPU 3: Training (active learning)                                  │
└─────────────────────────────────────────────────────────────────────┘
```

### Live Streaming (Phase 6)

```
Future: DeepStream-based live pipeline
┌─────────────────────────────────────────────────────────────────────┐
│  RTMP Input → DeepStream → Lightweight Event → WebSocket Push       │
│  Latency target: <2 seconds                                         │
└─────────────────────────────────────────────────────────────────────┘
```

---

## References

- [TimescaleDB Best Practices](https://docs.timescale.com/timescaledb/latest/how-to-guides/hypertables/best-practices/)
- [Redis Streams](https://redis.io/docs/data-types/streams/)
- [NVIDIA TensorRT](https://developer.nvidia.com/tensorrt)
- [Docker Shared Memory](https://docs.docker.com/engine/reference/run/#runtime-constraints-on-resources)
- [TVCalib Sports Field Registration](https://github.com/MM4SPA/tvcalib)

