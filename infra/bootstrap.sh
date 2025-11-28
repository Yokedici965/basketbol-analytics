#!/usr/bin/env bash
#
# bootstrap.sh - Idempotent Ubuntu 22.04 setup for Basketball Analytics GPU Node
#
# Usage: sudo ./bootstrap.sh [OPTIONS]
#   --skip-nvidia       Skip NVIDIA driver installation
#   --skip-firewall     Skip firewall configuration
#   --ssh-harden        Enable SSH hardening (caution: may lock you out)
#   --repo-url URL      Custom repository URL
#   --repo-path PATH    Custom local path for repo
#   --help              Show this help
#
# F0-K1: Days 1-3 of roadmap
#

set -euo pipefail

# =============================================================================
# CONFIGURATION
# =============================================================================

NVIDIA_DRIVER_VERSION="550"
CUDA_VERSION="12.4"
DOCKER_COMPOSE_VERSION="2.24.0"
REPO_URL="${REPO_URL:-https://github.com/your-org/basketball-analytics.git}"
REPO_PATH="${REPO_PATH:-/opt/basketball-analytics}"
INSTALL_USER="${SUDO_USER:-$USER}"

# Feature flags (can be overridden via CLI)
INSTALL_NVIDIA=true
CONFIGURE_FIREWALL=true
HARDEN_SSH=false

# =============================================================================
# COLORS & LOGGING
# =============================================================================

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

log_info()    { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[✓]${NC} $1"; }
log_warn()    { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error()   { echo -e "${RED}[ERROR]${NC} $1" >&2; }
log_step()    { echo -e "\n${CYAN}========== $1 ==========${NC}\n"; }

# =============================================================================
# HELPER FUNCTIONS
# =============================================================================

command_exists() {
    command -v "$1" &>/dev/null
}

is_package_installed() {
    dpkg -l "$1" 2>/dev/null | grep -q "^ii"
}

apt_install_if_missing() {
    local pkg="$1"
    if ! is_package_installed "$pkg"; then
        log_info "Installing $pkg..."
        apt-get install -y "$pkg" >/dev/null 2>&1
        log_success "$pkg installed"
    else
        log_info "$pkg already installed, skipping"
    fi
}

backup_file() {
    local file="$1"
    if [ -f "$file" ]; then
        cp "$file" "${file}.bak.$(date +%Y%m%d_%H%M%S)"
        log_info "Backed up $file"
    fi
}

# Merge JSON config using jq (or python if jq not available)
merge_json_config() {
    local file="$1"
    local new_config="$2"
    
    if [ -f "$file" ]; then
        if command_exists jq; then
            local merged
            merged=$(jq -s '.[0] * .[1]' "$file" <(echo "$new_config"))
            echo "$merged" > "$file"
        else
            # Fallback: use Python
            python3 << EOF
import json
with open('$file', 'r') as f:
    existing = json.load(f)
new = json.loads('''$new_config''')
existing.update(new)
with open('$file', 'w') as f:
    json.dump(existing, f, indent=2)
EOF
        fi
    else
        echo "$new_config" > "$file"
    fi
}

# =============================================================================
# ARGUMENT PARSING
# =============================================================================

show_help() {
    head -n 14 "$0" | tail -n 12 | sed 's/^#//'
    exit 0
}

while [[ $# -gt 0 ]]; do
    case $1 in
        --skip-nvidia)
            INSTALL_NVIDIA=false
            shift
            ;;
        --skip-firewall)
            CONFIGURE_FIREWALL=false
            shift
            ;;
        --ssh-harden)
            HARDEN_SSH=true
            shift
            ;;
        --repo-url)
            REPO_URL="$2"
            shift 2
            ;;
        --repo-path)
            REPO_PATH="$2"
            shift 2
            ;;
        --help|-h)
            show_help
            ;;
        *)
            log_error "Unknown option: $1"
            show_help
            ;;
    esac
done

# =============================================================================
# PRE-FLIGHT CHECKS
# =============================================================================

log_step "Pre-flight Checks"

# Must be root
if [ "$EUID" -ne 0 ]; then
    log_error "This script must be run as root (use sudo)"
    exit 1
fi

# Check Ubuntu version
if [ -f /etc/os-release ]; then
    . /etc/os-release
    if [ "$ID" != "ubuntu" ] || [[ "$VERSION_ID" != "22.04"* ]]; then
        log_warn "This script is designed for Ubuntu 22.04, detected: $ID $VERSION_ID"
        read -p "Continue anyway? (y/N) " -n 1 -r
        echo
        [[ ! $REPLY =~ ^[Yy]$ ]] && exit 1
    fi
fi

log_success "Pre-flight checks passed"

# =============================================================================
# PHASE 1: OS UPDATE & BASE PACKAGES
# =============================================================================

log_step "Phase 1: OS Update & Base Packages"

log_info "Updating package lists..."
apt-get update -qq

log_info "Upgrading packages (this may take a while)..."
DEBIAN_FRONTEND=noninteractive apt-get upgrade -y -qq

# Base packages
BASE_PACKAGES=(
    build-essential
    git
    curl
    wget
    htop
    nload
    iotop
    jq
    unzip
    software-properties-common
    apt-transport-https
    ca-certificates
    gnupg
    lsb-release
    python3
    python3-pip
    python3-venv
)

log_info "Installing base packages..."
for pkg in "${BASE_PACKAGES[@]}"; do
    apt_install_if_missing "$pkg"
done

log_success "Phase 1 complete: OS updated and base packages installed"

# =============================================================================
# PHASE 2: FIREWALL (OPTIONAL)
# =============================================================================

if [ "$CONFIGURE_FIREWALL" = true ]; then
    log_step "Phase 2: Firewall Configuration"
    
    apt_install_if_missing "ufw"
    
    # Check current status
    if ufw status | grep -q "Status: active"; then
        log_info "UFW already active, checking rules..."
    else
        log_info "Configuring firewall rules..."
        
        # Default deny incoming
        ufw default deny incoming >/dev/null 2>&1
        ufw default allow outgoing >/dev/null 2>&1
        
        # Allow SSH
        ufw allow 22/tcp comment 'SSH' >/dev/null 2>&1
        
        # Allow HTTP/HTTPS
        ufw allow 80/tcp comment 'HTTP' >/dev/null 2>&1
        ufw allow 443/tcp comment 'HTTPS' >/dev/null 2>&1
        
        # Enable firewall (non-interactive)
        echo "y" | ufw enable >/dev/null 2>&1
        
        log_success "Firewall configured and enabled"
    fi
    
    # fail2ban
    apt_install_if_missing "fail2ban"
    
    if [ ! -f /etc/fail2ban/jail.local ]; then
        cat > /etc/fail2ban/jail.local << 'EOF'
[DEFAULT]
bantime = 1h
findtime = 10m
maxretry = 5

[sshd]
enabled = true
port = ssh
filter = sshd
logpath = /var/log/auth.log
maxretry = 3
EOF
        systemctl restart fail2ban
        log_success "fail2ban configured with SSH jail"
    else
        log_info "fail2ban already configured"
    fi
    
    log_success "Phase 2 complete: Firewall configured"
else
    log_info "Skipping firewall configuration (--skip-firewall)"
fi

# =============================================================================
# PHASE 3: SSH HARDENING (OPTIONAL)
# =============================================================================

if [ "$HARDEN_SSH" = true ]; then
    log_step "Phase 3: SSH Hardening"
    
    log_warn "SSH hardening enabled - ensure you have key-based access!"
    
    SSHD_CONFIG="/etc/ssh/sshd_config"
    backup_file "$SSHD_CONFIG"
    
    # Only modify if not already set
    if ! grep -q "^PermitRootLogin no" "$SSHD_CONFIG"; then
        sed -i 's/^#*PermitRootLogin.*/PermitRootLogin no/' "$SSHD_CONFIG"
        log_info "Disabled root login"
    fi
    
    if ! grep -q "^PasswordAuthentication no" "$SSHD_CONFIG"; then
        sed -i 's/^#*PasswordAuthentication.*/PasswordAuthentication no/' "$SSHD_CONFIG"
        log_info "Disabled password authentication"
    fi
    
    # Validate config before restart
    if sshd -t; then
        systemctl restart sshd
        log_success "SSH hardened and service restarted"
    else
        log_error "SSH config validation failed, restoring backup"
        mv "${SSHD_CONFIG}.bak."* "$SSHD_CONFIG" 2>/dev/null || true
    fi
else
    log_info "Skipping SSH hardening (use --ssh-harden to enable)"
fi

# =============================================================================
# PHASE 4: DOCKER INSTALLATION
# =============================================================================

log_step "Phase 4: Docker Installation"

if command_exists docker; then
    log_info "Docker already installed: $(docker --version)"
else
    log_info "Installing Docker..."
    
    # Remove old versions if any
    apt-get remove -y docker docker-engine docker.io containerd runc 2>/dev/null || true
    
    # Add Docker's official GPG key
    if [ ! -f /etc/apt/keyrings/docker.gpg ]; then
        install -m 0755 -d /etc/apt/keyrings
        curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
        chmod a+r /etc/apt/keyrings/docker.gpg
    fi
    
    # Add Docker repository
    if [ ! -f /etc/apt/sources.list.d/docker.list ]; then
        echo \
          "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
          $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
          tee /etc/apt/sources.list.d/docker.list > /dev/null
        apt-get update -qq
    fi
    
    # Install Docker packages
    apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
    
    log_success "Docker installed: $(docker --version)"
fi

# Add user to docker group
if [ -n "$INSTALL_USER" ] && [ "$INSTALL_USER" != "root" ]; then
    if ! groups "$INSTALL_USER" 2>/dev/null | grep -q docker; then
        usermod -aG docker "$INSTALL_USER"
        log_success "Added $INSTALL_USER to docker group (re-login required)"
    else
        log_info "$INSTALL_USER already in docker group"
    fi
fi

# Ensure Docker is running
systemctl enable docker >/dev/null 2>&1
systemctl start docker

log_success "Phase 4 complete: Docker ready"

# =============================================================================
# PHASE 5: NVIDIA DRIVER INSTALLATION
# =============================================================================

if [ "$INSTALL_NVIDIA" = true ]; then
    log_step "Phase 5: NVIDIA Driver Installation"
    
    # Check if NVIDIA GPU exists
    if ! lspci | grep -qi nvidia; then
        log_warn "No NVIDIA GPU detected, skipping driver installation"
        INSTALL_NVIDIA=false
    else
        # Check if driver already working
        if command_exists nvidia-smi && nvidia-smi &>/dev/null; then
            CURRENT_DRIVER=$(nvidia-smi --query-gpu=driver_version --format=csv,noheader | head -n1)
            log_info "NVIDIA driver already installed: $CURRENT_DRIVER"
            
            # Check if version meets requirement
            CURRENT_MAJOR=$(echo "$CURRENT_DRIVER" | cut -d. -f1)
            if [ "$CURRENT_MAJOR" -ge "$NVIDIA_DRIVER_VERSION" ]; then
                log_success "Driver version $CURRENT_DRIVER meets requirement (>= $NVIDIA_DRIVER_VERSION)"
            else
                log_warn "Driver version $CURRENT_DRIVER is below requirement ($NVIDIA_DRIVER_VERSION)"
            fi
        else
            log_info "Installing NVIDIA driver $NVIDIA_DRIVER_VERSION..."
            
            # Add NVIDIA repository
            if [ ! -f /etc/apt/sources.list.d/cuda-ubuntu2204-x86_64.list ]; then
                # Add NVIDIA CUDA keyring
                KEYRING_PKG="cuda-keyring_1.1-1_all.deb"
                if [ ! -f "/tmp/$KEYRING_PKG" ]; then
                    wget -q -O "/tmp/$KEYRING_PKG" "https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2204/x86_64/$KEYRING_PKG"
                fi
                dpkg -i "/tmp/$KEYRING_PKG" >/dev/null 2>&1
                apt-get update -qq
            fi
            
            # Install driver
            apt-get install -y "nvidia-driver-$NVIDIA_DRIVER_VERSION"
            
            log_warn "NVIDIA driver installed - REBOOT REQUIRED for driver to activate"
            log_info "Run 'nvidia-smi' after reboot to verify"
        fi
    fi
    
    log_success "Phase 5 complete: NVIDIA driver configured"
else
    log_info "Skipping NVIDIA driver installation (--skip-nvidia)"
fi

# =============================================================================
# PHASE 6: NVIDIA CONTAINER TOOLKIT
# =============================================================================

if [ "$INSTALL_NVIDIA" = true ] && lspci | grep -qi nvidia; then
    log_step "Phase 6: NVIDIA Container Toolkit"
    
    if is_package_installed nvidia-container-toolkit; then
        log_info "NVIDIA Container Toolkit already installed"
    else
        log_info "Installing NVIDIA Container Toolkit..."
        
        # Add NVIDIA Container Toolkit repository
        if [ ! -f /etc/apt/sources.list.d/nvidia-container-toolkit.list ]; then
            curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey | \
                gpg --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg
            
            curl -s -L https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list | \
                sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' | \
                tee /etc/apt/sources.list.d/nvidia-container-toolkit.list > /dev/null
            
            apt-get update -qq
        fi
        
        apt-get install -y nvidia-container-toolkit
        log_success "NVIDIA Container Toolkit installed"
    fi
    
    # Configure Docker daemon for NVIDIA runtime
    log_info "Configuring Docker daemon for NVIDIA runtime..."
    
    DAEMON_JSON="/etc/docker/daemon.json"
    DOCKER_CONFIG='{
  "default-runtime": "nvidia",
  "runtimes": {
    "nvidia": {
      "path": "nvidia-container-runtime",
      "runtimeArgs": []
    }
  },
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "50m",
    "max-file": "3"
  }
}'
    
    if [ -f "$DAEMON_JSON" ]; then
        backup_file "$DAEMON_JSON"
        
        # Merge configuration
        if command_exists jq; then
            EXISTING=$(cat "$DAEMON_JSON")
            echo "$EXISTING" | jq ". + $DOCKER_CONFIG" > "$DAEMON_JSON"
        else
            # Simple overwrite if no jq (safer than broken merge)
            echo "$DOCKER_CONFIG" > "$DAEMON_JSON"
        fi
    else
        echo "$DOCKER_CONFIG" > "$DAEMON_JSON"
    fi
    
    # Configure nvidia-container-toolkit
    nvidia-ctk runtime configure --runtime=docker >/dev/null 2>&1 || true
    
    # Restart Docker to apply changes
    systemctl restart docker
    
    log_success "Phase 6 complete: NVIDIA Container Toolkit configured"
fi

# =============================================================================
# PHASE 7: REPOSITORY SETUP
# =============================================================================

log_step "Phase 7: Repository Setup"

if [ -d "$REPO_PATH" ]; then
    log_info "Repository already exists at $REPO_PATH"
    
    # Check if it's a git repo
    if [ -d "$REPO_PATH/.git" ]; then
        log_info "Pulling latest changes..."
        cd "$REPO_PATH"
        git pull --ff-only 2>/dev/null || log_warn "Could not pull (may have local changes)"
    fi
else
    log_info "Cloning repository to $REPO_PATH..."
    
    # Create parent directory
    mkdir -p "$(dirname "$REPO_PATH")"
    
    # Clone with depth 1 for faster initial clone
    if git clone --depth 1 "$REPO_URL" "$REPO_PATH" 2>/dev/null; then
        log_success "Repository cloned successfully"
    else
        log_warn "Could not clone repository (URL may be incorrect or private)"
        log_info "Creating directory structure manually..."
        mkdir -p "$REPO_PATH"/{infra,services,models,scripts,data,docs}
    fi
fi

# Change ownership to install user
if [ -n "$INSTALL_USER" ] && [ "$INSTALL_USER" != "root" ]; then
    chown -R "$INSTALL_USER:$INSTALL_USER" "$REPO_PATH"
fi

log_success "Phase 7 complete: Repository ready at $REPO_PATH"

# =============================================================================
# PHASE 8: ENVIRONMENT SETUP
# =============================================================================

log_step "Phase 8: Environment Setup"

ENV_EXAMPLE="$REPO_PATH/infra/env.example"
ENV_FILE="$REPO_PATH/.env"

if [ -f "$ENV_FILE" ]; then
    log_info ".env file already exists, skipping copy"
    log_warn "Review $ENV_FILE and update values as needed"
else
    if [ -f "$ENV_EXAMPLE" ]; then
        cp "$ENV_EXAMPLE" "$ENV_FILE"
        
        # Set ownership
        if [ -n "$INSTALL_USER" ] && [ "$INSTALL_USER" != "root" ]; then
            chown "$INSTALL_USER:$INSTALL_USER" "$ENV_FILE"
        fi
        
        log_success "Created .env from .env.example"
        log_warn "IMPORTANT: Edit $ENV_FILE with your configuration!"
    else
        log_info "No .env.example found, creating minimal .env..."
        
        cat > "$ENV_FILE" << EOF
# Basketball Analytics Environment Configuration
# Generated by bootstrap.sh on $(date -Iseconds)

# Application
APP_ENV=development
LOG_LEVEL=INFO
LOG_FORMAT=json

# Database (TimescaleDB/PostgreSQL)
POSTGRES_HOST=localhost
POSTGRES_PORT=5432
POSTGRES_DB=basketball_analytics
POSTGRES_USER=analytics
POSTGRES_PASSWORD=CHANGE_ME_$(openssl rand -hex 8)

# Redis
REDIS_HOST=localhost
REDIS_PORT=6379
REDIS_PASSWORD=

# Storage paths
STORAGE_ROOT=/app/data
DATA_DIR=$REPO_PATH/data

# GPU Settings
CUDA_VISIBLE_DEVICES=0
TRT_ENGINE_CACHE=$REPO_PATH/data/models/engines

# API Settings
API_HOST=0.0.0.0
API_PORT=8000
EOF
        
        # Set ownership
        if [ -n "$INSTALL_USER" ] && [ "$INSTALL_USER" != "root" ]; then
            chown "$INSTALL_USER:$INSTALL_USER" "$ENV_FILE"
        fi
        
        log_warn "Created minimal .env - EDIT BEFORE USE!"
    fi
fi

# Create data directories
log_info "Creating data directories..."
DATA_DIRS=(
    "$REPO_PATH/data/postgres"
    "$REPO_PATH/data/redis"
    "$REPO_PATH/data/matches"
    "$REPO_PATH/data/models"
    "$REPO_PATH/data/models/engines"
    "$REPO_PATH/data/backups"
)

for dir in "${DATA_DIRS[@]}"; do
    mkdir -p "$dir"
done

# Set ownership
if [ -n "$INSTALL_USER" ] && [ "$INSTALL_USER" != "root" ]; then
    chown -R "$INSTALL_USER:$INSTALL_USER" "$REPO_PATH/data"
fi

log_success "Phase 8 complete: Environment configured"

# =============================================================================
# VERIFICATION
# =============================================================================

log_step "Verification"

echo ""
echo "System Information:"
echo "==================="
echo "OS: $(lsb_release -ds)"
echo "Kernel: $(uname -r)"
echo ""

echo "Docker:"
echo "-------"
if docker --version; then
    docker compose version 2>/dev/null || echo "Docker Compose: Not installed"
else
    echo "Docker: NOT INSTALLED"
fi
echo ""

if [ "$INSTALL_NVIDIA" = true ] && lspci | grep -qi nvidia; then
    echo "NVIDIA:"
    echo "-------"
    if command_exists nvidia-smi && nvidia-smi &>/dev/null; then
        nvidia-smi --query-gpu=name,driver_version,memory.total --format=csv
        
        echo ""
        echo "GPU Container Test:"
        echo "-------------------"
        if docker run --rm --gpus all nvidia/cuda:12.0.0-base-ubuntu22.04 nvidia-smi &>/dev/null; then
            log_success "GPU accessible inside Docker container!"
        else
            log_warn "GPU not accessible in Docker (may need reboot)"
        fi
    else
        log_warn "nvidia-smi not working - REBOOT MAY BE REQUIRED"
    fi
    echo ""
fi

echo "Repository: $REPO_PATH"
echo "Environment: $ENV_FILE"
echo ""

# =============================================================================
# SUMMARY
# =============================================================================

log_step "Bootstrap Complete!"

echo "Summary:"
echo "========"
echo "✓ OS packages updated and installed"
[ "$CONFIGURE_FIREWALL" = true ] && echo "✓ Firewall configured (UFW + fail2ban)"
echo "✓ Docker installed and configured"
[ "$INSTALL_NVIDIA" = true ] && echo "✓ NVIDIA driver and Container Toolkit configured"
echo "✓ Repository ready at $REPO_PATH"
echo "✓ Environment file at $ENV_FILE"
echo ""

if command_exists nvidia-smi && ! nvidia-smi &>/dev/null; then
    echo -e "${YELLOW}⚠ IMPORTANT: Reboot required for NVIDIA driver${NC}"
    echo "  Run: sudo reboot"
    echo ""
fi

if [ -n "$INSTALL_USER" ] && [ "$INSTALL_USER" != "root" ]; then
    if ! groups "$INSTALL_USER" 2>/dev/null | grep -q docker; then
        echo -e "${YELLOW}⚠ NOTE: Re-login required for docker group membership${NC}"
        echo "  Run: newgrp docker (or logout/login)"
        echo ""
    fi
fi

echo "Next steps:"
echo "1. Edit $ENV_FILE with your configuration"
echo "2. cd $REPO_PATH"
echo "3. docker compose -f infra/docker-compose.dev.yml up -d"
echo ""

log_success "Bootstrap script finished successfully!"

