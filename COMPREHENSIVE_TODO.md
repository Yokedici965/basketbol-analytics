🛠️ FAZ 1: Altyapı ve İşletim Sistemi Hardening (Gün 1–3)
🐧 OS & Kernel Tuning

 [INF-01] Sunucu güncellemesi: apt update && apt upgrade -y.

 [INF-02] Temel paketler: build-essential, curl, git, htop, jq, unzip, nload.

 [INF-03] /etc/sysctl.conf düzenle (ağ + bellek):

 net.core.somaxconn = 65535

 net.ipv4.tcp_max_syn_backlog = 65535

 net.core.netdev_max_backlog = 65535

 vm.overcommit_memory = 1 (Redis BGSAVE için)

 vm.swappiness = 1

 [INF-04] Sysctl uygula: sysctl -p.

 [INF-05] /etc/security/limits.conf içinde nofile soft/hard = 65535.

🛡️ Güvenlik (Security Hardening)

 [SEC-01] SSH Sıkılaştırma – /etc/ssh/sshd_config:

 PermitRootLogin no

 PasswordAuthentication no (sadece SSH key)

 SSH servisini restart et.

 [SEC-02] UFW (Firewall) Kurulumu:

 ufw default deny incoming

 ufw allow ssh (gerekirse belirli IP)

 ufw allow 80/tcp, ufw allow 443/tcp

 5432 (DB), 6379 (Redis), iç servis portları dışarıya kapalı.

 ufw enable

 [SEC-03] Fail2Ban:

 apt install fail2ban

 jail.local ile SSH için maxretry=3, bantime=1h.

 [SEC-04] API rate limiting & CORS:

 Nginx tarafında basit rate-limit policy.

 CORS sadece kendi domain(ler)ine izin verecek şekilde.

🎮 GPU & Docker Ortamı

 [GPU-01] NVIDIA headless sürücü kurulumu (örn. 535+).

 [GPU-02] nvidia-smi ile GPU kontrolü.

 [GPU-03] Docker + Docker Compose Plugin kurulumu.

 [GPU-04] nvidia-container-toolkit kurulumu.

 [GPU-05] /etc/docker/daemon.json:

 default-runtime: "nvidia"

 log-driver: "json-file", max-size: "50m", max-file: "3".

 [GPU-06] Docker test:

 docker run --rm --gpus all nvidia/cuda:12.0-base nvidia-smi.

💾 FAZ 2: Veri Katmanı & Pipeline Omurgası (TimescaleDB, Redis Streams, Storage) (Gün 4–10)
🐘 TimescaleDB (PostgreSQL)

 [DB-01] docker-compose.yml içinde TimescaleDB servisi:

 Volume: ./data/postgres:/var/lib/postgresql/data.

 [DB-02] timescaledb-tune çıktısını base config’e uygula (RAM’e göre shared_buffers, work_mem vs.).

 [DB-03] Şema:

 tracking_data tablosu (frame bazlı veriler).

 events tablosu (oyun içi event’ler).

 tactical_events tablosu (set/taktik event’leri).

 [DB-04] Hypertable dönüşümü:

 tracking_data için create_hypertable('tracking_data', 'time', chunk_time_interval => INTERVAL '1 day');

 events ve tactical_events için de uygun hypertable/policy.

 [DB-05] Sıkıştırma politikaları:

 ALTER TABLE tracking_data SET (timescaledb.compress, timescaledb.compress_segmentby = 'match_id');

 SELECT add_compression_policy('tracking_data', INTERVAL '3 days');

 [DB-06] Güvenlik:

 pg_hba.conf sadece internal docker network’ten erişime izin veriyor.

 Harici 5432 portu kapalı.

🚀 Redis (Streams & Cache)

 [RDS-00] docker-compose.yml içinde Redis servisi tanımı.

 [RDS-01] redis.conf oluştur ve mount et:

 maxmemory = sistem RAM’inin ~%20’si (örn. 4GB).

 maxmemory-policy noeviction

 appendonly yes

 appendfsync everysec

 [RDS-02] Transparent Huge Pages disable:

 /sys/kernel/mm/transparent_hugepage/enabled → never (boot script veya systemd unit).

 [RDS-03] Redis güvenlik:

 requirepass ile şifre zorunluluğu.

 Konfig şablonunda ileride TLS/PSK enable edilebilir halde bırak.

 [RDS-04] Redis Streams şema tasarımı:

 Stream isimleri: raw_frames_meta, detections, tracks, tracks_enriched, audio_events, events, tactical_events, human_review_queue.

 Payload format kontratları (zorunlu alanlar).

 [RDS-05] Consumer group kullanımı:

 Worker’lar için XGROUP CREATE + XREADGROUP akışı.

 XPENDING/XCLAIM ile crash recovery mekanizması.

 [RDS-06] Batch yazma stratejisi:

 Kare başına değil, batch/segment bazlı meta yazacak producer pattern’i.

 [RDS-07] Redis stream lag metrikleri:

 redis_stream_lag_seconds Prometheus metriği (her stream için).

📂 Storage Layout & Abstraction

 [STO-01] Standart dizin yapısı (host tarafı):

 data/postgres/

 data/redis/

 data/matches/

 data/models/

 data/backups/

 [STO-02] Tüm servislerde STORAGE_ROOT env ile bu kök dizini kullan.

 [STO-03] storage.py abstraction:

 get_match_path(match_id)

 get_model_path(name, version)

 İleride NAS’e geçtiğinde sadece STORAGE_ROOT değişsin.

👁️⚙️ FAZ 3: Model Optimizasyonu, Triton & Taktik Modeller (Gün 11–25+)
👁️ YOLOv8 (Detection)

 [ML-01] YOLOv8 modelini .pt formatında eğit/indir.

 [ML-02] ONNX Export:

 yolo export model=yolov8x.pt format=onnx dynamic=True opset=13

 [ML-03] TensorRT build (trtexec):

 --fp16

 Dynamic shape profilleri (--minShapes, --optShapes, --maxShapes).

 --saveEngine=model.plan

🤸 ST-GCN & ActionFormer (Taktik Analiz İçin)

 [ML-04] ST-GCN ONNX export:

 5D tensor (Batch, Channel, Time, Vertex, Person) destekli.

 [ML-05] ActionFormer ONNX uyumluluğu:

 MultiHeadAttention vb. opset check.

 [ML-06] TRT engine’leri oluştur ve polygraphy ile PyTorch çıktılarıyla kıyasla (hata < 1e-3).

🔱 Triton Inference Server Setup

 [TRT-01] Model repository:

 model_repository/yolo/config.pbtxt

 model_repository/yolo/1/model.plan

 Diğer modeller (pose, ReID, ST-GCN, ActionFormer) için aynı yapı.

 [TRT-02] config.pbtxt:

 platform: "tensorrt_plan"

 max_batch_size donanıma göre.

 dynamic_batching { preferred_batch_size: [1, 2, 4, 8], max_queue_delay_microseconds: 2000 }

 [TRT-03] instance_group ayarları (GPU VRAM’e göre sayı).

 [TRT-04] Ensemble modeller (opsiyonel, önerilen):

 Pre/post-processing için Python backend kullan.

 [TRT-05] Docker Compose’a Triton servisini ekle:

 --shm-size=4g parametresi.

 Metrics portu (8002) açık.

⚙️ FAZ 4: Backend, Offline Pipeline & Job Sistemi (Gün 26–55)
🐍 Monorepo & Servis İskeleti

 [API-01] Monorepo dizilimi:

 services/api, services/worker, services/video-ingest, services/vision-core-gpu, services/tracking-association, services/event-reasoning, services/job-scheduler.

 packages/db, packages/core, scripts/, infra/.

 [API-02] Python bağımlılıkları:

 fastapi, uvicorn[standard], gunicorn

 asyncpg, sqlalchemy[asyncio]

 redis[asyncio]

 tritonclient[grpc], pydantic, orjson.

 [API-03] DB bağlantısı:

 Async sessionmaker pool stratejisi.

 [API-04] Redis bağlantısı:

 redis.asyncio.Redis connection pool.

🎯 Job Modeli & Scheduler

 [JOB-01] jobs tablosu:

 Alanlar: id, match_id, youtube_url, status, created_at, started_at, finished_at, gpu_runtime_seconds, total_runtime_seconds, error_message.

 [JOB-02] Job lifecycle:

 Durumlar: queued, running, done, failed.

 CLI entry: scripts/run_offline_job.py --job-id.

 API: POST /jobs (YT link alıp job oluşturur).

 [JOB-03] Job scheduler servisi:

 status='queued' job’ları tarar.

 GPU boş ise worker container’ı başlatır.

 Max parallel job sayısı config’ten gelir.

 [JOB-04] Job metrikleri:

 gpu_runtime_seconds, total_runtime_seconds job tamamlanırken hesaplanır.

 Prometheus: matches_per_hour, avg_runtime_per_match, avg_cost_per_match.

📹 Video Ingest, NVDEC & /dev/shm Ring Buffer

 [VID-01] video-ingest servisi:

 yt-dlp ile YT link’ten video indir.

 10–15 dk segmentlere böl, matches/{match_id}/raw/ altında tut.

 Segment metadata’sını Timescale + Redis stream’e yaz.

 [VID-02] NVDEC decoder:

 NVDEC tabanlı decoder entegrasyonu.

 1080p/4K CPU decode vs NVDEC throughput benchmark.

 [SHM-01] /dev/shm konfig:

 Docker servisleri için shm_size, ipc: "host", /dev/shm bind mount.

 [SHM-02] SHM ring buffer:

 video-ingest → /dev/shm üzerinde batch bazlı ring buffer’a yazar.

 raw_frames_meta stream’inde: match_id, segment_id, batch_id, shm_key, shape, dtype, pts_start, pts_end.

 vision-core-gpu consumer group olarak okur, SHM’den GPU’ya çeker.

 SHM doluluk > %80 iken backpressure/frame drop logic.

 [SHM-03] SHM reaper:

 Crash sonrası kalan psm_* shared memory segmentlerini silen entrypoint script’i.

🤖 Inference Worker & Redis Streams Akışı

 [WKR-01] vision-core-gpu worker:

 raw_frames_meta → TRT YOLO → detections stream.

 [WKR-02] tracking-association worker:

 detections → ByteTrack/BoT-SORT → tracks stream.

 [WKR-03] event-reasoning worker (v1):

 tracks stream’ini okuyup basit shot event logic’i ile events stream’ine yazar.

 [WKR-04] DB writer:

 tracks ve events stream’lerinden hypertable’lara batch insert.

 [WKR-05] Error handling & crash recovery:

 Redis consumer group’larda XPENDING/XCLAIM ile tekrar işleme.

 DB yazımında idempotent upsert pattern (aynı event tekrar gelirse bozulmaz).

🔐 Auth & Güvenlik Katmanı

 [AUTH-01] Kullanıcı modeli:

 users(id, email, password_hash, role, credits, plan, created_at).

 Roller: user, coach, admin.

 [AUTH-02] JWT yapısı:

 Access token (15 dk).

 Refresh token (7 gün).

 Refresh rotasyonu (kullanılmış token iptal).

 [AUTH-03] Güvenli çerezler:

 HttpOnly, Secure, SameSite=Strict.

 [SEC-05] Internal network izolasyonu:

 DB ve Redis sadece docker internal network’te.

 Public port açaCAĞın tek yer: API Gateway (Nginx/Traefik).

🎯 FAZ 5: Basketbol Analitiği Katmanı (Court, Event, Highlight, Taktik) (Gün 46–75)
🏟️ Court Segmentation & Kalibrasyon

 [CRT-01] Court segmentation modeli:

 U-Net/DeepLab tabanlı saha maskesi (çizgiler, boyalı alan, üçlük yayı, pota).

 [CRT-02] Scene quality skoru:

 Görünen saha oranı + çizgi confidence → scene_quality_score.

 [CRT-03] Kalibrasyon modülü:

 FIBA/NBA saha template’i + TVCalib/PnLCalib yaklaşımı.

 Frame başına: court_x, court_y, homography_confidence.

 Zaman içinde Kalman smoothing.

🗺️ Zone Mapping & Zone Stats

 [ZON-01] Zone mapping kütüphanesi:

 Input (court_x, court_y) → Output zone_id (paint, midrange, corner3, top3 vb.).

 [ZON-02] Zone bazlı istatistikler:

 player_zone_stats, team_zone_stats view’ları.

 Zone başına FGA, FGM, FG%, heatmap data.

🏀 Event-Reasoning & Highlight Motoru

 [EVT-01] Event şeması:

 events(match_id, ts, type, team_id, player_id, zone_id, confidence, extra_json).

 [EVT-02] Hücum eventleri (v2):

 two_pt, three_pt, fast_break, layup_dunk, and_one, putback, creative_assist.

 [EVT-03] Savunma eventleri (v2):

 steal, block, def_rebound, good_contest.

 [HGH-01] Highlight motoru:

 highlights(match_id, start_ts, end_ts, reason, score).

 Skor fonksiyonu: event tipi ağırlığı + skor farkı + maç zamanı + crowd noise.

📚 Taktik Dataset, ST-GCN & ActionFormer

 [TAC-01] Taktik label tablosu:

 tactical_labels(match_id, start_ts, end_ts, set_type, result, extra_json).

 [TAC-02] Skeleton normalization layer:

 YOLO-Pose keypoint → ST-GCN/ActionFormer topolojisine mapping.

 [TAC-03] ST-GCN training pipeline:

 Possession bazlı feature hazırlığı.

 İlk küçük eğitim run (sanity check).

 [TAC-04] ActionFormer training & inference:

 ST-GCN feature + opsiyonel video feature ile.

 Output: tactical_events tablosuna set başlangıç/bitişleri.

 [TAC-05] H100/A100 farkı için GPU detection helper:

 H100’de FP8 / Transformer Engine moduna geçecek config path.

📈 Scouting & Tendency Analytics

 [SCOUT-01] Oyuncu rolleri & metrikler:

 ball handler, roller, spacer gibi roller için sayısal metrikler.

 [SCOUT-02] Taktik endpoint’ler:

 /teams/{id}/set-stats, /players/{id}/tendency.

 [SCOUT-03] Model registry genişlemesi:

 YOLO, pose, ReID, OCR, ST-GCN, ActionFormer versiyon yönetimi.

🔁 Active Learning

 [AL-01] Hard sample seçimi:

 ST-GCN/ActionFormer için yüksek entropy/orta confidence pozisyonlar.

 [AL-02] CVAT’e “hard_samples” export:

 Bu pozisyonları ayrı proje olarak dışa aktar.

 [AL-03] Oversampling pipeline:

 Düzeltilmiş hard sample’ları train set’te oversample eden mekanizma.

👥 FAZ 6: HITL, SaaS Katmanı, Admin & Topolojiler (Gün 61–80)
👀 Human-in-the-Loop (HITL)

 [HITL-01] event_corrections tablosu:

 Kullanıcı düzeltmelerini log’lar (onay, tip değişikliği, silme).

 [HITL-02] HITL review UI:

 0.4–0.7 confidence aralığındaki event’leri listeler.

 Kullanıcı aksiyonları API ile event_corrections’a yazılır.

 [CVT-01] CVAT export/import script’leri:

 scripts/export_to_cvat.py

 scripts/import_from_cvat.py

💳 SaaS: Krediler, Ödemeler, Job Gating

 [CRD-01] payments tablosu:

 user_id, provider, amount, currency, created_at, meta.

 [CRD-02] Kredi iş mantığı:

 Paket satın al → credits += N.

 Job start → credits -= 1.

 Fail olursa kredi iadesi.

 [CRD-03] Job gating:

 Kredisi olmayan kullanıcıya yeni job açtırma.

🛠️ Admin Panel & Operasyon

 [ADM-01] Admin UI:

 Kullanıcı listesi + krediler.

 Job listesi + status.

 GPU kullanımı grafikleri (Grafana embed veya basit chart).

 Fiyatlandırma/config parametreleri için form.

🌐 Deployment Topolojileri

 [TOP-01] Tek node senaryosu:

 GPU node üzerinde web + DB + Redis + worker.

 [TOP-02] Ayrık senaryo:

 Küçük VPS’te web + DB, GPU node sadece worker.

 .env üzerinden DB_HOST, REDIS_HOST, API_BASE_URL ayarlanabilir.

 [TOP-03] Domain & TLS:

 Domain → VPS/Gateway’e yönleniyor.

 TLS (Let’s Encrypt) kurulmuş.

📊 FAZ 7: Observability, Backup, Test & CI/CD (Gün 76–90)
📈 Observability & Cost

 [OBS-01] Exporter’lar:

 node_exporter (CPU/RAM/Disk).

 dcgm-exporter (GPU metrikleri).

 redis_exporter.

 postgres_exporter.

 [OBS-02] Triton metrics:

 Triton metrics port (8002) open.

 Prometheus target olarak ekli.

 [OBS-03] Dashboard’lar:

 NVIDIA DCGM Dashboard.

 Triton Inference Server (latency, throughput, queue).

 Redis & PostgreSQL dashboard.

 Pipeline + job throughput view.

 [OBS-04] Alerting:

 GPU sıcaklığı > 80°C → alarm.

 Redis bellek > %90 → alarm.

 redis_stream_lag_seconds belirli eşiği aşınca alarm.

 [OBS-05] Cost metrikleri:

 GPU_HOURLY_COST env.

 cost_per_match = gpu_runtime_seconds * GPU_HOURLY_COST / 3600.

💾 Backup & rclone Sync

 [BKP-01] Timescale backup:

 Günlük pg_dump → data/backups/.

 [BKP-02] Matches backup:

 data/matches/ için periyodik tar.gz snapshot.

 [STO-02] rclone sync:

 GPU node → lokal PC veya NAS:

 rclone sync gpu:/data/matches local:/archive.

 Büyük (50–100GB) klasörler üzerinde test.

🧪 Test Suite, Logging & Runbook

 [TST-01] Unit test’ler:

 Shot detection, zone mapping, OCR voting, kalibrasyon fonksiyonları.

 [TST-02] Integration test’ler:

 Fake Redis → gerçek DB → API → JSON response akışı.

 [TST-03] E2E test:

 Kısa video → job → UI’da event’ler görünüyor mu?

 [LOG-01] JSON log formatı:

 Tüm servislerde structured log (level, service, match_id, job_id, trace_id).

 [RUN-01] Operations runbook:

 Yeni node nasıl bootstrap edilir?

 Job stuck olursa ne yapılır?

 Redis/DB problemi nasıl teşhis edilir?

 Disk %85+ dolulukta ne yapılır?

🤖 CI/CD & Final Launch

 [CI-01] GitHub Actions Pipeline:

 Linter (Ruff/Black).

 Unit + integration test.

 Docker imajlarını build edip registry’ye push.

 [CI-02] Deployment:

 Watchtower veya manuel CD script’i ile container güncelleme.

 [GO-01] Soğuk başlangıç testi:

 Sunucu reboot → DB, Redis, Triton, API, UI otomatik ayağa kalkıyor.

 [GO-02] Yük testi:

 50 paralel request / birden fazla job → GPU %90+ civarı, hata yok.

 [GO-03] Backup/restore testi:

 pg_dump backup’tan yeni instance’a restore.

 [GO-04] Log rotasyonu:

 /var/lib/docker/containers/*/*.log disk doldurmuyor.