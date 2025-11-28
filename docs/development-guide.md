# 🛠️ Development Guide

> Basketball Analytics Platform - Developer Onboarding & Workflow

---

## Table of Contents

- [Prerequisites](#prerequisites)
- [Environment Setup](#environment-setup)
- [Development Workflow](#development-workflow)
- [Project Structure](#project-structure)
- [Coding Standards](#coding-standards)
- [Testing](#testing)
- [Debugging](#debugging)
- [Common Tasks](#common-tasks)

---

## Prerequisites

### Required Software

| Software | Version | Purpose |
|----------|---------|---------|
| Python | 3.10+ | Backend services |
| Node.js | 18+ | Frontend (React) |
| Docker | 24.0+ | Container runtime |
| Docker Compose | v2 | Service orchestration |
| Git | 2.30+ | Version control |
| CUDA Toolkit | 12.x | GPU development (optional) |

### Recommended Tools

- **IDE**: VS Code with Python, Docker, Remote-SSH extensions
- **Database Client**: DBeaver, pgAdmin, or TablePlus
- **Redis Client**: RedisInsight or redis-cli
- **API Testing**: Postman, Insomnia, or HTTPie

---

## Environment Setup

### 1. Clone Repository

```bash
git clone https://github.com/your-org/basketball-analytics.git
cd basketball-analytics
```

### 2. Python Environment

```bash
# Create virtual environment
python -m venv venv

# Activate (Linux/Mac)
source venv/bin/activate

# Activate (Windows)
.\venv\Scripts\activate

# Install dependencies
pip install -r requirements-dev.txt

# Install pre-commit hooks
pre-commit install
```

### 3. Environment Configuration

```bash
# Copy template
cp .env.example .env

# Edit with your settings
nano .env
```

**Minimal `.env` for development:**
```bash
# Database
DB_HOST=localhost
DB_PORT=5432
DB_NAME=basketball_dev
DB_USER=postgres
DB_PASSWORD=devpassword

# Redis
REDIS_HOST=localhost
REDIS_PORT=6379

# Storage
STORAGE_ROOT=./data

# Auth
JWT_SECRET=dev-secret-key-change-in-production
JWT_ACCESS_EXPIRE_MINUTES=60

# Development
DEBUG=true
LOG_LEVEL=DEBUG
```

### 4. Start Development Stack

```bash
# Start databases (Postgres + Redis)
docker compose -f infra/docker-compose.dev.yml up -d timescale redis

# Verify services
docker compose -f infra/docker-compose.dev.yml ps
```

### 5. Database Setup

```bash
# Run migrations
cd services/data-api-gateway
alembic upgrade head

# Seed initial data (optional)
python scripts/seed_dev_data.py
```

### 6. Frontend Setup (Dashboard)

```bash
cd services/dashboard-web

# Install dependencies
npm install

# Start development server
npm run dev
```

---

## Development Workflow

### Daily Workflow

```
┌─────────────────────────────────────────────────────────────────┐
│                     Development Flow                             │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│  1. Pull latest changes                                         │
│     git pull origin main                                        │
│                                                                 │
│  2. Create feature branch                                       │
│     git checkout -b feature/F1-K4-yolo-inference               │
│                                                                 │
│  3. Make changes + test locally                                 │
│     - Write code                                                │
│     - Run unit tests                                            │
│     - Manual testing                                            │
│                                                                 │
│  4. Commit with conventional commits                            │
│     git commit -m "feat(vision): add YOLO TRT inference"       │
│                                                                 │
│  5. Push and create PR                                          │
│     git push origin feature/F1-K4-yolo-inference               │
│                                                                 │
│  6. CI runs (lint, test)                                        │
│                                                                 │
│  7. Code review                                                 │
│                                                                 │
│  8. Merge to main                                               │
│                                                                 │
└─────────────────────────────────────────────────────────────────┘
```

### Branch Naming Convention

```
{type}/{phase}-{card}-{description}

Examples:
- feature/F1-K4-yolo-inference
- fix/F2-K6-ocr-memory-leak
- refactor/F0-K5-redis-batching
- docs/api-reference-update
```

### Commit Message Convention

Follow [Conventional Commits](https://www.conventionalcommits.org/):

```
<type>(<scope>): <description>

[optional body]

[optional footer(s)]
```

**Types:**
- `feat`: New feature
- `fix`: Bug fix
- `docs`: Documentation
- `style`: Formatting (no code change)
- `refactor`: Code restructuring
- `perf`: Performance improvement
- `test`: Adding tests
- `chore`: Maintenance

**Examples:**
```bash
feat(tracking): implement BoT-SORT with CMC
fix(ocr): handle missing jersey number gracefully
docs(api): add tactical endpoints documentation
perf(vision): optimize batch inference throughput
```

---

## Project Structure

### Service Structure Template

```
services/{service-name}/
├── main.py              # FastAPI app / entrypoint
├── config.py            # Pydantic Settings
├── db.py                # Database session
├── schemas/             # Pydantic models (Request/Response)
│   ├── __init__.py
│   ├── job.py
│   └── event.py
├── models/              # SQLAlchemy models
│   ├── __init__.py
│   └── job.py
├── routers/             # API routers
│   ├── __init__.py
│   ├── jobs.py
│   └── health.py
├── services/            # Business logic
│   ├── __init__.py
│   └── job_service.py
├── utils/               # Utilities
│   └── logging.py
├── Dockerfile
├── requirements.txt
└── tests/
    ├── __init__.py
    ├── conftest.py
    └── test_jobs.py
```

### Common Modules

```python
# packages/core/config.py
from pydantic_settings import BaseSettings

class Settings(BaseSettings):
    db_host: str = "localhost"
    db_port: int = 5432
    db_name: str = "basketball"
    db_user: str = "postgres"
    db_password: str = ""
    
    redis_host: str = "localhost"
    redis_port: int = 6379
    
    storage_root: str = "/app/data"
    
    class Config:
        env_file = ".env"

settings = Settings()
```

```python
# packages/core/storage.py
from pathlib import Path
from config import settings

class Storage:
    @staticmethod
    def get_match_path(match_id: str) -> Path:
        path = Path(settings.storage_root) / "matches" / match_id
        path.mkdir(parents=True, exist_ok=True)
        return path
    
    @staticmethod
    def get_model_path(name: str, version: str, gpu: str = "a100") -> Path:
        return Path(settings.storage_root) / "models" / "engines" / name / f"{gpu}.engine"
```

```python
# packages/core/logging.py
import logging
import json
import sys

class JSONFormatter(logging.Formatter):
    def format(self, record):
        log_entry = {
            "timestamp": self.formatTime(record),
            "level": record.levelname,
            "service": record.name,
            "message": record.getMessage(),
        }
        if hasattr(record, "match_id"):
            log_entry["match_id"] = record.match_id
        if hasattr(record, "job_id"):
            log_entry["job_id"] = record.job_id
        if record.exc_info:
            log_entry["exception"] = self.formatException(record.exc_info)
        return json.dumps(log_entry)

def setup_logging(service_name: str, level: str = "INFO"):
    handler = logging.StreamHandler(sys.stdout)
    handler.setFormatter(JSONFormatter())
    
    logger = logging.getLogger(service_name)
    logger.addHandler(handler)
    logger.setLevel(getattr(logging, level.upper()))
    
    return logger
```

---

## Coding Standards

### Python Style Guide

We follow **PEP 8** with these tools:

```yaml
# .pre-commit-config.yaml
repos:
  - repo: https://github.com/psf/black
    rev: 23.12.1
    hooks:
      - id: black
        args: [--line-length=100]

  - repo: https://github.com/pycqa/isort
    rev: 5.13.2
    hooks:
      - id: isort
        args: [--profile=black]

  - repo: https://github.com/astral-sh/ruff-pre-commit
    rev: v0.1.9
    hooks:
      - id: ruff
        args: [--fix]

  - repo: https://github.com/pre-commit/mirrors-mypy
    rev: v1.8.0
    hooks:
      - id: mypy
        additional_dependencies: [types-all]
```

### Type Hints (Required)

```python
# Good
def process_frame(
    frame: np.ndarray,
    match_id: str,
    frame_idx: int,
) -> list[Detection]:
    ...

# Bad
def process_frame(frame, match_id, frame_idx):
    ...
```

### Docstrings (Google Style)

```python
def detect_events(
    tracks: list[Track],
    court_coords: np.ndarray,
) -> list[Event]:
    """Detect basketball events from tracking data.
    
    Args:
        tracks: List of player/ball tracks for the frame.
        court_coords: Homography matrix for court mapping.
    
    Returns:
        List of detected events with confidence scores.
    
    Raises:
        CalibrationError: If court coordinates are invalid.
    
    Example:
        >>> events = detect_events(tracks, homography)
        >>> print(events[0].type)
        'shot_attempt'
    """
    ...
```

### Error Handling

```python
# Define service-specific exceptions
class BasketballAnalyticsError(Exception):
    """Base exception for all service errors."""
    pass

class ValidationError(BasketballAnalyticsError):
    """Invalid input data."""
    pass

class RetriableError(BasketballAnalyticsError):
    """Temporary error, operation can be retried."""
    pass

class FatalError(BasketballAnalyticsError):
    """Unrecoverable error, stop processing."""
    pass

# Usage
async def process_job(job_id: str) -> None:
    try:
        job = await get_job(job_id)
        await run_pipeline(job)
    except RetriableError as e:
        logger.warning(f"Retryable error: {e}", extra={"job_id": job_id})
        await reschedule_job(job_id, delay=60)
    except FatalError as e:
        logger.error(f"Fatal error: {e}", extra={"job_id": job_id})
        await mark_job_failed(job_id, str(e))
    except Exception as e:
        logger.exception(f"Unexpected error: {e}", extra={"job_id": job_id})
        raise
```

### API Response Models

```python
# schemas/event.py
from pydantic import BaseModel, Field
from datetime import datetime
from uuid import UUID

class EventBase(BaseModel):
    type: str = Field(..., description="Event type (shot_attempt, steal, etc.)")
    timestamp: float = Field(..., description="Event timestamp in seconds")
    confidence: float = Field(..., ge=0, le=1, description="Detection confidence")

class EventCreate(EventBase):
    match_id: UUID
    player_id: UUID | None = None
    team_id: int | None = None

class EventResponse(EventBase):
    id: UUID
    match_id: UUID
    player_id: UUID | None
    team_id: int | None
    zone_id: str | None
    court_x: float | None
    court_y: float | None
    created_at: datetime
    
    class Config:
        from_attributes = True
```

---

## Testing

### Test Structure

```
tests/
├── unit/                    # Fast, isolated tests
│   ├── test_zone_mapping.py
│   ├── test_ocr_voting.py
│   └── test_event_detection.py
├── integration/             # Service integration
│   ├── test_api_jobs.py
│   ├── test_db_writes.py
│   └── test_redis_streams.py
└── e2e/                     # End-to-end
    └── test_full_pipeline.py
```

### Running Tests

```bash
# All tests
pytest

# Unit tests only
pytest tests/unit -v

# With coverage
pytest --cov=services --cov-report=html

# Specific test file
pytest tests/unit/test_zone_mapping.py -v

# Run tests matching pattern
pytest -k "shot" -v
```

### Test Example: Unit Test

```python
# tests/unit/test_zone_mapping.py
import pytest
from services.court_mapper.zone_mapping import get_zone_id

class TestZoneMapping:
    """Tests for court zone classification."""
    
    def test_paint_zone(self):
        """Points inside paint area should return 'paint' zone."""
        # Near basket
        assert get_zone_id(0.5, 4.5) == "paint"
        assert get_zone_id(-0.5, 5.0) == "paint"
    
    def test_corner_three(self):
        """Corner three-point areas should be identified."""
        # Left corner
        assert get_zone_id(-6.7, 0.9) == "corner_3_left"
        # Right corner
        assert get_zone_id(6.7, 0.9) == "corner_3_right"
    
    def test_top_three(self):
        """Above the break three-point shots."""
        assert get_zone_id(0, 8.0) == "top_3"
    
    @pytest.mark.parametrize("x,y,expected", [
        (0, 0, "paint"),
        (3.0, 4.0, "midrange"),
        (-7.0, 1.0, "corner_3_left"),
        (0, 9.0, "top_3"),
    ])
    def test_zone_boundaries(self, x, y, expected):
        """Test zone boundaries with parametrized inputs."""
        assert get_zone_id(x, y) == expected
```

### Test Example: Integration Test

```python
# tests/integration/test_api_jobs.py
import pytest
from httpx import AsyncClient
from sqlalchemy.ext.asyncio import AsyncSession

from services.data_api_gateway.main import app
from services.data_api_gateway.models import Job

@pytest.fixture
async def client():
    async with AsyncClient(app=app, base_url="http://test") as client:
        yield client

@pytest.fixture
async def auth_headers(client):
    """Get authentication headers for test user."""
    response = await client.post("/auth/login", json={
        "email": "test@example.com",
        "password": "testpassword"
    })
    token = response.json()["access_token"]
    return {"Authorization": f"Bearer {token}"}

class TestJobsAPI:
    """Integration tests for Jobs API."""
    
    async def test_create_job(self, client, auth_headers):
        """Creating a job should return 201 with job details."""
        response = await client.post(
            "/v1/jobs",
            json={
                "youtube_url": "https://youtube.com/watch?v=test123",
                "name": "Test Match"
            },
            headers=auth_headers
        )
        
        assert response.status_code == 201
        data = response.json()
        assert data["status"] == "queued"
        assert "id" in data
    
    async def test_create_job_insufficient_credits(self, client, auth_headers_no_credits):
        """Job creation should fail with 402 when user has no credits."""
        response = await client.post(
            "/v1/jobs",
            json={
                "youtube_url": "https://youtube.com/watch?v=test123",
                "name": "Test Match"
            },
            headers=auth_headers_no_credits
        )
        
        assert response.status_code == 402
        assert response.json()["error"]["code"] == "INSUFFICIENT_CREDITS"
```

### Fixtures (conftest.py)

```python
# tests/conftest.py
import pytest
import asyncio
from sqlalchemy.ext.asyncio import create_async_engine, AsyncSession
from sqlalchemy.orm import sessionmaker

from services.data_api_gateway.db import Base
from services.data_api_gateway.config import settings

@pytest.fixture(scope="session")
def event_loop():
    """Create event loop for async tests."""
    loop = asyncio.get_event_loop_policy().new_event_loop()
    yield loop
    loop.close()

@pytest.fixture(scope="session")
async def db_engine():
    """Create test database engine."""
    engine = create_async_engine(
        f"postgresql+asyncpg://{settings.db_user}:{settings.db_password}"
        f"@{settings.db_host}:{settings.db_port}/{settings.db_name}_test"
    )
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    yield engine
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)

@pytest.fixture
async def db_session(db_engine):
    """Create database session for test."""
    async_session = sessionmaker(
        db_engine, class_=AsyncSession, expire_on_commit=False
    )
    async with async_session() as session:
        yield session
        await session.rollback()
```

---

## Debugging

### Local Debugging with VS Code

```json
// .vscode/launch.json
{
  "version": "0.2.0",
  "configurations": [
    {
      "name": "Debug API Gateway",
      "type": "python",
      "request": "launch",
      "module": "uvicorn",
      "args": [
        "services.data_api_gateway.main:app",
        "--reload",
        "--port", "8000"
      ],
      "env": {
        "DEBUG": "true"
      },
      "justMyCode": false
    },
    {
      "name": "Debug Job Worker",
      "type": "python",
      "request": "launch",
      "program": "${workspaceFolder}/scripts/run_offline_job.py",
      "args": ["--job-id", "test-job-123"],
      "justMyCode": false
    }
  ]
}
```

### Debugging Docker Containers

```bash
# View logs
docker compose -f infra/docker-compose.dev.yml logs -f api-gateway

# Shell into container
docker compose -f infra/docker-compose.dev.yml exec api-gateway /bin/bash

# Inspect container
docker inspect basketball-api-gateway
```

### Database Debugging

```bash
# Connect to TimescaleDB
docker compose exec timescale psql -U postgres -d basketball

# Useful queries
\dt                          # List tables
\d tracking_data             # Describe table
SELECT count(*) FROM events; # Query
```

### Redis Debugging

```bash
# Connect to Redis
docker compose exec redis redis-cli

# Stream commands
XINFO GROUPS detections              # Show consumer groups
XLEN detections                      # Stream length
XPENDING detections tracking-group   # Pending messages
XREAD COUNT 5 STREAMS detections 0   # Read messages
```

### Profiling

```python
# CPU profiling
import cProfile
import pstats

with cProfile.Profile() as pr:
    result = expensive_function()

stats = pstats.Stats(pr)
stats.sort_stats('cumtime')
stats.print_stats(20)

# Memory profiling
from memory_profiler import profile

@profile
def memory_heavy_function():
    ...
```

---

## Common Tasks

### Adding a New Service

1. **Create directory structure:**
   ```bash
   mkdir -p services/new-service/{schemas,models,routers,services,tests}
   touch services/new-service/{main.py,config.py,__init__.py}
   ```

2. **Add to docker-compose:**
   ```yaml
   # infra/docker-compose.dev.yml
   new-service:
     build: ../services/new-service
     ports:
       - "8002:8000"
     environment:
       - DB_HOST=timescale
     depends_on:
       - timescale
       - redis
   ```

3. **Create Dockerfile:**
   ```dockerfile
   FROM python:3.10-slim
   WORKDIR /app
   COPY requirements.txt .
   RUN pip install -r requirements.txt
   COPY . .
   CMD ["uvicorn", "main:app", "--host", "0.0.0.0"]
   ```

### Adding a New API Endpoint

1. **Create schema:**
   ```python
   # schemas/new_feature.py
   from pydantic import BaseModel
   
   class NewFeatureRequest(BaseModel):
       name: str
   
   class NewFeatureResponse(BaseModel):
       id: str
       name: str
   ```

2. **Create router:**
   ```python
   # routers/new_feature.py
   from fastapi import APIRouter, Depends
   from schemas.new_feature import NewFeatureRequest, NewFeatureResponse
   
   router = APIRouter(prefix="/new-feature", tags=["new-feature"])
   
   @router.post("/", response_model=NewFeatureResponse)
   async def create_new_feature(request: NewFeatureRequest):
       ...
   ```

3. **Register router:**
   ```python
   # main.py
   from routers import new_feature
   app.include_router(new_feature.router)
   ```

### Database Migration

```bash
# Create migration
cd services/data-api-gateway
alembic revision --autogenerate -m "Add new_table"

# Review generated migration
cat alembic/versions/xxx_add_new_table.py

# Apply migration
alembic upgrade head

# Rollback
alembic downgrade -1
```

### Building TensorRT Engine

```bash
# Export model to ONNX
python models/yolov8/export_onnx.py \
    --weights models/yolov8/yolov8x.pt \
    --output models/yolov8/yolov8x.onnx

# Build TRT engine
python scripts/build_engine.py \
    --model yolov8x \
    --version 1.0.0 \
    --target-gpu a100 \
    --fp16

# Verify engine
python scripts/verify_engine.py \
    --engine models/engines/yolov8x/a100.engine
```

### Deploying to GPU Node

```bash
# On GPU node
cd basketball-analytics
git pull origin main

# Rebuild and restart
docker compose -f infra/docker-compose.worker.yml up -d --build

# Verify services
docker compose -f infra/docker-compose.worker.yml ps
curl http://localhost:8000/health
```

---

## Troubleshooting

### Common Issues

| Issue | Cause | Solution |
|-------|-------|----------|
| `Bus error` in container | /dev/shm too small | Increase `shm_size` in compose |
| Redis connection refused | Service not started | `docker compose up redis` |
| Import errors | Missing packages | `pip install -r requirements.txt` |
| Database migration fails | Schema mismatch | Check Alembic version, `alembic stamp head` |
| GPU not detected | Driver issue | Check `nvidia-smi`, restart Docker |
| Tests fail in CI | Different environment | Check Python version, dependencies |

### Getting Help

1. Check existing documentation in `docs/`
2. Search issues on GitHub
3. Ask in team Slack channel
4. Create detailed issue with reproduction steps

---

## Resources

- [FastAPI Documentation](https://fastapi.tiangolo.com/)
- [SQLAlchemy Async](https://docs.sqlalchemy.org/en/20/orm/extensions/asyncio.html)
- [TimescaleDB Docs](https://docs.timescale.com/)
- [Redis Streams](https://redis.io/docs/data-types/streams/)
- [TensorRT Developer Guide](https://docs.nvidia.com/deeplearning/tensorrt/developer-guide/)
- [PyTorch Documentation](https://pytorch.org/docs/stable/)

