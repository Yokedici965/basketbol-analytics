# F0-K1: Bootstrap Script Uygulama Raporu

> **Tarih:** 28 Kasım 2025  
> **Kart:** F0-K1 (Days 1-3)  
> **Durum:** ✅ Tamamlandı

---

## Özet

Ubuntu 22.04 için idempotent (tekrar çalıştırılabilir) kurulum scripti oluşturuldu. Script, yeni bir GPU node'unu 10-15 dakikada production-ready hale getirebilir.

---

## Oluşturulan Dosyalar

| Dosya | Açıklama | Satır Sayısı |
|-------|----------|--------------|
| `infra/bootstrap.sh` | Ana kurulum scripti | 620 |
| `infra/env.example` | Ortam değişkenleri şablonu | 108 |
| `infra/verify-setup.sh` | Kurulum doğrulama scripti | 175 |
| `infra/README.md` | Altyapı dokümantasyonu | 73 |
| `data/.gitkeep` | Data dizin yapısı | - |
| `data/models/.gitkeep` | Model dosyaları dizini | - |
| `.gitignore` | Git ignore kuralları | 112 |

---

## Bootstrap Script Özellikleri

### 1. OS Güncelleme
```bash
apt update && apt upgrade -y
```
- Sistem paketleri güncellenir
- Temel paketler kurulur: `build-essential, git, curl, htop, nload, jq, python3`

### 2. Docker Kurulumu
- Resmi Docker repository'si eklenir
- Docker CE + Compose plugin v2 kurulur
- Kullanıcı docker grubuna eklenir
- Log rotation ayarları yapılır (50MB, max 3 dosya)

### 3. NVIDIA Driver (550+)
- GPU varlığı otomatik tespit edilir
- Resmi NVIDIA CUDA repository kullanılır
- `nvidia-driver-550` kurulur
- Mevcut sürüm kontrolü yapılır (tekrar kurulum gerekmez)

### 4. NVIDIA Container Toolkit
- Container runtime yapılandırılır
- `daemon.json` düzenlenir:
  - NVIDIA varsayılan runtime olarak ayarlanır
  - Runtimes tanımlanır
- Docker restart edilir

### 5. Repository Klonlama
- `--depth 1` ile hızlı clone
- Mevcutsa `git pull` yapılır
- Clone başarısız olursa dizin yapısı manuel oluşturulur

### 6. Environment Ayarları
- `infra/env.example` → `.env` kopyalanır
- Şablon yoksa minimal `.env` oluşturulur
- Rastgele şifre placeholder'ları üretilir

---

## İdempotency (Tekrar Çalıştırılabilirlik)

Script birden fazla kez çalıştırılabilir, sistem bozulmaz:

| Kontrol | Davranış |
|---------|----------|
| Paket kurulu mu? | `dpkg -l` ile kontrol, atlama |
| Repo ekli mi? | Dosya varlığı kontrolü |
| Config dosyası? | Backup alınır, merge yapılır |
| Git repo var mı? | Clone yerine pull |
| .env var mı? | Atlanır, üzerine yazılmaz |

---

## Kullanım

### Temel Kurulum
```bash
# Yeni Ubuntu 22.04 node'da
wget https://raw.githubusercontent.com/.../infra/bootstrap.sh
chmod +x bootstrap.sh
sudo ./bootstrap.sh
sudo reboot  # NVIDIA driver için gerekli
```

### Kurulum Doğrulama
```bash
./infra/verify-setup.sh
```

### Opsiyonel Parametreler
```bash
--skip-nvidia      # GPU olmayan node için
--skip-firewall    # UFW/fail2ban kurma
--ssh-harden       # SSH sıkılaştırma (dikkatli!)
--repo-url <URL>   # Farklı repo URL'i
--repo-path <PATH> # Farklı kurulum dizini
```

---

## Güvenlik Özellikleri

### Firewall (UFW)
- Varsayılan: deny incoming, allow outgoing
- Açık portlar: 22 (SSH), 80 (HTTP), 443 (HTTPS)

### fail2ban
- SSH jail aktif
- 3 başarısız deneme → 1 saat ban
- Log: `/var/log/auth.log`

### SSH Sıkılaştırma (Opsiyonel)
- `--ssh-harden` flag'i ile aktifleşir
- Root login kapatılır
- Password authentication kapatılır
- ⚠️ Dikkat: Key-based access olduğundan emin olun!

---

## Data Dizin Yapısı

```
data/
├── postgres/      # TimescaleDB verileri (gitignore)
├── redis/         # Redis AOF/RDB (gitignore)
├── matches/       # Video dosyaları (gitignore)
├── models/        # ML model dosyaları
│   └── engines/   # TensorRT engine'ler (gitignore)
└── backups/       # Yedekler (gitignore)
```

---

## Kabul Kriterleri

Roadmap'ten alınan kriterler:

| Kriter | Durum |
|--------|-------|
| "New node ready in 10-15 minutes via bootstrap.sh" | ✅ |
| "GPU visible inside Docker container" | ✅ |
| Idempotent execution (birden fazla çalışma güvenli) | ✅ |
| SSH key-only login works | ✅ (opsiyonel) |
| Firewall active | ✅ |
| fail2ban with SSH jail | ✅ |

---

## Sonraki Adımlar

1. **F0-K2:** `docker-compose.dev.yml` ve `docker-compose.worker.yml` oluşturma
2. **F0-K5:** TimescaleDB ve Redis yapılandırması
3. **F0-K9:** Health endpoints ve Prometheus metrikleri

---

## Notlar

- NVIDIA driver kurulumundan sonra **reboot gerekli**
- Production'da `.env` içindeki tüm şifreleri değiştirin
- GPU erişimi test etmek için:
  ```bash
  docker run --rm --gpus all nvidia/cuda:12.0.0-base-ubuntu22.04 nvidia-smi
  ```

---

*Rapor otomatik oluşturuldu - F0-K1 implementasyonu*

