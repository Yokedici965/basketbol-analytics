# Infrastructure

Bu dizin, Basketball Analytics Platform altyapı dosyalarını içerir.

## Dosyalar

### `bootstrap.sh`
Ubuntu 22.04 için idempotent kurulum scripti. Yeni bir GPU node'unu 10-15 dakikada hazır hale getirir.

**Kullanım:**
```bash
# Temel kurulum
sudo ./bootstrap.sh

# NVIDIA driver olmadan (CPU-only node için)
sudo ./bootstrap.sh --skip-nvidia

# SSH hardening ile (dikkatli kullanın!)
sudo ./bootstrap.sh --ssh-harden

# Custom repo URL ile
sudo ./bootstrap.sh --repo-url https://github.com/your-org/basketball-analytics.git
```

**Özellikler:**
- OS update/upgrade
- Docker + Docker Compose plugin
- NVIDIA driver (550+)
- nvidia-container-toolkit
- UFW firewall + fail2ban
- Repo clone veya pull
- .env dosyası oluşturma

### `env.example`
Environment değişkenleri şablonu. Root dizine `.env` olarak kopyalanır.

### `docker-compose.dev.yml` (TODO: F0-K2)
Development stack: Timescale, Redis, API, Dashboard

### `docker-compose.worker.yml` (TODO: F0-K2)
GPU worker stack: video-ingest, vision-core, tracking, event-reasoning

## Kurulum Sırası

1. **GPU Node Hazırlığı (F0-K1)**
   ```bash
   # Yeni Ubuntu 22.04 node'da
   wget https://raw.githubusercontent.com/.../infra/bootstrap.sh
   chmod +x bootstrap.sh
   sudo ./bootstrap.sh
   sudo reboot  # NVIDIA driver için gerekli
   ```

2. **Doğrulama**
   ```bash
   nvidia-smi
   docker run --rm --gpus all nvidia/cuda:12.0.0-base-ubuntu22.04 nvidia-smi
   ```

3. **Servis Başlatma (F0-K2)**
   ```bash
   cd /opt/basketball-analytics
   docker compose -f infra/docker-compose.dev.yml up -d
   ```

## Notlar

- Script idempotent'tır: birkaç kez çalıştırılabilir
- Her değişiklik öncesi backup alınır
- NVIDIA driver kurulumundan sonra reboot gerekir
- Production için `.env` içindeki tüm şifreleri değiştirin

