Şimdi her şeyi **baştan, tek GPU podu (A100 veya H100) + kolay taşınabilir kurulum + şimdilik NAS yok, lokal PC var** varsayımlarıyla toparlayıp **yeni “nihai üretim planını”** faz/kart formatında veriyorum. Önceki ana plandaki içeriği de bu yeni mimariye göre yeniden düzenliyorum. 

Bu plan bittiğinde:

* Donanım ne?
* Kod nereye yazılıyor?
* GPU pod ne yapıyor?
* Storage ne tarafta?
* SaaS’e nasıl evrilir?

gibi hiçbir yerde soru işareti kalmıyor.

---

# 0. GENEL MİMARİ – TEK GPU PODU + TAŞINABİLİR KURULUM

### 0.1. Donanım Modeli

* **Tek GPU Node (Worker Pod)**

  * GPU: **A100 80GB *veya* H100 80GB** (ikisi de desteklenecek)
  * RAM: 96–128 GB
  * Disk: ≥ 1 TB NVMe (mümkünse 2× NVMe RAID0)
  * OS: Ubuntu 22.04
  * Rol:

    * Tüm **eğitim** (YOLO, ReID, ST‑GCN, ActionFormer, vs.)
    * Tüm **offline maç işleme** (YouTube link → tam analiz)
    * **TensorRT engine build**
    * İstersen ilk aşamada **web backend + DB + Redis + dashboard da burada** çalışabilir (tek makine prod)

* **Mevcut PC (Senin Lokal Makinen)**

  * Kod geliştirme
  * GitHub push
  * GPU node’dan **sonuçların kopyalanacağı “arşiv diski”**
  * Şimdilik NAS yerine geçiyor

* **Gelecek (Opsiyonel)**

  * Ayrı web/VPS server
  * Ayrı NAS (24/7 çalışması gerekmiyor; geldiğinde sadece config değişecek)

---

### 0.2. Geliştirme ve Deployment Akışı

1. **Kod yazımı** → Senin PC’n (laptop/desktop)
2. **GitHub** → ana repo
3. **GPU node/pod**:

   * `git clone` (ilk sefer)
   * Sonraki deploy:

     * `git pull`
     * `docker compose up -d` veya `docker compose run job-worker ...`
4. Job bittikten sonra:

   * Sonuçlar Timescale + disk
   * Büyük dosyalar `storage_sync` ile **senin PC’ye rsync/scp** (şimdilik NAS yerine)

---

### 0.3. Repo & Docker Genel Yapısı

```text
repo-root/
  services/
    video-ingest/
    vision-core-gpu/
    tracking-association/
    ocr-worker/
    event-reasoning/
    court-mapper/
    tactical-analytics/
    data-api-gateway/
    dashboard-web/
    hitl-review-ui/
    # deepstream-adapter/   # (ileri seviye, şimdilik gerek değil)
  infra/
    docker-compose.dev.yml      # Lokal PC (CPU) için dev stack
    docker-compose.worker.yml   # Tek GPU node için üretim stack
    bootstrap.sh                # Yeni node’u ayağa kaldıran script
  models/
    yolov8/
    pose/
    reid/
    ocr/
    stgcn/
    actionformer/
  scripts/
    run_offline_job.py
    storage_sync/
    bench/
    export_to_cvat/
    import_from_cvat/
  data/                         # DB + artefact’lar için mount edilen root
  docs/
    architecture.md
    benchmarks.md
    security-baseline.md
    operations-runbook.md
    event-validation-report.md
  .github/workflows/
  .env.example
```

---

## FAZ 0 – FOUNDATION / DEVOPS & TAŞINABİLİR KURULUM

**Amaç:**
Tek GPU node’unda çalışan, başka node’a çok hızlı taşınabilen, Docker + GitHub tabanlı temel platformu kurmak.

---

### F0‑K1 – Donanım & OS & GPU Node Kurulumu

* Tek node:

  * GPU: A100 veya H100 (80GB)
  * RAM: 96–128 GB
  * Disk: ≥1 TB NVMe
* Kurulum:

  * Ubuntu 22.04
  * NVIDIA driver
  * NVIDIA Container Toolkit
  * Docker + docker compose
* Test:

  * `nvidia-smi`
  * Basit TensorRT inference script’i

**Kabul:**

* `nvidia-smi` GPU’yu düzgün gösteriyor, TensorRT test modeli çalışıyor.

---

### F0‑K2 – Monorepo & Servis İskeletleri

* Yukarıdaki repo yapısı oluşturulur.
* Her servis için:

  * `main.py` / entrypoint
  * `config.py` (ENV’den okuma)
  * `GET /health`
  * JSON stdout logging
* `legacy/` altında PoC’ler (compose’a bağlı olmayan eski denemeler)

**Kabul:**

* `docker compose -f infra/docker-compose.dev.yml up` ile dev stack,
* `docker compose -f infra/docker-compose.worker.yml up` ile worker stack **boş da olsa** ayağa kalkıyor.

---

### F0‑K3 – Geliştirme Akışı: Lokal → GitHub → GPU Pod

* Akış:

  1. Lokal PC’de kod yaz, test et
  2. Git commit + push (`main` veya `develop`)
  3. GPU node’da:

     ```bash
     ssh gpu-node
     cd basket-analytics
     git pull origin main
     docker compose -f infra/docker-compose.worker.yml up -d --build
     ```
* İleride istersen:

  * GitHub Actions:

    * Lint + test
    * Opsiyonel Docker image build
* Şimdilik container registry zorunlu değil; repo direkt GPU node’da build edilir.

**Kabul:**

* Yeni kodu deploy etmek için tek gereken: `git push` → GPU node’da `git pull && docker compose up`.

---

### F0‑K4 – Docker Compose Yapısı (dev & worker)

* `docker-compose.dev.yml` (lokal PC):

  * PostgreSQL/Timescale
  * Redis
  * data-api-gateway
  * dashboard-web
  * hitl-review-ui
  * (GPU gerektirmeyen servisler)
* `docker-compose.worker.yml` (GPU node):

  * Redis
  * Timescale/Postgres (istersen burada)
  * video-ingest
  * vision-core-gpu
  * tracking-association
  * ocr-worker
  * event-reasoning
  * court-mapper
  * tactical-analytics
  * job-worker (veya `run_offline_job.py` için tek container)

**Kabul:**

* Lokal PC’de API + UI + DB CPU ile çalışabilir,
* GPU node’da tüm pipeline GPU ile çalışabilir.

---

### F0‑K5 – DB (Timescale/Postgres) & Redis Kurulumu + Şema

* Redis (Docker):

  * internal network, `appendonly yes`
  * Streams:

    * `raw_frames_meta`
    * `detections`
    * `tracks`
    * `tracks_enriched`
    * `audio_events`
    * `events`
    * `tactical_events`
    * `human_review_queue`
* TimescaleDB:

  * `tracking_data` hypertable:

    * match_id, frame_idx, ts, track_id, class, x, y, bbox,
      team_id, player_id, jersey_number, possessor_id,
      court_x, court_y, pose_keypoints
  * `events` hypertable:

    * match_id, ts, event_type, player_id, team_id,
      zone_id, confidence, homography_quality, scene_quality, metadata
  * `tactical_events` hypertable

**Kabul:**

* Test insert/select çalışıyor,
* Basit stream yaz/oku işleminde Redis düzgün davranıyor.

---

### F0‑K6 – Storage Abstraction & `./data` Dizini

* Tüm kalıcı veriler **tek root altında**:

  ```text
  data/
    postgres/
    redis/
    matches/
      {match_id}/...
    models/
  ```
* Docker volume’ları bu path’e mount edilir.
* Konfig:

  * `STORAGE_ROOT=/app/data` (container içinde)
* Şimdilik:

  * `storage_sync` script’i GPU node → senin PC’ye rsync/scp yapacak
* Gelecekte NAS geldiğinde:

  * `STORAGE_ROOT` NAS mount’ına (ör. `/mnt/nas`) çevrilir, kod değişmez.

**Kabul:**

* Tek bir `data/` klasörünü taşıyarak tüm maçları ve DB’yi yeni node’a götürebiliyorsun.

---

### F0‑K7 – Secrets & Config Yönetimi

* `.env.example` → tüm config key’leri
* `.env` git-ignore
* Kritikte:

  * DB şifreleri
  * JWT secret
  * Provider API key’leri (varsa Tensordock, ödeme sistemi)
* Servisler:

  * `Pydantic Settings` veya benzeriyle ENV okur

**Kabul:**

* Repoda plaintext secret yok,
* Yeni ortam kurarken `.env.example` rehber olarak yeterli.

---

### F0‑K8 – Kod Kalitesi & Pre-Commit & CI Base

* Python:

  * `black`, `isort`, `ruff`, opsiyonel `mypy`
* `.pre-commit-config.yaml`
* GitHub Actions (minimum):

  * `lint-and-test.yml`:

    * `pip install -r requirements-dev.txt`
    * `pytest`
    * `ruff`, `black --check`, `isort --check`

**Kabul:**

* Hatalı formatlı / lint hatalı kodu commit/push etmek zorlaşmış,
* Basit CI pipeline çalışıyor.

---

### F0‑K9 – Health Checks & Metrikler v0

* Her servis:

  * `GET /health` → `{status: "ok"}`
  * `GET /metrics` → Prometheus için
* Prometheus + Grafana dev/worker compose’a eklenir.
* İlk metrikler:

  * `app_build_info`
  * `frames_processed_total`

**Kabul:**

* Grafana’dan servislerin ayakta olduğunu ve temel FPS throughput’unu görebiliyorsun.

---

### F0‑K10 – Log / Disk / Docker Housekeeping

* Log:

  * JSON stdout
* Docker:

  * `max-size: "50m"`, `max-file: 3`
* Periodik temizleme script:

  * `docker system prune`
  * Timescale vacuum + compression
* Disk izleme:

  * `%disk_used > 85%` alarmı (Prometheus alert veya basit cron mail)

**Kabul:**

* Uzun denemelerde disk dolup sistemi kilitlemiyor.

---

### F0‑K11 – Shared Memory & IPC (Ring Buffer)

* `video-ingest` ve `vision-core-gpu`:

  * `shm_size: "8g"`
  * `ipc: "host"`
* `/dev/shm` ≥ 8–16 GB
* `multiprocessing.shared_memory` ile büyük ring buffer:

  * slot yapısı: `owner_pid`, `last_access_ts`
* Startup’ta orphan slot temizleyici script

**Kabul:**

* 10 dakikalık 1080p video SHM üzerinden taşınırken OOM/crash olmadan işleniyor.

---

### F0‑K12 – Mini Benchmark & Profiling

* Sentetik 10 dk 1080p video:

  * YOLO TRT benchmark: fps, gpu_util, host_to_device_bw
* Full pipeline:

  * ingest → vision → tracking → event
* `scripts/bench/run_bench.py`:

  * `docs/benchmarks.md` içine sonuç yazar

**Kabul:**

* A100/H100 üzerinde pipeline’ın ne kadar sürdüğü, GPU ne kadar dolduğu net.

---

### F0‑K13 – Model Registry & Engine Build Pipeline (Tek Node)

* `model-registry/`:

  * `model_name`, `version`, `target_gpu`, `onnx_path`, `engine_path`
* Workflow:

  * PyTorch checkpoint → ONNX
  * ONNX → TensorRT engine (A100/H100 için)
* Script:

  ```bash
  python scripts/build_engine.py --model yolov8_player --target a100
  ```

**Kabul:**

* Yeni eğittiğin modeli tek komutla TRT engine’e çevirebiliyorsun.

---

### F0‑K14 – bootstrap.sh: Yeni Node’u 10–15 Dakikada Ayağa Kaldırma

* `infra/bootstrap.sh`:

  * OS update
  * Docker + NVIDIA toolkit kurulumu
  * repo clone (veya güncelleme)
  * `.env.example` → `.env` kopyası (sen dolduracaksın)
* Script idempotent:

  * Birden fazla çalıştırırsan bozmaz

**Kabul:**

* Yeni bir A100/H100 node’a geçtiğinde:

  * `curl .../bootstrap.sh | bash`
  * `.env`i doldur
  * `docker compose -f infra/docker-compose.worker.yml up -d`
    → sistem hazır.

---

## FAZ 1 – OFFLINE VISION MVP (TEK MAÇ, TEK GPU NODE)

**Amaç:**
YouTube linkinden alınan **tek maç** için ingest → detection → tracking → basic event → DB → basit UI’ye kadar end‑to‑end pipeline.

---

### F1‑K1 – Job Modeli & CLI/HTTP Entry Point

* `jobs` tablosu (şimdilik basit):

  * `id, match_id, youtube_url, status, created_at, started_at, finished_at`
* `run_offline_job.py`:

  * CLI:

    ```bash
    python scripts/run_offline_job.py --job-id 123 --youtube-url <url>
    ```
* Dev aşamada job’ı direkt CLI ile tetikleyebilirsin,
* İleride HTTP endpoint `POST /jobs` devreye girer.

**Kabul:**

* Tek komutla bir maç işleme job’ı başlatabiliyorsun.

---

### F1‑K2 – Ingest, Segment & NVDEC Decode

* `video-ingest`:

  * `yt-dlp` ile YouTube’dan video indir
  * 10–15 dakikalık segmentlere böl (quarter bazlı ideal)
* Decode:

  * NVDEC (öncelik)
  * Gerekirse FFmpeg fallback
* Parallel ingest:

  * 2–4 worker (konfig ile)

**Kabul:**

* `python ingest_cli.py <url>` → segmentler üretiliyor, kareler okunabiliyor.

---

### F1‑K3 – Shared Memory Ring Buffer (Zero-Copy)

* `video-ingest`:

  * Frame’leri `/dev/shm` ring buffer’a yazar
  * `raw_frames_meta` stream’ine:

    * match_id, segment_id, batch_id
    * `shm_key, offset, shape, dtype`
    * `pts_start, pts_end`
* `vision-core-gpu`:

  * Consumer group olarak `raw_frames_meta` okur,
  * SHM pointer ile frame batch’ini GPU’ya kopyalar
* Backpressure:

  * SHM %80 dolunca ingest yavaşlar veya frame atlar

**Kabul:**

* 10 dk video OOM olmadan işleniyor, `stream_lag_seconds` mantıklı.

---

### F1‑K4 – YOLOv8/v11 + TensorRT (Tek GPU)

* YOLOv8m/v11 modeli:

  * class: `player`, `ball`, `referee`
* TensorRT:

  * FP16
  * Dynamic shapes
* Batch size: 32–64

**Kabul:**

* GPU %70–90 arası dolu, `fps` metriği kaydediliyor.

---

### F1‑K5 – Detection Pipeline v1 (`detections` Stream)

* `vision-core-gpu`:

  * Her frame için:

    * frame_idx, pts, match_id, resize_scale
    * detections: [{class, conf, bbox}, ...]
  * `detections` stream’ine yazar

**Kabul:**

* Frame sayısı ile detection mesaj sayısı tutarlı.

---

### F1‑K6 – Tracking v1 (ByteTrack)

* `tracking-association`:

  * `detections` stream’ini consumer group olarak okur
  * Algoritma: ByteTrack
* Çıktı:

  * `tracks` stream:

    * frame_idx, pts, match_id
    * tracks: [{track_id, class, bbox, score}, ...]

**Kabul:**

* Kısa sekanslarda ID continuity makul, büyük kopmalar yok.

---

### F1‑K7 – Event‑Reasoning v1 (Shot Attempt / Make / Miss)

* `event-reasoning`:

  * `tracks` stream’ini okur
* Basit logic v1:

  * Ball’ın hareketi + hoop bölgesine yaklaşma
  * Top state (elde / havada) için basit heuristik
* Event tipleri:

  * `shot_attempt`, `shot_made`, `shot_missed`
* Her event:

  * `confidence` alanı (0–1)

**Kabul:**

* Bir test maçında manuel sayımın en az %60’ını yakalanıyor.

---

### F1‑K8 – Timescale Persist v1

* `tracking_data` tablosuna:

  * Frame + track verisi
* `events` tablosuna:

  * Şut event’leri
* Index:

  * (match_id, frame_idx)
  * (match_id, ts)

**Kabul:**

* Tek maçlık veri için sorgular hızlı çalışıyor.

---

### F1‑K9 – Data‑API‑Gateway v1

* FastAPI servis:

  * `GET /matches`
  * `GET /matches/{id}/events`
  * `GET /matches/{id}/tracking` (basit range)
* Şimdilik auth çok basit olabilir (tek admin user).

**Kabul:**

* Postman/curl ile match list + events çekilebiliyor.

---

### F1‑K10 – Dashboard v1 (Basit Analitik UI)

* Streamlit veya küçük React app:

  * Maç seçimi
  * Event listesi (şutlar)
  * Basit istatistikler:

    * FGA, FGM, FG%

**Kabul:**

* Tek maçlık end‑to‑end demo: YT link → pipeline → UI’da event listesi.

---

### F1‑K11 – Audio Ingest & Whistle Detection

* Ses kanalından spectrogram veya waveform
* Düdük modeli (YAMNet vb.)
* `audio_events` stream:

  * match_id, ts, event_type="whistle", confidence

**Kabul:**

* Düdüklerin büyük kısmı (~%90) yakalanıyor.

---

### F1‑K12 – AV Sync & Drift Yönetimi

* PTS bazlı tek “match clock”
* Segment başına PTS reset’leri normalleştirilir
* Drift ölçümü ve loglanması

**Kabul:**

* Düdük anı ile görüntü jestleri uyumlu (gözle hissedilen drift yok).

---

### F1‑K13 – Throughput & Cost Telemetry v1

* `jobs` tablosu alanları genişletilir:

  * `gpu_runtime_seconds`
  * `total_runtime_seconds`
* Metrikler:

  * `matches_per_hour`
  * `avg_runtime_per_match`

**Kabul:**

* Birkaç maç sonrası “bu GPU node’da 1 maç kaç dakikada bitiyor?” net.

---

### F1‑K14 – Storage Sync: GPU Node → Senin PC’n

* `scripts/storage_sync/sync_to_local.py`:

  * `data/matches/{match_id}` klasörünü:

    * SFTP/rsync ile senin PC’ne kopyalar
* Senin PC’nde:

  ```text
  local_archive/
    {match_id}/...
  ```

**Kabul:**

* Tek komutla belirli bir maçın tüm çıktısını lokal bilgisayarına alabiliyorsun.

---

## FAZ 2 – BROADCAST-GRADE TRACKING & IDENTITY

**Amaç:**
Oyuncu & top takibi + takım rengi + forma numarası + global ReID ile **yayın kalitesine** yakın kimlik doğruluğu.

---

### F2‑K1 – Vision Core v2: Multi‑Scale, SAHI, Pose & ReID

* YOLO eğitiminde:

  * multi‑scale
  * mosaic
  * motion blur augment
* İnference:

  * 4K girişte SAHI:

    * Görüntüyü slice + YOLO + merge
* Ek modeller:

  * Pose (YOLO‑Pose vb.)
  * ReID (OSNet)

**Kabul:**

* Uzak oyuncu/top kaçışları belirgin azalır.

---

### F2‑K2 – Kamera Hareketi Kompanzasyonu (CMC)

* Saha çizgileri / arka plan özellikleri ile optik akış
* Kamera parametreleri:

  * pan_x, pan_y, zoom
* Kalman filter ile smoothing
* Tracking algoritmasına bu hareket bilgisi eklenir

**Kabul:**

* Hızlı pan’larda ID kopmaları belirgin azalıyor.

---

### F2‑K3 – BoT‑SORT Ana Tracker Olarak

* Tracking:

  * BoT‑SORT (IoU + CMC + ReID)
* ReID:

  * Her karede değil, belirli aralıklarda ve kayıplarda

**Kabul:**

* ByteTrack’e göre ID switch sayısı en az %50 düşmüş.

---

### F2‑K4 – Global ReID Galerisi

* Maç boyunca oyuncu embedding galerisi
* Galeri dinamik:

  * OCR ile doğrulanmış track’lerden gelen embedding’ler ile güncellenir

**Kabul:**

* Oyuncu çıkıp tekrar girdiğinde ID büyük oranda aynı kalıyor.

---

### F2‑K5 – Takım ID (Renk Kümeleme)

* Her oyuncu bbox’ının üst kısmından HSV histogram
* K‑Means / GMM ile cluster:

  * 2 takım + 1 hakem
* Zaman içinde majority vote ile `team_id` atanır

**Kabul:**

* Oyuncuların %95+’i doğru takıma atanıyor.

---

### F2‑K6 – Forma Numarası OCR (STN + PARSeq + Voting)

* `ocr-worker`:

  * `tracks` stream’ini dinler
* Keyframe seçimi:

  * Track için en net N kare
* STN:

  * Forma ROI düzleştirilir
* OCR:

  * PARSeq model ile numara okunur
* Voting:

  * Track bazında confidence weighted majority

**Kabul:**

* Temiz sahnede forma numarası doğruluğu ≥ %90.

---

### F2‑K7 – Ball Tracking & Possessor ID v2

* Top için ayrı Kalman + fiziksel model
* Her kare:

  * Topa en yakın oyuncu + top state
* `possessor_id` alanı:

  * Eşik üstü güvenli karelerde set edilir

**Kabul:**

* Maçın büyük çoğunluğunda “top kimde” doğru.

---

### F2‑K8 – tracking_data v2 Şema & Query

* `tracking_data` tablosuna:

  * `team_id`, `player_id`, `jersey_number`, `possessor_id`, `pose_keypoints`
* Index:

  * `(match_id, player_id, ts)`
  * `(match_id, team_id, ts)`

**Kabul:**

* Oyuncu ısı haritası ve possession sorguları hızlı.

---

### F2‑K9 – API & Dashboard v2: Kimlik & Track Görselleştirme

* API:

  * `GET /players/{id}/tracks`
  * `GET /teams/{id}/players`
* UI:

  * Saha üzerinde track izi:

    * Renk = takım
    * Label = forma no

**Kabul:**

* Bir oyuncunun maç boyunca koştuğu yollar ve şut noktaları görsel olarak takip edilebiliyor.

---

### F2‑K10 – Broadcast Eval + CVAT Roundtrip

* 10–15 dk anotasyonlu test set:

  * ID, takım, forma no ground truth
* Metrikler:

  * ID stability
  * team accuracy
  * jersey OCR accuracy
* CVAT:

  * Zor örnekler export/import

**Kabul:**

* Eval raporu ve CVAT roundtrip süreci tam; hangi durumda ne kadar başarılı olduğunu biliyorsun.

---

## FAZ 3 – SAHA ANLAYIŞI, ZONAL ANALİTİK, HIGHLIGHT & HITL

**Amaç:**
Ekran koordinatlarından saha koordinatlarına geçip, taktik zonal istatistikler, highlight motoru ve insan onay (HITL) ile kaliteyi arttırmak.

---

### F3‑K1 – Court Segmentation & Scene Quality

* Segmentation modeli (U‑Net/DeepLab):

  * Saha çizgileri, boyalı alan, üçlük yayı, pota, orta saha
* `scene_quality_score`:

  * Görünen saha alanına göre

**Kabul:**

* Maskeler görsel olarak doğru; saha görünmeyen karelerde `scene_quality` düşük.

---

### F3‑K2 – Kalibrasyon Tabanlı Saha Kaydı (Homografi Ötesi)

* FIBA/NBA saha template’in 3D modeli kullanılır
* Kamera parametreleri:

  * pan, tilt, zoom, focal length
* TVCalib / benzeri yöntemler
* Zaman içinde Kalman smoothing
* Çıktı:

  * Her frame için:

    * `court_x, court_y` koordinatları
    * `homography_confidence`

**Kabul:**

* Oyuncu sabit dururken `court_x,y` titremiyor,
* Zoom in/out sahnelerinde de stabil.

---

### F3‑K3 – Zone Mapping Servisi

* Sahayı zone’lara bölen kütüphane:

  * paint, midrange, corner 3, top 3 vb.
* Input:

  * `court_x, court_y`
* Output:

  * `zone_id`

**Kabul:**

* Koç gözüyle zone tanımı mantıklı.

---

### F3‑K4 – Event‑Reasoning v2 (Hücum)

* Event tipleri:

  * 2/3 sayılık şut
  * fast break
  * layup/dunk
  * and‑one
  * putback
  * creative assist
* Sinyaller:

  * hız, spacing, zone, possessor değişimleri
  * `scene_quality`, `homography_confidence`

**Kabul:**

* Etiketli set üzerinde hücum event F1 skorları tatmin edici.

---

### F3‑K5 – Event‑Reasoning v2 (Savunma)

* Event tipleri:

  * steal
  * block
  * defensive rebound
  * good contest
* Aynı şekilde confidence alanları ile event kayıtları

**Kabul:**

* Bariz blok/steal pozisyonlarının çoğu yakalanıyor.

---

### F3‑K6 – Highlight Motoru

* Event skorlaması:

  * Event tipi
  * Skor farkı / maç durumu
  * Rarity
  * Ses heyecanı (kalabalık gürültüsü)
* `highlights` tablosu:

  * match_id, start_ts, end_ts, reason, score

**Kabul:**

* Otomatik highlight listesi “izlenebilir maç özeti” kalitesinde.

---

### F3‑K7 – Zone‑Based Shot Charts & Analitik

* View’lar:

  * `player_zone_stats`
  * `team_zone_stats`
* Zone başına:

  * FGA, FGM, FG %
* Heatmap:

  * `court_x, court_y`

**Kabul:**

* UI’da oyuncu ve takım bazlı şut haritaları sorunsuz gösteriliyor.

---

### F3‑K8 – API & Dashboard v3: Shot Chart + Highlight + Filtreler

* API:

  * `GET /matches/{id}/highlights`
  * `GET /players/{id}/zone-stats`
  * `GET /teams/{id}/zone-stats`
* UI:

  * Interaktif shot chart
  * Highlight listesi + video player
  * Zone / event tipi filtreleri

**Kabul:**

* “X oyuncusunun corner üçlükleri + sadece kazandığımız maçlar” gibi filtreler yapılabiliyor.

---

### F3‑K9 – Validasyon & Koç Feedback

* Etiketli maç kesiti:

  * Tüm event tipleri için Precision/Recall/F1
* Koç/analist review seansları
* Rapor:

  * `docs/event-validation-report.md`

**Kabul:**

* Koç, çıkan sonuçları “anlamlı ve kullanılabilir” buluyor.

---

### F3‑K10 – Event Review & HITL UI

* `hitl-review-ui`:

  * `events` tablosundan gri bölge event’leri listeler:

    * `0.4 ≤ confidence ≤ 0.7` veya önem seviyesi yüksek event’ler
* Kullanıcı aksiyonları:

  * Onayla
  * Tip değiştir
  * Sil
* `event_corrections` tablosu:

  * Tüm düzeltmeler kaydedilir
* Training pipeline:

  * Bu düzeltmeler en değerli label kaynağı

**Kabul:**

* Operatör, modelin kararsız kaldığı pozisyonları hızlıca düzeltebiliyor.

---

## FAZ 4 – PLATFORM, OPERASYON & SAAS KATMANI (TEK GPU NODE İLE)

**Amaç:**
Kullanıcı hesabı, kredi sistemi, job scheduler, güvenlik, loglama gibi **ürünü SaaS’a dönüştüren** katman.
**Not:** Domain/hosting/NAS bu fazda **istersen** devreye girer; önce offline pipeline’ı bitirebilirsin.

---

### F4‑K1 – Kullanıcı & Auth Sistemi

* Tablolar:

  * `users(id, email, password_hash, role, created_at)`
* Auth:

  * JWT access + refresh token
  * Roller: `user`, `coach`, `admin`
* API:

  * `POST /auth/register`
  * `POST /auth/login`
  * `POST /auth/refresh`

**Kabul:**

* Kullanıcı oluşturma ve login süreci çalışıyor; JWT ile korunan endpoint’ler var.

---

### F4‑K2 – Security Hardening & API Gateway

* FastAPI behind reverse proxy (nginx/traefik)
* TLS (Let’s Encrypt)
* Network:

  * dışarıya sadece 80/443 açık
  * DB/Redis internal network’te
* Rate limit & basic audit log

**Kabul:**

* Dış dünyadan doğrudan DB/Redis’e erişim yok; tüm istekler gateway’den geçiyor.

---

### F4‑K3 – Job Scheduler & Worker Orkestrasyonu (Tek GPU Node)

* `jobs` tablosu geniş:

  * `id, user_id, match_id, youtube_url, status, priority, gpu_runtime_seconds, total_runtime_seconds, cost_estimate`
* `job-scheduler` servisi:

  * `status='queued'` job bulur
  * GPU boşsa:

    * `docker compose -f docker-compose.worker.yml run job-worker --job-id ...`
  * Job bitince:

    * `status='done'`
    * süre ve cost hesapları yazılır

**Kabul:**

* Birden fazla job kuyruğa atılınca sıralı veya konfig’e göre paralel işlenebiliyor.

---

### F4‑K4 – Observability v2 (GPU, Redis, SHM)

* Prometheus metrikleri:

  * `gpu_utilization`
  * `gpu_memory_used`
  * `redis_stream_lag_seconds`
  * `shm_usage_bytes`
  * `jobs_processed_total`
* Grafana dashboard:

  * Pipeline view
  * GPU view
  * Job throughput

**Kabul:**

* Herhangi bir yavaşlama olduğunda kaynağını (GPU mu, Redis mi, event-reasoning mi) görebiliyorsun.

---

### F4‑K5 – Error Handling & Crash Recovery

* Exception sınıfları:

  * validation
  * retriable
  * fatal
* Redis Streams:

  * pending message yönetimi (consumer groups)
* DB yazımı:

  * idempotent upsert (aynı event ikinci kez gelse zarar vermesin)
* Job yeniden başlatma:

  * Segment bazlı tasarım sayesinde job yeniden tetiklendiğinde kaldığı yerden devam edebiliyor.

**Kabul:**

* Worker kill/restart durumunda pipeline bozulmadan toparlanıyor.

---

### F4‑K6 – Test Suite & CI/CD

* Unit test:

  * shot detection logic
  * zone mapping
  * OCR voting
  * kalibrasyon fonksiyonları
* Integration test:

  * Fake Redis → gerçek DB → API → JSON response
* E2E:

  * Kısa test videosu → job → UI’da sonuç

**Kabul:**

* CI kırıkken (test fail) `main` branch’e merge yapılamıyor.

---

### F4‑K7 – Resource & Cost Management

* Konfig:

  * `GPU_HOURLY_COST` (örn. kendi hesabına göre)
* Metrik:

  * `cost_per_match = gpu_runtime_seconds * GPU_HOURLY_COST / 3600`
* Dashboard:

  * Maç başına ortalama maliyet grafiği

**Kabul:**

* “Bu node’da 1 maçın GPU maliyeti yaklaşık X $” net olarak görülebiliyor.

---

### F4‑K8 – Backup & Restore Stratejisi

* Timescale:

  * Günlük `pg_dump` → `data/backups/` dizinine
* `data/matches/`:

  * Periyodik `tar.gz` snapshot’lar
* Restore senaryosu:

  * Yeni node’a geçerken bu backup’lar kullanılır

**Kabul:**

* Node kaybı durumunda veri kaybı minimum; backup’tan ayağa kaldırabiliyorsun.

---

### F4‑K9 – Operasyon Runbook’u

* `docs/operations-runbook.md`:

  * Yeni maç job’u nasıl açılır?
  * Job stuck olursa ne yapılır?
  * Redis/DB problemi nasıl teşhis edilir?
  * Yeni node nasıl devreye alınır?

**Kabul:**

* Projeye yeni dahil olan biri bu dokümanla temel operasyonu öğrenebiliyor.

---

### F4‑K10 – Kredi / Maç Hakkı Sistemi

* Tablolar:

  * `users(credits, plan, ...)`
  * `payments(user_id, provider, amount, currency, created_at)`
* İş mantığı:

  * Paket → `credits += N`
  * Job start → `credits -= 1`
  * Fail olursa → kredi iadesi
* Admin:

  * Panelden kredi ekleme/çıkarma

**Kabul:**

* Kullanıcı kredi bitince yeni maç job’u açamıyor; paket alıp devam ediyor.

---

### F4‑K11 – Admin Panel

* Admin UI:

  * Kullanıcı listesi
  * Kredi düzenleme
  * Job listesi + durum
  * GPU kullanım grafikleri
  * Basit konfig (fiyat parametreleri, vb.)

**Kabul:**

* Admin, sistemin tamamını buradan yönetebiliyor.

---

### F4‑K12 – Deployment Senaryoları: Tek Makine vs Ayrı Web + GPU

* Senaryolar:

  1. **Tek Makine:**

     * GPU node = hem web + DB + Redis + worker
     * En basit başlangıç
  2. **Ayrı Web + GPU Node:**

     * Küçük VPS’te web + DB
     * GPU node sadece worker rolünde
* Tüm config `.env` ile seçilebilir:

  * `DB_HOST`, `REDIS_HOST`, `API_BASE_URL` vs.

**Kabul:**

* İstediğinde sistemi tek makine → çift makine topolojiye sorunsuz taşıyabiliyorsun.

---

### F4‑K13 – Domain & Hosting (OPSİYONEL, ZAMANI GELİNCE)

* Domain satın alma
* Web backend + frontend’i VPS/Vercel’e deploy
* DNS + TLS

**Kabul:**

* Kullanıcılar `https://seninsistem.com` üzerinden login olup maç yükleyebiliyor.
  (Ama bunu yapmak zorunda değilsin; offline/local modda da sistem tam çalışır.)

---

## FAZ 5 – TAKTİK ANALİZ & ACTIVE LEARNING

**Amaç:**
Set tanıma (PnR, Horns, ISO, Press, ATO), oyuncu rolleri, tendency raporları ve insan geri beslemeli active learning.

---

### F5‑K1 – Taktik Dataset & Label Pipeline

* Kendi maçlarından 10–20 tanesi:

  * `pick_and_roll`, `horns`, `iso`, `press`, `ATO` etiketleri
* CVAT:

  * Track düzeltmeleri
  * Set başlangıç/bitiş işaretleme

**Kabul:**

* En az birkaç yüz etiketli possession hazır.

---

### F5‑K2 – Skeleton Normalization Layer

* `skeleton_mapper.py`:

  * YOLO‑Pose keypoint’lerini ST‑GCN/ActionFormer’in istediği topolojiye çevirir
* Hem training hem inference pipeline’ında kullanılır

**Kabul:**

* Model input skeleton formatları dataset ile birebir uyumlu.

---

### F5‑K3 – ST‑GCN Fast Path

* Input:

  * 5–10 FPS’e downsample skeleton + track verisi
* Model:

  * Hafif ST‑GCN
* Output:

  * Possession bazlı kaba taktik etiketi:

    * none, pnr, horns, iso, handoff, vb.

**Kabul:**

* Etiketli veri üzerinde makul F1, inference hızlı.

---

### F5‑K4 – ActionFormer Offline Path

* Input:

  * ST‑GCN feature’ları + gerekirse video feature’ları
* H100/A100 node üzerinde offline çalıştırılır
* Tüm maçı veya ST‑GCN’in ilginç gördüğü segmentleri işler

**Kabul:**

* PnR, Horns, ATO gibi setler başlangıç/bitişleriyle lokalize edilebiliyor.

---

### F5‑K5 – Set Recognition & Press Break Motorları

* Event’ler:

  * `set_type` (pnr, horns, iso, …)
  * `defensive_formation`
  * `result` (score, turnover, vs.)
* Özellikle press ve press break analizleri

**Kabul:**

* “Bu takım PnR’ı şu oranda oynuyor, ATO performansı şu” gibi raporlar üretilebiliyor.

---

### F5‑K6 – Scouting & Tendency Analytics

* Taktik veriden:

  * oyuncu rolleri (ball handler, roller, spacer)
  * takım set frekansları
  * ATO/press verimliliği

**Kabul:**

* Koç, rakip analizi için bu raporları kullanabilir seviyede.

---

### F5‑K7 – ML‑Ops & Model Versiyonlama

* Model registry:

  * YOLO, pose, ReID, OCR, ST‑GCN, ActionFormer versiyonları
* Her model için:

  * Eval set’te otomatik test
  * Model versiyonu config ile seçilir

**Kabul:**

* Production’da hangi model versiyonu çalışıyor net; rollback kolay.

---

### F5‑K8 – Taktik UI

* Dashboard’da taktik sekmesi:

  * set frekansları
  * press break başarı
  * ATO verimliliği
  * oyuncu rol dağılımları

**Kabul:**

* Analist birkaç tıkla takımın taktik profilini çıkartabiliyor.

---

### F5‑K9 – Active Learning Loop

* Modelin en kararsız kaldığı sample’lar:

  * yüksek entropy / orta confidence
* Otomatik olarak “hard_samples” CVAT projesine export
* İnsan anotasyonu sonrası:

  * Train set’te oversample

**Kabul:**

* Zor sahnelerde (fast break, occlusion, kötü ışık) performans zamanla bariz artıyor.

---

## FAZ 6 – OPSİYONEL GELECEK: CANLI / MULTI‑STREAM (İSTERSEN SONRA)

Bu fazı şu anlık sadece not olarak bırakıyorum:

* Eğer ileride L4 veya ekstra GPU ekleyip **canlı veya neredeyse canlı analiz** yapmak istersen:

  * DeepStream tabanlı live pipeline
  * L4 cluster veya aynı node’da düşük sayıda stream
  * Live API (`/live/streams/...`)
* Şu an için:

  * **Off‑line pipeline + tek GPU node** ile tam üretim sistemi bitiyor,
  * Faz 6’ya mecbur değilsin.

---

## SON ÖZET

* Artık mimari **tek GPU node (A100 veya H100) + Docker compose + GitHub + lokal PC arşivi** üzerine kurulu.
* **NAS yok, domain/hosting yok** varsayımıyla başlayıp,

  * İleride NAS ve domain ekleyebileceğin şekilde **soyutlanmış storage ve deployment** var.
* Her faz, kart kart:

  * Ne yapılacak?
  * Neden?
  * Kabul kriteri ne?

net şekilde yazıldı; yeni bir node’a taşımaktan SaaS’e açmaya kadar her adım belirli.1. Docker Shared Memory (/dev/shm) Yapılandırması (Kritik Hata)
Hata Nedir? Docker konteynerleri varsayılan olarak sadece 64MB paylaşımlı bellek (shared memory) alanı ile başlar. Planınızda multiprocessing.shared_memory ve PyTorch DataLoader yoğun şekilde kullanılıyor.

Neden Kritiktir? Yüksek çözünürlüklü video karelerini (1080p/4K) bellek üzerinden taşırken veya PyTorch ile model eğitirken bu 64MB anında dolar. Sonuç: RuntimeError: DataLoader worker (pid) is killed by signal: Bus error. Sistem sessizce çöker, loglarda net bir hata göremezsiniz.   

Nasıl Düzeltilmeli? docker-compose.worker.yml dosyasında GPU ve Vision servisleri için bellek limitini kaldırın veya artırın:

YAML

services:
  vision-core-gpu:
    shm_size: '32gb'  # Veya sistem RAM'inin %30'u
    ulimits:
      memlock: -1     # GPU belleğini kilitlemek için gerekli
    volumes:
      - /dev/shm:/dev/shm  # Host ve Container arası Zero-Copy için
2. Python "Zombie" Shared Memory Sızıntıları
Hata Nedir? Python'un multiprocessing.shared_memory modülü, süreç (process) çöktüğünde (crash/kill) belleği otomatik olarak temizlemez.

Neden Kritiktir? Eğer vision-core servisi bir hata verip yeniden başlarsa (restart policy), önceki süreçten kalan psm_xxxx dosyaları /dev/shm içinde birikir. Birkaç saat içinde RAM tamamen dolar ve sunucu kilitlenir (OOM Killer devreye girer).   

Nasıl Düzeltilmeli? vision-core servisi başladığında (entrypoint script'i içinde) önceki kalıntıları temizleyen bir "Reaper" (orakçı) kodu çalıştırılmalıdır:

Python

# Servis başlamadan önce
import os, glob
# Dikkat: Sadece kendi oluşturduğunuz prefix'leri silin
for f in glob.glob("/dev/shm/psm_*"):
    try: os.unlink(f)
    except: pass
Ayrıca SharedMemoryManager kullanarak bellek yönetimini bir context manager (with bloğu) içine hapsetmek en güvenli yoldur.   

3. Veri Senkronizasyonu: Rsync Yerine Rclone
Hata Nedir? Plan, GPU node'dan lokal PC'ye veri çekmek için rsync öneriyor.

Neden Kritiktir? rsync tek iş parçacıklıdır (single-threaded). Bulut ile eviniz arasındaki ağda gecikme (latency) olacağı için, 1Gbps hattınız olsa bile rsync bunun ancak küçük bir kısmını kullanabilir. Büyük video dosyaları (50-100GB) saatler sürer.   

Nasıl Düzeltilmeli? Rclone kullanın. Rclone, dosyayı parçalara bölerek paralel (multi-threaded) indirir.

Komut: rclone sync --transfers=16 --multi-thread-streams=4 gpu_remote:/data/matches local:/archive

Bu değişiklik transfer hızını 4-10 kat artıracaktır.

4. Redis Güvenliği ve Veri Yapısı
Hata Nedir? Redis stream'lerine ham veri referansları (shm_key) yazılıyor ancak Redis bağlantısı için sadece "internal network" varsayılıyor. Tailscale gibi VPN'ler kullanılsa bile, Redis varsayılan olarak şifrelemesizdir.

Neden Kritiktir? Eğer ileride web sunucusu (VPS) ile GPU node'u ayırırsanız, internet üzerinden (VPN tüneli bile olsa) şifrelemesiz Redis trafiği risklidir. Ayrıca Redis'in tek thread yapısı, çok yüksek FPS'te metadata yazarken darboğaz olabilir.

Nasıl Düzeltilmeli?

Güvenlik: Redis 6.0+ ile gelen TLS (mTLS) desteğini aktif edin. Hem sunucu hem istemci sertifika doğrulamalıdır.   

Performans: Redis'e her kare için (frame-by-frame) yazmak yerine, batch (örneğin 30 karelik paketler) halinde yazın. Bu, ağ trafiğini (overhead) %90 azaltır.

5. Model Seçimi: A100 vs H100 ve ActionFormer
Hata Nedir? Plan, A100 ve H100'ü birbirinin alternatifi olarak görüyor. Ancak ActionFormer (Transformer tabanlı) kullanacağınızı belirttiniz.

Neden Kritiktir? H100, Transformer modelleri için özel bir motor (Transformer Engine) ve FP8 desteği içerir. ActionFormer gibi modellerde H100, A100'e göre 2-3 kat daha hızlı eğitim ve çıkarım (inference) sunar. A100 ile yapacağınız eğitimler günlerce sürebilirken, H100 ile saatlere düşebilir. CNN tabanlı YOLO için fark azdır, ancak Transformer için devasadır.   

Nasıl Düzeltilmeli? Eğer bütçe elveriyorsa, özellikle Faz 5 (Taktik Analiz/ActionFormer) başladığında kesinlikle H100 tercih edilmelidir. Başlangıç (YOLO) için A100 yeterlidir.

6. Saha Kalibrasyonu (Homografi) Yaklaşımı
Hata Nedir? Plan, "Saha çizgileri / arka plan özellikleri ile optik akış" ve basit homografi öneriyor.

Neden Kritiktir? Spor yayınlarında kameralar çok hızlı "Zoom-In" yapar ve saha çizgileri (keypoints) görüntüden kaybolur. Bu durumda standart homografi algoritmaları referans noktasını kaybeder ve sistem çöker veya koordinatları yanlış hesaplar (drift).   

Nasıl Düzeltilmeli? Sadece çizgi kesişimlerine değil, Semantik Segmentasyon tabanlı bir yaklaşıma (örneğin TVCalib veya SportsFieldRegistration) geçilmelidir.

Yöntem: Görüntüdeki çizgiler kaybolsa bile, oyuncuların boyutu ve sahanın genel dokusundan (texture) tahminde bulunan, önceki karelerden gelen bilgiyi Kalman Filtresi ile birleştiren bir "stateful" (durum koruyan) tracker kullanılmalıdır. bu planın değerlendirlimesi bunlarıd göz önünde bulunduur kendi araştırmanı da yap sonrsında 

