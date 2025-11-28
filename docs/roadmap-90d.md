# 📅 90-Day Development Roadmap

> Basketball Analytics Platform - Phase-by-Phase Implementation Plan

---

## Overview

This roadmap spans **90 working days** organized into **6 phases**, each containing **cards (K)** that represent discrete, deliverable units of work.

### Assumptions

- 1 full-time developer (or 2 part-time)
- 5 working days per week
- Single GPU node (A100 or H100)
- Offline processing focus (live streaming is optional Phase 6)

### Milestones

| Day | Milestone |
|-----|-----------|
| **Day 15** | Foundation complete - Node ready, monorepo structure, basic CI/CD |
| **Day 30** | MVP Pipeline - YouTube → Detection → Tracking → Basic Events → UI |
| **Day 45** | Broadcast Quality - Identity, OCR, ReID, BoT-SORT tracking |
| **Day 60** | Full Analytics - Court calibration, zones, highlights, HITL |
| **Day 75** | SaaS Ready - Auth, credits, scheduler, admin panel |
| **Day 90** | Tactical AI - ST-GCN, ActionFormer, active learning |

---

## Phase Reference

When referencing tasks, use format: `F{phase}-K{card}` (e.g., `F1-K4` = Phase 1, Card 4)

---

## 📍 Phase 0: Foundation & DevOps (Days 1-15)

**Goal**: Establish infrastructure, development workflow, and baseline tooling.

### Week 1: GPU Node & Monorepo Setup

#### Day 1 — GPU Node Preparation (F0-K1)
- [ ] Install Ubuntu 22.04 LTS
- [ ] System update: `apt update && apt upgrade`
- [ ] Configure hostname, timezone, SSH keys
- [ ] Install base packages: `build-essential, git, curl, htop, nload`
- [ ] SSH hardening: `PermitRootLogin no`, `PasswordAuthentication no`
- [ ] Firewall: `ufw default deny`, allow 22/80/443
- [ ] Install fail2ban with SSH jail

**Acceptance**: SSH key-only login works, firewall active

#### Day 2 — NVIDIA Driver & Docker (F0-K1)
- [ ] Install NVIDIA driver (535+)
- [ ] Verify with `nvidia-smi`
- [ ] Install Docker + Docker Compose plugin
- [ ] Configure NVIDIA runtime as default in `daemon.json`
- [ ] Test: `docker run --rm --gpus all nvidia/cuda:12.0-base nvidia-smi`

**Acceptance**: GPU visible inside Docker container

#### Day 3 — NVIDIA Container Toolkit & Docker Config (F0-K1, F0-K10)
- [ ] Install NVIDIA Container Toolkit
- [ ] Configure `/etc/docker/daemon.json`:
  ```json
  {
    "default-runtime": "nvidia",
    "log-driver": "json-file",
    "log-opts": {
      "max-size": "50m",
      "max-file": "3"
    }
  }
  ```
- [ ] Setup Docker group for sudo-less usage
- [ ] Test GPU container with TensorRT sample

**Acceptance**: TensorRT inference runs in container

#### Day 4 — Monorepo Structure (F0-K2)
- [ ] Create repository structure:
  ```
  services/, infra/, models/, scripts/, data/, docs/, .github/workflows/
  ```
- [ ] Create minimal services with:
  - `main.py` / entrypoint
  - `config.py` (ENV-based)
  - `GET /health` endpoint
- [ ] Setup `legacy/` for PoC code
- [ ] Initial commit & push to GitHub

**Acceptance**: `git clone` + structure matches plan

#### Day 5 — Docker Compose Files (F0-K2, F0-K4)
- [ ] Create `infra/docker-compose.dev.yml`:
  - Timescale, Redis, data-api-gateway, dashboard-web
- [ ] Create `infra/docker-compose.worker.yml`:
  - Redis, Timescale, video-ingest, vision-core-gpu, tracking, etc.
- [ ] Verify both stacks start with `/health` endpoints

**Acceptance**: Both compose files start successfully

---

### Week 2: Database, Redis, Storage, CI

#### Day 6 — Development Workflow (F0-K3)
- [ ] Setup local venv + `requirements-dev.txt`
- [ ] Document workflow: Local → GitHub → GPU pull → compose up
- [ ] Test change → push → pull → rebuild cycle

**Acceptance**: Code changes deploy via git pull + compose up

#### Day 7 — TimescaleDB & Redis Setup (F0-K5)
- [ ] Add Timescale/Postgres to compose files
- [ ] Configure Redis with `appendonly yes`
- [ ] Apply timescaledb-tune recommendations
- [ ] Create initial migration files for:
  - `tracking_data`
  - `events`

**Acceptance**: Test INSERT/SELECT on hypertables works

#### Day 8 — Redis Streams Design (F0-K5)
- [ ] Define stream names:
  - `raw_frames_meta`, `detections`, `tracks`, `tracks_enriched`
  - `audio_events`, `events`, `tactical_events`, `human_review_queue`
- [ ] Create test script: XADD/XREAD/XGROUP
- [ ] Design batch-based payload format

**Acceptance**: Consumer group read/write works

#### Day 9 — Storage Abstraction (F0-K6)
- [ ] Create `data/` directory structure:
  ```
  data/postgres/, data/redis/, data/matches/, data/models/, data/backups/
  ```
- [ ] Mount as volumes in compose files
- [ ] Implement `storage.py`:
  - `get_match_path(match_id)`
  - `get_model_path(name, version)`
- [ ] Set `STORAGE_ROOT=/app/data` ENV

**Acceptance**: Storage abstraction usable across services

#### Day 10 — Secrets, Pre-commit, CI (F0-K7, F0-K8, F0-K10)
- [ ] Create `.env.example` with all config keys
- [ ] Add `.env` to `.gitignore`
- [ ] Implement Pydantic Settings class
- [ ] Setup `.pre-commit-config.yaml`: black, isort, ruff, mypy
- [ ] Create `.github/workflows/lint-and-test.yml`
- [ ] Standardize JSON stdout logging

**Acceptance**: CI runs lint + tests on push

---

### Week 3: Metrics, Benchmark, Bootstrap

#### Day 11 — Health & Metrics v0 (F0-K9)
- [ ] Add `GET /health` → `{"status": "ok"}` to all services
- [ ] Add `GET /metrics` Prometheus endpoint
- [ ] Add Prometheus + Grafana to compose
- [ ] Implement initial metrics: `app_build_info`, `frames_processed_total`

**Acceptance**: Grafana shows service health

#### Day 12 — Docker Shared Memory Tuning (F0-K11)
- [ ] Configure for vision services:
  ```yaml
  shm_size: "32g"
  ipc: "host"
  ulimits:
    memlock: -1
  volumes:
    - /dev/shm:/dev/shm
  ```
- [ ] Test with 1080p batch writes to SHM
- [ ] Verify no `Bus error` or OOM

**Acceptance**: Large frames transfer via /dev/shm

#### Day 13 — SHM Reaper Script (F0-K11)
- [ ] Add entrypoint cleanup:
  ```python
  for f in glob.glob("/dev/shm/psm_*"):
      try: os.unlink(f)
      except: pass
  ```
- [ ] Implement SharedMemoryManager with context managers
- [ ] Test service restart leaves /dev/shm clean

**Acceptance**: No zombie shared memory after crashes

#### Day 14 — Mini Benchmark & Model Registry (F0-K12, F0-K13)
- [ ] Create `scripts/bench/run_bench.py`
- [ ] Generate 10-minute synthetic 1080p video
- [ ] Benchmark YOLO TRT: fps, gpu_util, bandwidth
- [ ] Create model-registry structure:
  - `model_name`, `version`, `target_gpu`, paths
- [ ] Create `scripts/build_engine.py` skeleton

**Acceptance**: Benchmark results in `docs/benchmarks.md`

#### Day 15 — Bootstrap Script & Housekeeping (F0-K10, F0-K14)
- [ ] Create `infra/bootstrap.sh`:
  - OS update, Docker, NVIDIA toolkit
  - Repo clone, .env setup
  - Idempotent execution
- [ ] Setup cron: `docker system prune`, Timescale vacuum
- [ ] Add disk usage alert (>85%)
- [ ] Test on fresh node

**Acceptance**: New node ready in 10-15 minutes via bootstrap.sh

---

## 🎥 Phase 1: Offline Vision MVP (Days 16-30)

**Goal**: End-to-end pipeline from YouTube URL to basic shot events in UI.

### Week 4: Job Model, Ingest, Decode

#### Day 16 — Job Model & CLI Entry (F1-K1)
- [ ] Create `jobs` table schema
- [ ] Implement `scripts/run_offline_job.py`:
  - CLI: `--job-id`, `--youtube-url`
  - Job lifecycle: queued → running → done/failed

**Acceptance**: Job starts via CLI command

#### Day 17 — Video Ingest: Download & Segment (F1-K2)
- [ ] Implement `video-ingest` service
- [ ] yt-dlp YouTube download
- [ ] FFmpeg segmentation (10-15 min chunks)
- [ ] Store segments in `matches/{match_id}/raw/`

**Acceptance**: YouTube video downloads and segments

#### Day 18 — NVDEC Decode (F1-K2)
- [ ] Integrate NVDEC decoder
- [ ] FFmpeg fallback for unsupported formats
- [ ] Benchmark CPU vs NVDEC throughput (1080p 60fps)
- [ ] Output frames as numpy/torch tensors

**Acceptance**: NVDEC decodes faster than CPU

#### Day 19 — SHM Ring Buffer (F1-K3)
- [ ] Implement ring buffer in /dev/shm
- [ ] Write frame batches from video-ingest
- [ ] Publish metadata to `raw_frames_meta` stream
- [ ] Consumer reads SHM pointer, copies to GPU
- [ ] Backpressure at 80% SHM usage

**Acceptance**: 10-min video processes without OOM

#### Day 20 — YOLO TensorRT Inference (F1-K4)
- [ ] Export YOLOv8/v11 to ONNX
- [ ] Build TRT engine: FP16, dynamic shapes
- [ ] Load engine in vision-core-gpu
- [ ] Batch inference (32-64)
- [ ] Record fps, gpu_util metrics

**Acceptance**: GPU 70-90% utilized during inference

---

### Week 5: Detection → Tracking → Events → DB → UI

#### Day 21 — Detection Pipeline (F1-K5)
- [ ] Post-process TRT output
- [ ] Scale bboxes to original resolution
- [ ] Write to `detections` stream:
  - `frame_idx, pts, match_id, detections[]`

**Acceptance**: Detection count matches frame count

#### Day 22 — Tracking v1: ByteTrack (F1-K6)
- [ ] Implement `tracking-association` service
- [ ] Consumer group on `detections`
- [ ] ByteTrack algorithm integration
- [ ] Output to `tracks` stream:
  - `track_id, class, bbox, score`

**Acceptance**: Stable track IDs in short sequences

#### Day 23 — Event Reasoning v1: Shots (F1-K7)
- [ ] Implement `event-reasoning` service
- [ ] Basic shot detection logic:
  - Ball near hoop + vertical velocity + possessor change
- [ ] Event types: `shot_attempt`, `shot_made`, `shot_missed`
- [ ] Include confidence scores

**Acceptance**: ~60% shot detection coverage vs manual count

#### Day 24 — TimescaleDB Persist v1 (F1-K8)
- [ ] Implement DB writer worker
- [ ] Batch INSERT to `tracking_data`, `events`
- [ ] Add indexes: `(match_id, frame_idx)`, `(match_id, ts)`

**Acceptance**: Query "shots in match X" works

#### Day 25 — API & Dashboard v1 (F1-K9, F1-K10)
- [ ] FastAPI endpoints:
  - `GET /matches`
  - `GET /matches/{id}/events`
  - `GET /matches/{id}/tracking`
- [ ] Basic UI (Streamlit or React):
  - Match selection
  - Event list (shots)
  - FGA/FGM/FG% stats

**Acceptance**: End-to-end demo: YT URL → UI shows shots

---

### Week 6: Audio, Sync, Telemetry, Storage Sync

#### Day 26 — Audio Ingest & Whistle Detection (F1-K11)
- [ ] Extract audio channel from video
- [ ] Generate spectrogram/waveform
- [ ] YAMNet-based whistle detector
- [ ] Write to `audio_events` stream

**Acceptance**: ~90% whistle detection rate

#### Day 27 — AV Sync & Drift Management (F1-K12)
- [ ] Define single "match clock" from PTS
- [ ] Normalize segment PTS resets
- [ ] Measure/log drift between audio and video events

**Acceptance**: Whistle timing aligns with visual gestures

#### Day 28 — Throughput & Cost Telemetry (F1-K13)
- [ ] Add to jobs table: `gpu_runtime_seconds`, `total_runtime_seconds`
- [ ] Prometheus metrics: `matches_per_hour`, `avg_runtime_per_match`
- [ ] Grafana job throughput dashboard

**Acceptance**: Know "minutes per match" on current hardware

#### Day 29 — Storage Sync: rclone (F1-K14)
- [ ] Implement `scripts/storage_sync/sync_to_local.py`
- [ ] Use rclone instead of rsync:
  ```bash
  rclone sync --transfers=16 --multi-thread-streams=4 ...
  ```
- [ ] Test with 50-100 GB match folder

**Acceptance**: 4-10x faster than rsync transfers

#### Day 30 — Phase 1 Wrap-up
- [ ] Process 2-3 different matches end-to-end
- [ ] Document issues and quick fixes
- [ ] Update `docs/architecture.md`, `docs/benchmarks.md`

**Acceptance**: Stable MVP pipeline documented

---

## 📺 Phase 2: Broadcast-Grade Tracking (Days 31-45)

**Goal**: Professional-quality player/ball tracking with identity resolution.

### Week 7: Vision v2, SAHI, Pose, ReID

#### Day 31 — YOLO Training Pipeline v2 (F2-K1)
- [ ] Update training config: multi-scale, mosaic, motion blur
- [ ] Create data prep script: annotations → COCO format
- [ ] Test training on A100/H100

#### Day 32 — SAHI Integration (F2-K1)
- [ ] Implement SAHI for 4K: slice → YOLO → merge
- [ ] Tune overlap and NMS parameters
- [ ] Compare distant player/ball detection

**Acceptance**: Fewer missed detections in 4K footage

#### Day 33 — Pose & ReID Integration (F2-K1)
- [ ] Integrate YOLO-Pose model
- [ ] Add OSNet for ReID embeddings
- [ ] Track-based embedding extraction
- [ ] Benchmark additional inference cost

#### Day 34 — Camera Motion Compensation Design (F2-K2)
- [ ] Extract global motion from court lines / background
- [ ] Design CMC parameters: pan_x, pan_y, zoom
- [ ] Prototype Kalman filter state structure

#### Day 35 — BoT-SORT + CMC Integration (F2-K3)
- [ ] Replace ByteTrack with BoT-SORT
- [ ] Feed CMC output to motion model
- [ ] Measure ID switch reduction vs ByteTrack

**Acceptance**: ≥50% reduction in ID switches

---

### Week 8: Global ReID, Team ID, OCR, Ball Tracking

#### Day 36 — Global ReID Gallery (F2-K4)
- [ ] Implement dynamic embedding gallery per match
- [ ] Higher weight for OCR-verified tracks
- [ ] Test ID continuity after player exits/re-enters

#### Day 37 — Team ID: Color Clustering (F2-K5)
- [ ] Extract HSV histogram from upper bbox
- [ ] K-Means/GMM: 2 teams + referees
- [ ] Temporal majority voting for `team_id`

**Acceptance**: ≥95% correct team assignment

#### Day 38 — Jersey Number OCR Pipeline (F2-K6)
- [ ] Implement `ocr-worker` service
- [ ] Keyframe selection (clearest N frames per track)
- [ ] STN for jersey ROI rectification
- [ ] PARSeq model inference
- [ ] Confidence-weighted majority voting

**Acceptance**: ≥90% jersey number accuracy in clear scenes

#### Day 39 — Ball Tracking & Possessor v2 (F2-K7)
- [ ] Separate Kalman filter for ball + physics model
- [ ] Per-frame: nearest player + ball state (held/airborne)
- [ ] Set `possessor_id` in confident frames

#### Day 40 — tracking_data v2 Schema (F2-K8)
- [ ] Add columns: `team_id`, `player_id`, `jersey_number`, `possessor_id`, `pose_keypoints`
- [ ] New indexes for player/team queries
- [ ] Test possession and heatmap queries

---

### Week 9: API v2, CVAT, Evaluation

#### Day 41 — API & Dashboard v2 (F2-K9)
- [ ] New endpoints:
  - `GET /players/{id}/tracks`
  - `GET /teams/{id}/players`
- [ ] UI: Track visualization on court (color=team, label=jersey)

#### Day 42 — CVAT Export/Import Pipeline (F2-K10)
- [ ] Create `scripts/export_to_cvat.py`
- [ ] Create `scripts/import_from_cvat.py`
- [ ] Begin building ground truth dataset

#### Day 43 — Broadcast Evaluation (F2-K10)
- [ ] Annotate 10-15 minute test set
- [ ] Measure: ID stability, team accuracy, OCR accuracy
- [ ] Document in `docs/event-validation-report.md`

#### Day 44 — Iteration Day
- [ ] Focus on worst-performing metrics
- [ ] Tune: ReID threshold, OCR crop, CMC smoothing
- [ ] Re-run evaluation

#### Day 45 — Phase 2 Stabilization
- [ ] Refactor and add unit tests
- [ ] Update `docs/benchmarks.md` with before/after

---

## 🏟️ Phase 3: Court & Zonal Analytics (Days 46-60)

**Goal**: Screen-to-court mapping, zone statistics, highlights, HITL review.

### Week 10: Court Segmentation & Calibration

#### Day 46 — Court Segmentation Model (F3-K1)
- [ ] U-Net/DeepLab for court segmentation
- [ ] Classes: lines, paint, three-point arc, rim, midcourt
- [ ] Visual validation of masks

#### Day 47 — Scene Quality Score (F3-K1)
- [ ] Derive `scene_quality_score` from segmentation
- [ ] Factor: visible court area, line confidence
- [ ] Store per-frame or per-segment

#### Day 48 — TVCalib/PnLCalib Research (F3-K2)
- [ ] Review TVCalib, PnLCalib approaches
- [ ] Design camera parameter model:
  - pan, tilt, zoom, focal length
- [ ] Plan Kalman smoothing for temporal consistency

#### Day 49 — Calibration Module Implementation (F3-K2)
- [ ] Per-frame camera parameter estimation
- [ ] Kalman smoothing over time
- [ ] Output: `court_x`, `court_y`, `homography_confidence`

**Acceptance**: Stable coordinates when player is stationary

#### Day 50 — Zone Mapping Service (F3-K3)
- [ ] Define zones: paint, midrange, corner_3, top_3, etc.
- [ ] Input: `(court_x, court_y)` → Output: `zone_id`
- [ ] Integrate with tracking and event modules

---

### Week 11: Events v2, Highlights, Zone Stats

#### Day 51 — Event Reasoning v2: Offense (F3-K4)
- [ ] New event types: `two_pt`, `three_pt`, `fast_break`, `layup_dunk`, `and_one`, `putback`, `creative_assist`
- [ ] Signals: speed, spacing, zone, possessor changes

#### Day 52 — Event Reasoning v2: Defense (F3-K5)
- [ ] New event types: `steal`, `block`, `def_rebound`, `good_contest`
- [ ] Pattern-based detection from tracks

#### Day 53 — Highlight Engine (F3-K6)
- [ ] Scoring function:
  - Event type weight
  - Score differential / game time
  - Rarity
  - Crowd noise level
- [ ] Create `highlights` table

#### Day 54 — Zone-Based Shot Charts (F3-K7)
- [ ] Materialized views: `player_zone_stats`, `team_zone_stats`
- [ ] Per-zone: FGA, FGM, FG%
- [ ] Heatmap data preparation

#### Day 55 — API & Dashboard v3 (F3-K8)
- [ ] New endpoints:
  - `GET /matches/{id}/highlights`
  - `GET /players/{id}/zone-stats`
  - `GET /teams/{id}/zone-stats`
- [ ] UI: Interactive shot chart, highlight list with video player

---

### Week 12: Validation, HITL, Coach Feedback

#### Day 56 — Event Validation Set (F3-K9)
- [ ] Select annotated match segment covering all event types
- [ ] Calculate Precision/Recall/F1 per event type

#### Day 57 — HITL Review UI (F3-K10)
- [ ] Build `hitl-review-ui` service
- [ ] List events with `0.4 ≤ confidence ≤ 0.7`
- [ ] User actions: Approve, Change type, Delete
- [ ] Log to `event_corrections` table

#### Day 58 — HITL → Training Integration (F3-K10)
- [ ] Export corrected samples to training datasets
- [ ] Implement oversampling mechanism for hard samples

#### Day 59 — Coach/Analyst Feedback Session (F3-K9)
- [ ] Review highlights, shot charts, events with domain expert
- [ ] Note issues and quick-fix opportunities

#### Day 60 — Phase 3 Closure
- [ ] Full pipeline run: YT → all analytics → UI → HITL
- [ ] Fix critical bugs
- [ ] Update runbook documentation

---

## 🔐 Phase 4: SaaS Platform (Days 61-75)

**Goal**: User accounts, authentication, job scheduling, admin panel.

### Week 13: Auth & Security

#### Day 61 — User & Auth System (F4-K1)
- [ ] Create `users` table with roles
- [ ] Implement JWT auth: access + refresh tokens
- [ ] Endpoints: `/auth/register`, `/auth/login`, `/auth/refresh`

#### Day 62 — Protected Endpoints (F4-K1)
- [ ] Add JWT middleware to protected routes
- [ ] Create admin user via migration/script

#### Day 63 — API Gateway & TLS (F4-K2)
- [ ] Setup Nginx/Traefik reverse proxy
- [ ] Self-signed or Let's Encrypt TLS
- [ ] Isolate DB/Redis to internal network only
- [ ] Configure CORS and rate limiting

#### Day 64 — Redis Security Strategy (F0-K5, F4-K2)
- [ ] Add password authentication to Redis
- [ ] Template TLS config for future multi-node
- [ ] Document Redis security best practices

#### Day 65 — Redis Performance: Batching & Metrics (F4-K4)
- [ ] Update producers to batch writes
- [ ] Add `redis_stream_lag_seconds` metric
- [ ] Monitor Redis CPU under high FPS

---

### Week 14: Scheduler, Observability, Testing

#### Day 66 — Job Scheduler Service (F4-K3)
- [ ] Create `job-scheduler` service
- [ ] Scan for `status='queued'` jobs
- [ ] Trigger worker container when GPU available
- [ ] Configurable max parallel jobs

#### Day 67 — Observability v2 (F4-K4)
- [ ] Add DCGM/nvidia-smi exporter for GPU metrics
- [ ] /dev/shm usage monitoring
- [ ] Grafana dashboards: pipeline, GPU, Redis lag

#### Day 68 — Error Handling & Recovery (F4-K5)
- [ ] Define exception classes: ValidationError, RetriableError, FatalError
- [ ] Implement XPENDING/XCLAIM for Redis Streams
- [ ] Idempotent DB upserts
- [ ] Segment-based job resumption

#### Day 69 — Test Suite & CI Gating (F4-K6)
- [ ] Unit tests: shot detection, zone mapping, OCR voting, calibration
- [ ] Integration tests: Redis → DB → API
- [ ] E2E test: short video → job → UI
- [ ] Block PR merge on test failure

#### Day 70 — Resource & Cost Management (F4-K7)
- [ ] Add `GPU_HOURLY_COST` config
- [ ] Calculate `cost_per_match`
- [ ] Dashboard: average cost per match graph

---

### Week 15: Backup, Runbook, Credits, Admin

#### Day 71 — Backup & Restore (F4-K8)
- [ ] Daily `pg_dump` script to `data/backups/`
- [ ] Periodic tar.gz for `data/matches/`
- [ ] Test restore to new directory

#### Day 72 — Operations Runbook (F4-K9)
- [ ] Document in `docs/operations-runbook.md`:
  - Starting a new job
  - Handling stuck jobs
  - Diagnosing Redis/DB issues
  - Bootstrapping new nodes

#### Day 73 — Credit System (F4-K10)
- [ ] Add `credits`, `plan` to users table
- [ ] Create `payments` table
- [ ] Business logic: buy credits, consume on job start, refund on failure

#### Day 74 — Admin Panel (F4-K11)
- [ ] Admin UI features:
  - User list with credit management
  - Job list with status
  - GPU usage charts
  - Config parameter forms

#### Day 75 — Deployment Topologies (F4-K12, F4-K13)
- [ ] Document single-node topology
- [ ] Document split VPS + GPU topology
- [ ] Test with modified .env settings
- [ ] Optional: Domain + TLS setup

**Milestone**: Fully functional offline SaaS platform

---

## 🧠 Phase 5: Tactical Analysis (Days 76-90)

**Goal**: Play recognition, active learning, scouting analytics.

### Week 16: Dataset & ST-GCN

#### Day 76 — Tactical Dataset & Labels (F5-K1)
- [ ] Create CVAT project for tactical labels
- [ ] Label 10-20 matches: PnR, Horns, ISO, Press, ATO
- [ ] Define label schema: possession start/end, set type, result

#### Day 77 — CVAT → DB Export (F5-K1)
- [ ] Script to convert CVAT annotations
- [ ] Create `tactical_labels` table
- [ ] Validate data integrity

#### Day 78 — Skeleton Normalization Layer (F5-K2)
- [ ] Create `skeleton_mapper.py`
- [ ] Map YOLO-Pose keypoints → ST-GCN topology
- [ ] Use in both training and inference

#### Day 79 — ST-GCN Training Pipeline (F5-K3)
- [ ] Prepare input: 5-10 FPS downsampled skeletons
- [ ] Implement ST-GCN model and training loop
- [ ] Run initial sanity check training

#### Day 80 — ST-GCN Evaluation & Tuning (F5-K3)
- [ ] Calculate F1 scores per class
- [ ] Hyperparameter tuning
- [ ] Second training run

---

### Week 17: ActionFormer, H100 Optimization

#### Day 81 — ActionFormer Pipeline Design (F5-K4)
- [ ] Design input features: ST-GCN + optional video features
- [ ] Model config: sequence length, stride
- [ ] Offline batch inference architecture

#### Day 82 — ActionFormer Training (F5-K4)
- [ ] Implement training script
- [ ] Integrate with ST-GCN outputs
- [ ] Initial overfit test

#### Day 83 — H100 vs A100 Strategy (F5-K4)
- [ ] Create GPU detection helper
- [ ] Enable FP8 / Transformer Engine for H100
- [ ] Ensure code works on both without changes

**Note**: H100 can be 2-3x faster for Transformer models

#### Day 84 — ActionFormer Eval & Integration (F5-K4, F5-K5)
- [ ] Evaluate on tactical labels
- [ ] Add to event system: `set_type`, `defensive_formation`, `result`
- [ ] Generate basic tactical reports

#### Day 85 — Press & Press Break (F5-K5)
- [ ] Detect press and press break sequences
- [ ] Calculate turnover rates, break success rates

---

### Week 18: Scouting, ML-Ops, Active Learning

#### Day 86 — Scouting & Tendency Analytics (F5-K6)
- [ ] Define player roles: ball handler, roller, spacer
- [ ] Create views for team set frequencies
- [ ] Implement tactical API endpoints

#### Day 87 — ML-Ops & Model Versioning (F5-K7)
- [ ] Extend model registry for all models
- [ ] Auto-eval on new model releases
- [ ] Config-based model selection

#### Day 88 — Tactical UI (F5-K8)
- [ ] Add "Tactics" tab to dashboard:
  - Set frequencies chart
  - Press break success rate
  - ATO efficiency
  - Player role distribution

#### Day 89 — Active Learning Loop Design (F5-K9)
- [ ] Select high-entropy / mid-confidence samples
- [ ] Export to "hard_samples" CVAT project
- [ ] Implement oversample mechanism for corrected samples

#### Day 90 — Active Learning & Phase 5 Closure (F5-K9)
- [ ] Complete first active learning iteration
- [ ] Re-train and measure F1 improvement
- [ ] Final documentation updates

**Milestone**: Complete tactical analysis system with continuous improvement

---

## 🔮 Phase 6: Live Streaming (Optional/Future)

**Goal**: Near-real-time analysis for live matches.

> This phase is documented for future reference but not in the 90-day scope.

### Outline (Days 91-95)

- **Day 91**: Live pipeline architecture (DeepStream-based)
- **Day 92**: Single live stream prototype, latency measurement
- **Day 93**: `/live/streams/...` API and live UI
- **Day 94**: Multi-stream test (2-4 streams), capacity analysis
- **Day 95**: Documentation, isolation from offline system

---

## 📊 Progress Tracking

### Phase Completion Checklist

| Phase | Cards | Status |
|-------|-------|--------|
| F0 | K1-K14 | ⬜ |
| F1 | K1-K14 | ⬜ |
| F2 | K1-K10 | ⬜ |
| F3 | K1-K10 | ⬜ |
| F4 | K1-K13 | ⬜ |
| F5 | K1-K9 | ⬜ |

### Daily Standup Template

```markdown
## Day X — F{phase}-K{card}: {Title}

**Yesterday:**
- Completed: ...
- Blockers: ...

**Today:**
- [ ] Task 1
- [ ] Task 2
- [ ] Task 3

**Notes:**
- ...
```

---

## 📚 References

- [Original 90-day plan](90d.md)
- [Comprehensive TODO list](COMPREHENSIVE_TODO.md)
- [Architecture overview](architecture.md)

