# 🏀 Basketball Analytics Platform

<div align="center">

**GPU-Powered Basketball Match Analysis & Tactical Intelligence**

[![Python](https://img.shields.io/badge/Python-3.10+-3776AB?logo=python&logoColor=white)](https://python.org)
[![FastAPI](https://img.shields.io/badge/FastAPI-009688?logo=fastapi&logoColor=white)](https://fastapi.tiangolo.com)
[![React](https://img.shields.io/badge/React-18+-61DAFB?logo=react&logoColor=black)](https://reactjs.org)
[![TensorRT](https://img.shields.io/badge/TensorRT-76B900?logo=nvidia&logoColor=white)](https://developer.nvidia.com/tensorrt)
[![TimescaleDB](https://img.shields.io/badge/TimescaleDB-FDB515?logo=timescale&logoColor=black)](https://www.timescale.com)

</div>

---

## 📖 Overview

Basketball Analytics is a comprehensive monorepo designed to process YouTube basketball matches using GPU acceleration. The platform provides:

- **🎯 Player & Ball Tracking** - YOLO + TensorRT detection with ByteTrack/BoT-SORT tracking
- **🔍 Identity Resolution** - Jersey number OCR, team color clustering, global ReID
- **📐 Court Calibration** - Homography-based screen-to-court coordinate mapping
- **📊 Event Detection** - Shot attempts, steals, blocks, assists, and tactical plays
- **🎬 Highlight Generation** - Automatic highlight extraction with scoring algorithms
- **📈 Tactical Analysis** - ST-GCN + ActionFormer for play recognition (PnR, Horns, ISO, etc.)
- **🌐 SaaS Platform** - User auth, job scheduling, credit system, and admin panel

---

## 🏗️ Architecture

```
┌─────────────────────────────────────────────────────────────────────┐
│                        Basketball Analytics                          │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  ┌──────────────┐    ┌──────────────┐    ┌──────────────┐          │
│  │ video-ingest │───▶│ vision-core  │───▶│  tracking-   │          │
│  │  (yt-dlp +   │    │    -gpu      │    │ association  │          │
│  │   NVDEC)     │    │ (YOLO+TRT)   │    │ (BoT-SORT)   │          │
│  └──────────────┘    └──────────────┘    └──────────────┘          │
│         │                   │                   │                   │
│         │                   ▼                   ▼                   │
│         │           ┌──────────────┐    ┌──────────────┐          │
│         │           │  ocr-worker  │    │    event-    │          │
│         │           │  (PARSeq)    │    │  reasoning   │          │
│         │           └──────────────┘    └──────────────┘          │
│         │                   │                   │                   │
│         ▼                   ▼                   ▼                   │
│  ┌─────────────────────────────────────────────────────────┐      │
│  │              Redis Streams (Message Bus)                 │      │
│  │  raw_frames_meta │ detections │ tracks │ events          │      │
│  └─────────────────────────────────────────────────────────┘      │
│                              │                                      │
│                              ▼                                      │
│  ┌─────────────────────────────────────────────────────────┐      │
│  │              TimescaleDB (Hypertables)                   │      │
│  │    tracking_data │ events │ tactical_events │ jobs       │      │
│  └─────────────────────────────────────────────────────────┘      │
│                              │                                      │
│                              ▼                                      │
│  ┌──────────────┐    ┌──────────────┐    ┌──────────────┐          │
│  │   data-api   │◀──▶│  dashboard   │    │  admin-panel │          │
│  │   -gateway   │    │    -web      │    │              │          │
│  │  (FastAPI)   │    │   (React)    │    │   (React)    │          │
│  └──────────────┘    └──────────────┘    └──────────────┘          │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

---

## 📁 Project Structure

```
basketball-analytics/
├── services/                    # Microservices
│   ├── video-ingest/           # YouTube download & video segmentation
│   ├── vision-core-gpu/        # YOLO detection with TensorRT
│   ├── tracking-association/   # ByteTrack/BoT-SORT tracking
│   ├── ocr-worker/             # Jersey number recognition
│   ├── event-reasoning/        # Event detection logic
│   ├── court-mapper/           # Court calibration & zone mapping
│   ├── tactical-analytics/     # ST-GCN + ActionFormer
│   ├── data-api-gateway/       # FastAPI REST API
│   ├── dashboard-web/          # React analytics dashboard
│   ├── hitl-review-ui/         # Human-in-the-loop review interface
│   └── job-scheduler/          # Job orchestration service
│
├── infra/                       # Infrastructure
│   ├── docker-compose.dev.yml  # Development stack (CPU)
│   ├── docker-compose.worker.yml # Production GPU stack
│   ├── bootstrap.sh            # Node setup script
│   └── prometheus/             # Monitoring configs
│
├── models/                      # ML Models
│   ├── yolov8/                 # Detection model configs
│   ├── pose/                   # Pose estimation
│   ├── reid/                   # Re-identification (OSNet)
│   ├── ocr/                    # PARSeq OCR model
│   ├── stgcn/                  # Skeleton-based action recognition
│   └── actionformer/           # Temporal action localization
│
├── scripts/                     # CLI Tools
│   ├── run_offline_job.py      # Job execution entry point
│   ├── build_engine.py         # TensorRT engine builder
│   ├── bench/                  # Benchmarking scripts
│   ├── storage_sync/           # rclone sync scripts
│   └── cvat_export_import/     # CVAT annotation tools
│
├── data/                        # Data volumes (gitignored)
│   ├── postgres/               # TimescaleDB data
│   ├── redis/                  # Redis persistence
│   ├── matches/                # Processed match data
│   ├── models/                 # Trained model weights
│   └── backups/                # Database backups
│
├── docs/                        # Documentation
│   ├── architecture.md         # System architecture
│   ├── roadmap-90d.md          # 90-day development plan
│   ├── api-reference.md        # API documentation
│   ├── development-guide.md    # Developer guide
│   ├── operations-runbook.md   # Operations manual
│   ├── benchmarks.md           # Performance benchmarks
│   └── event-validation-report.md # Model evaluation
│
├── tests/                       # Test suite
│   ├── unit/                   # Unit tests
│   ├── integration/            # Integration tests
│   └── e2e/                    # End-to-end tests
│
├── legacy/                      # Legacy PoC code (preserved)
├── .github/workflows/           # CI/CD pipelines
├── .env.example                 # Environment template
└── requirements-dev.txt         # Development dependencies
```

---

## 🚀 Quick Start

### Prerequisites

- **GPU Node**: NVIDIA A100/H100 (80GB VRAM recommended)
- **OS**: Ubuntu 22.04 LTS
- **Docker**: 24.0+ with Compose plugin
- **NVIDIA Driver**: 535+ with Container Toolkit

### 1. Clone & Setup

```bash
# Clone repository
git clone https://github.com/your-org/basketball-analytics.git
cd basketball-analytics

# Run bootstrap script (installs Docker, NVIDIA toolkit, etc.)
chmod +x infra/bootstrap.sh
./infra/bootstrap.sh

# Copy environment template
cp .env.example .env
# Edit .env with your configuration
```

### 2. Start Services

**Development Mode (CPU):**
```bash
docker compose -f infra/docker-compose.dev.yml up -d
```

**Production Mode (GPU):**
```bash
docker compose -f infra/docker-compose.worker.yml up -d
```

### 3. Process Your First Match

```bash
# Via CLI
python scripts/run_offline_job.py \
    --youtube-url "https://youtube.com/watch?v=..." \
    --job-name "Lakers vs Celtics 2024"

# Via API
curl -X POST http://localhost:8000/jobs \
    -H "Authorization: Bearer $TOKEN" \
    -d '{"youtube_url": "...", "name": "..."}'
```

### 4. Access Dashboard

- **Dashboard**: http://localhost:3000
- **API Docs**: http://localhost:8000/docs
- **Grafana**: http://localhost:3001

---

## 🔧 Configuration

### Environment Variables

| Variable | Description | Default |
|----------|-------------|---------|
| `STORAGE_ROOT` | Base path for all data | `/app/data` |
| `DB_HOST` | TimescaleDB hostname | `timescale` |
| `REDIS_HOST` | Redis hostname | `redis` |
| `GPU_DEVICE` | CUDA device index | `0` |
| `BATCH_SIZE` | Inference batch size | `32` |
| `SHM_SIZE` | Shared memory size | `8g` |
| `GPU_HOURLY_COST` | Cost tracking ($/hr) | `2.50` |

### Model Configuration

```yaml
# models/config.yaml
detection:
  model: yolov8x
  version: 1.0.0
  target_gpu: a100
  fp16: true
  batch_size: 64

tracking:
  algorithm: botsort
  reid_enabled: true
  cmc_enabled: true

ocr:
  model: parseq
  confidence_threshold: 0.7
```

---

## 📊 Key Features

### Event Detection

| Event Type | Description | Model |
|------------|-------------|-------|
| `shot_attempt` | Any shooting motion | Heuristic + ML |
| `shot_made` | Successful basket | Ball trajectory |
| `three_pt` | Three-point attempt | Zone mapping |
| `fast_break` | Transition play | Speed analysis |
| `steal` | Possession change | Track analysis |
| `block` | Shot blocked | Pose + trajectory |

### Tactical Analysis

| Set Type | Detection Method |
|----------|------------------|
| Pick & Roll | ST-GCN skeleton patterns |
| Horns | Formation recognition |
| ISO | Spacing analysis |
| Press | Full-court tracking |
| ATO | Game clock + formation |

---

## 📈 Performance Benchmarks

| Metric | A100 | H100 |
|--------|------|------|
| Detection FPS | 180 | 280 |
| Tracking FPS | 150 | 240 |
| Full Pipeline (1080p) | 45 FPS | 72 FPS |
| Match Processing Time | ~25 min | ~16 min |
| GPU Utilization | 85% | 88% |

---

## 🛠️ Development

### Code Style

```bash
# Install dev dependencies
pip install -r requirements-dev.txt

# Pre-commit hooks
pre-commit install

# Run formatters
black .
isort .
ruff check .
```

### Testing

```bash
# Unit tests
pytest tests/unit -v

# Integration tests
pytest tests/integration -v

# Full test suite with coverage
pytest --cov=services --cov-report=html
```

### Workflow

1. **Develop locally** → Code on your PC/laptop
2. **Push to GitHub** → Trigger CI/CD
3. **Deploy to GPU node**:
   ```bash
   ssh gpu-node
   cd basketball-analytics
   git pull && docker compose -f infra/docker-compose.worker.yml up -d --build
   ```

---

## 📚 Documentation

| Document | Description |
|----------|-------------|
| [Architecture](docs/architecture.md) | System design & components |
| [90-Day Roadmap](docs/roadmap-90d.md) | Development phases & cards |
| [API Reference](docs/api-reference.md) | REST API documentation |
| [Development Guide](docs/development-guide.md) | Developer onboarding |
| [Operations Runbook](docs/operations-runbook.md) | Production operations |
| [Benchmarks](docs/benchmarks.md) | Performance measurements |

---

## 🗺️ Roadmap

| Phase | Focus | Duration |
|-------|-------|----------|
| **F0** | Foundation & DevOps | Days 1-15 |
| **F1** | Offline Vision MVP | Days 16-30 |
| **F2** | Broadcast-Grade Tracking | Days 31-45 |
| **F3** | Court & Zonal Analytics | Days 46-60 |
| **F4** | SaaS Platform | Days 61-75 |
| **F5** | Tactical Analysis | Days 76-90 |
| **F6** | Live Streaming (Optional) | Future |

See [docs/roadmap-90d.md](docs/roadmap-90d.md) for detailed daily plans.

---

## 🤝 Contributing

1. Fork the repository
2. Create feature branch (`git checkout -b feature/amazing-feature`)
3. Commit changes (`git commit -m 'Add amazing feature'`)
4. Push to branch (`git push origin feature/amazing-feature`)
5. Open Pull Request

---

## 📄 License

This project is proprietary software. All rights reserved.

---

## 🙏 Acknowledgments

- [Ultralytics YOLO](https://github.com/ultralytics/ultralytics) - Object detection
- [ByteTrack](https://github.com/ifzhang/ByteTrack) - Multi-object tracking
- [BoT-SORT](https://github.com/NirAharon/BoT-SORT) - Advanced tracking
- [PARSeq](https://github.com/baudm/parseq) - OCR model
- [ST-GCN](https://github.com/yysijie/st-gcn) - Skeleton action recognition
- [ActionFormer](https://github.com/happyharrycn/actionformer_release) - Temporal localization

