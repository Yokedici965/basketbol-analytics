# 🚀 Implementation Commands Reference

> Her kart için copy-paste yapılabilir `/sc:implement` komutları

---

## Kullanım

1. Sırayla her kartı çalıştır (dependency'ler önemli!)
2. Komutu kopyala → Cursor chat'e yapıştır → Enter
3. Kart tamamlandığında `[x]` ile işaretle
4. Sonraki karta geç

---

## Faz 0: Foundation & DevOps (Gün 1-15)

### F0-K1: Bootstrap Script
- [ ] **Gün 1-3**

```
/sc:implement --think-hard --scope module "F0-K1: infra/bootstrap.sh oluştur. Ubuntu 22.04 için idempotent kurulum scripti. Adımlar: 1) OS update/upgrade, 2) Docker + Docker Compose plugin kurulumu, 3) NVIDIA driver kurulumu (550+), 4) nvidia-container-toolkit kurulumu, 5) Repo clone, 6) .env.example → .env kopyalama. Script birkaç kez çalıştırılsa bile sistemi bozmamalı."
```

---

### F0-K2: Docker Compose Dev Stack
- [ ] **Gün 4-6**

```
/sc:implement --think-hard --scope module "F0-K2: infra/docker-compose.dev.yml oluştur. Lokal geliştirme stack'i. Servisler: 1) TimescaleDB (postgres:15-timescale), 2) Redis 7.x, 3) data-api-gateway (FastAPI, port 8000), 4) dashboard-web (React, port 3000). Her servis /health endpoint'i ile healthcheck'e sahip olmalı. Network: basketball_dev. Volumes: postgres_data, redis_data."
```

---

### F0-K3: Docker Compose Worker Stack
- [ ] **Gün 7-9**

```
/sc:implement --think-hard --scope module "F0-K3: infra/docker-compose.worker.yml oluştur. GPU worker stack'i. Servisler: 1) video-ingest, 2) vision-core-gpu (runtime: nvidia, shm_size: 32gb), 3) tracking-association, 4) event-reasoning, 5) db-writer. GPU servislerinde deploy.resources.reservations.devices ile GPU reservation. /dev/shm mount'u ve ulimits.memlock ayarları."
```

---

### F0-K4: Observability Stack
- [ ] **Gün 10-12**

```
/sc:implement --think --scope module "F0-K4: infra/monitoring/ klasörü oluştur. İçerik: 1) prometheus.yml - tüm servislerin /metrics endpoint'lerini scrape et, 2) grafana/ klasöründe provisioning config'leri, 3) docker-compose.monitoring.yml - Prometheus (9090) + Grafana (3001). Temel dashboard'lar: GPU utilization, Redis lag, container health."
```

---

### F0-K5: CI/CD Pipeline
- [ ] **Gün 13-15**

```
/sc:implement --think --scope module "F0-K5: .github/workflows/ klasörü oluştur. Workflow'lar: 1) ci.yml - lint (ruff), type check (mypy), unit tests (pytest), 2) docker-build.yml - main branch'e push'ta Docker image build. Matrix strategy ile python 3.10/3.11 test et."
```

---

## Faz 1: Offline Vision MVP (Gün 16-30)

### F1-K1: Video Ingest Service
- [ ] **Gün 16-18**

```
/sc:implement --think-hard --context7 --scope module "F1-K1: services/video-ingest/ servisi oluştur. Görevler: 1) yt-dlp ile YouTube video indirme, 2) FFmpeg ile frame extraction (30 FPS), 3) Shared memory ring buffer'a frame yazma (multiprocessing.shared_memory), 4) Redis Stream'e frame metadata yazma (batch: 30 frame). Config: Pydantic BaseSettings. Dockerfile dahil."
```

---

### F1-K2: TensorRT Engine Builder
- [ ] **Gün 19-21**

```
/sc:implement --think-hard --context7 --scope module "F1-K2: models/build_engine.py oluştur. CLI argümanları: --model (yolov8x/yolov11), --version, --target-gpu (a100/h100), --fp16/--int8. ONNX → TensorRT engine dönüşümü. Output path: models/engines/{model}/{version}/{gpu}.engine. trtexec wrapper veya tensorrt Python API kullan."
```

---

### F1-K3: Vision Core GPU Service
- [ ] **Gün 22-24**

```
/sc:implement --think-hard --context7 --scope module "F1-K3: services/vision-core-gpu/ servisi oluştur. Görevler: 1) SHM'den frame okuma, 2) TensorRT engine ile YOLO inference (player, ball, referee detection), 3) Detection sonuçlarını Redis Stream'e yazma. Batch processing: 4-8 frame. GPU memory management. Dockerfile (nvidia/cuda base image)."
```

---

### F1-K4: Tracking Association Service
- [ ] **Gün 25-27**

```
/sc:implement --think-hard --context7 --scope module "F1-K4: services/tracking-association/ servisi oluştur. ByteTrack implementasyonu. Redis Stream'den detection okuma. Track ID assignment ve maintenance. Output: Redis Stream'e track data. Config: max_age, min_hits, iou_threshold. Kalman filter state management."
```

---

### F1-K5: Event Reasoning Service
- [ ] **Gün 28-30**

```
/sc:implement --think-hard --scope module "F1-K5: services/event-reasoning/ servisi oluştur. Temel event detection: 1) Shot attempt (ball trajectory + rim proximity), 2) Shot make/miss, 3) Rebound. Redis Stream'den track data okuma. Event'leri Redis Stream'e yazma. Rule-based logic, confidence scoring."
```

---

## Faz 2: Broadcast-grade Tracking & Identity (Gün 31-45)

### F2-K1: BoT-SORT + CMC Upgrade
- [ ] **Gün 31-33**

```
/sc:implement --think-hard --context7 --scope module "F2-K1: services/tracking-association/ servisini BoT-SORT'a upgrade et. Camera Motion Compensation (CMC) ekle. GMC (Global Motion Compensation) ile kamera hareketini kompanze et. Homography matrix estimation. Track quality scoring."
```

---

### F2-K2: Pose Estimation Integration
- [ ] **Gün 34-36**

```
/sc:implement --think-hard --context7 --scope module "F2-K2: services/vision-core-gpu/ servisine YOLO-Pose entegrasyonu. 17-keypoint skeleton extraction. TensorRT engine build for pose model. Skeleton data'yı detection ile birlikte Redis Stream'e yaz. Batch processing optimization."
```

---

### F2-K3: ReID Model Integration
- [ ] **Gün 37-39**

```
/sc:implement --think-hard --context7 --scope module "F2-K3: models/reid/ klasörü oluştur. OSNet-based Re-Identification. Feature extraction (512-dim embedding). TensorRT engine build. services/tracking-association/ servisine ReID integration: occlusion sonrası identity recovery, cross-camera matching preparation."
```

---

### F2-K4: Jersey Number OCR
- [ ] **Gün 40-42**

```
/sc:implement --think-hard --scope module "F2-K4: services/vision-core-gpu/ocr/ modülü oluştur. Jersey number recognition. Crop player bbox → OCR inference. Multi-frame voting (temporal consistency). Confidence aggregation. Player identity linking with jersey numbers."
```

---

### F2-K5: Ball Tracking Enhancement
- [ ] **Gün 43-45**

```
/sc:implement --think-hard --scope module "F2-K5: services/tracking-association/ball_tracker.py oluştur. Specialized ball tracking. Occlusion handling (player behind). Physics-based trajectory prediction. Bounce detection. Possession inference (nearest player)."
```

---

## Faz 3: Court Understanding & Zonal Analytics (Gün 46-60)

### F3-K1: Court Calibration
- [ ] **Gün 46-48**

```
/sc:implement --think-hard --context7 --scope module "F3-K1: services/court-calibration/ servisi oluştur. Semantic segmentation based court detection. Homography matrix calculation (screen → real-world coordinates). Kalman filter for temporal smoothing. Handle camera zoom (when court lines disappear). Output: transformation matrix per frame."
```

---

### F3-K2: Zone Mapping
- [ ] **Gün 49-51**

```
/sc:implement --think --scope module "F3-K2: services/court-calibration/zone_mapper.py oluştur. NBA court zone definitions: paint, mid-range, three-point (corner vs wing vs top), restricted area. Point-in-polygon classification. Zone transition detection. Zone occupancy metrics."
```

---

### F3-K3: Real-world Coordinate Transformation
- [ ] **Gün 52-54**

```
/sc:implement --think --scope module "F3-K3: Court calibration output'unu tüm pipeline'a entegre et. Track positions → real-world feet coordinates. Speed/velocity calculation (feet/second). Distance calculations. Player spacing metrics."
```

---

### F3-K4: Zonal Statistics API
- [ ] **Gün 55-57**

```
/sc:implement --think --scope module "F3-K4: services/data-api/ servisine zonal endpoints ekle. Endpoints: GET /players/{id}/zone-stats, GET /teams/{id}/zone-stats, GET /matches/{id}/shot-chart. Zone-based aggregations: shots, makes, efficiency by zone."
```

---

### F3-K5: Shot Chart Visualization
- [ ] **Gün 58-60**

```
/sc:implement --think --magic --scope module "F3-K5: services/dashboard-web/src/components/ShotChart/ oluştur. Interactive shot chart component. NBA court SVG overlay. Shot markers (make/miss colors). Zone heatmap overlay. Filter by player, quarter, shot type. React + TypeScript."
```

---

## Faz 4: Platform/Operations & SaaS Layer (Gün 61-75)

### F4-K1: User Authentication
- [ ] **Gün 61-63**

```
/sc:implement --think-hard --context7 --scope module "F4-K1: services/data-api/auth/ modülü oluştur. JWT-based authentication. Endpoints: POST /auth/register, POST /auth/login, POST /auth/refresh, GET /auth/me. Password hashing (bcrypt). Token expiration. SQLAlchemy User model. Pydantic schemas."
```

---

### F4-K2: Credit System
- [ ] **Gün 64-66**

```
/sc:implement --think --scope module "F4-K2: services/data-api/credits/ modülü oluştur. User credits management. 1 credit = 1 match analysis. Endpoints: GET /credits/balance, POST /credits/purchase (stub), GET /credits/history. Credit deduction on job creation. Transaction logging."
```

---

### F4-K3: Job Scheduler Service
- [ ] **Gün 67-69**

```
/sc:implement --think-hard --scope module "F4-K3: services/job-scheduler/ servisi oluştur. Job queue management. Priority queue (FIFO + priority levels). Job states: queued, running, done, failed, cancelled. Resource allocation. Retry logic (max 3 attempts). Dead letter queue. API endpoints: POST /jobs, GET /jobs/{id}, DELETE /jobs/{id}."
```

---

### F4-K4: Admin Panel
- [ ] **Gün 70-72**

```
/sc:implement --think --magic --scope module "F4-K4: services/dashboard-web/src/pages/Admin/ oluştur. Admin dashboard pages: 1) User management (list, ban, credits), 2) Job queue monitoring, 3) System health overview, 4) Match management. Protected routes (admin role check). React + TypeScript."
```

---

### F4-K5: Security Hardening
- [ ] **Gün 73-75**

```
/sc:implement --think-hard --focus security --scope project "F4-K5: Security hardening. 1) API rate limiting (slowapi), 2) CORS configuration, 3) Input validation (Pydantic strict mode), 4) SQL injection prevention (parameterized queries), 5) infra/security/ - UFW rules, fail2ban config, SSH hardening script."
```

---

## Faz 5: Tactical Analysis & Active Learning (Gün 76-90)

### F5-K1: ST-GCN Model Setup
- [ ] **Gün 76-78**

```
/sc:implement --think-hard --context7 --scope module "F5-K1: models/st-gcn/ klasörü oluştur. Spatial-Temporal Graph Convolutional Network. Skeleton normalization layer (skeleton_mapper.py). Graph adjacency matrix for basketball poses. PyTorch model definition. Config: configs/st-gcn.yaml. Training data loader stub."
```

---

### F5-K2: ActionFormer Integration
- [ ] **Gün 79-81**

```
/sc:implement --think-hard --context7 --scope module "F5-K2: models/action-former/ klasörü oluştur. Transformer-based action detection. Feature extraction from ST-GCN. Temporal action localization. Config: configs/action-former.yaml. Set play classification: pick-and-roll, iso, horns, floppy."
```

---

### F5-K3: Tactical Event Detection
- [ ] **Gün 82-84**

```
/sc:implement --think-hard --scope module "F5-K3: services/event-reasoning/ servisine tactical events ekle. Screen detection (picker-handler relationship). Off-ball movement classification. Defensive scheme recognition (man/zone). Integration with ST-GCN + ActionFormer inference."
```

---

### F5-K4: HITL Annotation UI
- [ ] **Gün 85-87**

```
/sc:implement --think --magic --scope module "F5-K4: services/dashboard-web/src/pages/HITL/ oluştur. Human-in-the-loop annotation interface. Video player with frame scrubbing. Bounding box adjustment tools. Event labeling (confirm/reject/correct). Keyboard shortcuts. Export to training format. React + TypeScript."
```

---

### F5-K5: Active Learning Pipeline
- [ ] **Gün 88-90**

```
/sc:implement --think-hard --scope module "F5-K5: models/active_learning/ klasörü oluştur. Uncertainty sampling: select low-confidence predictions for human review. Query strategy implementation. Feedback loop: HITL annotations → training data. Automated retraining trigger. Model version management."
```

---

## Ek Komutlar

### Test Yazma (Her faz sonunda)

```
/sc:test --focus testing --scope module "Faz X için unit testler yaz. Pytest kullan. Coverage > 70% hedefle."
```

### Kod Kalitesi Kontrolü

```
/sc:analyze --think --focus quality --scope project "Kod kalitesi analizi. Linting, type hints, dead code, complexity."
```

### Dokümantasyon Güncelleme

```
/sc:document --scope module "services/{service_name}/ için README ve API docs güncelle."
```

### Troubleshooting

```
/sc:troubleshoot --think-hard "Hata: {hata mesajı}. Servis: {servis adı}. Log: {son log satırları}"
```

---

## İlerleme Takibi

| Faz | Başlangıç | Bitiş | Durum |
|-----|-----------|-------|-------|
| F0: Foundation | Gün 1 | Gün 15 | ⬜ |
| F1: Vision MVP | Gün 16 | Gün 30 | ⬜ |
| F2: Tracking | Gün 31 | Gün 45 | ⬜ |
| F3: Court | Gün 46 | Gün 60 | ⬜ |
| F4: SaaS | Gün 61 | Gün 75 | ⬜ |
| F5: Tactical | Gün 76 | Gün 90 | ⬜ |

---

## Notlar

- **Dependency'ler önemli!** Kartları sırayla çalıştır.
- Her kart sonunda `git commit` yap.
- Sorun çıkarsa `/sc:troubleshoot` kullan.
- Büyük değişikliklerden önce backup al.

---

*Son güncelleme: 2024-01*

