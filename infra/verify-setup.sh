#!/usr/bin/env bash
#
# verify-setup.sh - Verify bootstrap installation was successful
#
# Usage: ./verify-setup.sh
#
# This script checks all components installed by bootstrap.sh
#

set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

PASS=0
FAIL=0
WARN=0

check_pass() {
    echo -e "${GREEN}[✓]${NC} $1"
    ((PASS++))
}

check_fail() {
    echo -e "${RED}[✗]${NC} $1"
    ((FAIL++))
}

check_warn() {
    echo -e "${YELLOW}[!]${NC} $1"
    ((WARN++))
}

echo "=========================================="
echo "Basketball Analytics Setup Verification"
echo "=========================================="
echo ""

# OS Check
echo "--- Operating System ---"
if [ -f /etc/os-release ]; then
    . /etc/os-release
    if [ "$ID" = "ubuntu" ] && [[ "$VERSION_ID" == "22.04"* ]]; then
        check_pass "Ubuntu 22.04 detected"
    else
        check_warn "Expected Ubuntu 22.04, found: $ID $VERSION_ID"
    fi
else
    check_fail "Could not determine OS version"
fi

# Base packages
echo ""
echo "--- Base Packages ---"
for pkg in git curl jq htop; do
    if command -v "$pkg" &>/dev/null; then
        check_pass "$pkg installed"
    else
        check_fail "$pkg not found"
    fi
done

# Docker
echo ""
echo "--- Docker ---"
if command -v docker &>/dev/null; then
    check_pass "Docker installed: $(docker --version | head -1)"
    
    if docker compose version &>/dev/null; then
        check_pass "Docker Compose plugin: $(docker compose version | head -1)"
    else
        check_fail "Docker Compose plugin not found"
    fi
    
    if docker info &>/dev/null; then
        check_pass "Docker daemon running"
    else
        check_fail "Docker daemon not running"
    fi
    
    # Check user in docker group
    if groups | grep -q docker; then
        check_pass "Current user in docker group"
    else
        check_warn "Current user not in docker group (may need re-login)"
    fi
else
    check_fail "Docker not installed"
fi

# NVIDIA
echo ""
echo "--- NVIDIA GPU ---"
if lspci | grep -qi nvidia; then
    check_pass "NVIDIA GPU detected"
    
    if command -v nvidia-smi &>/dev/null; then
        if nvidia-smi &>/dev/null; then
            DRIVER_VER=$(nvidia-smi --query-gpu=driver_version --format=csv,noheader | head -1)
            check_pass "NVIDIA driver: $DRIVER_VER"
            
            GPU_NAME=$(nvidia-smi --query-gpu=name --format=csv,noheader | head -1)
            GPU_MEM=$(nvidia-smi --query-gpu=memory.total --format=csv,noheader | head -1)
            check_pass "GPU: $GPU_NAME ($GPU_MEM)"
        else
            check_fail "nvidia-smi fails - reboot may be required"
        fi
    else
        check_fail "nvidia-smi not found"
    fi
    
    if dpkg -l nvidia-container-toolkit &>/dev/null; then
        check_pass "NVIDIA Container Toolkit installed"
    else
        check_fail "NVIDIA Container Toolkit not installed"
    fi
    
    # Test GPU in Docker
    if command -v docker &>/dev/null && docker info &>/dev/null; then
        echo ""
        echo "--- GPU in Docker ---"
        if timeout 30 docker run --rm --gpus all nvidia/cuda:12.0.0-base-ubuntu22.04 nvidia-smi &>/dev/null; then
            check_pass "GPU accessible inside Docker container"
        else
            check_fail "GPU not accessible in Docker"
        fi
    fi
else
    check_warn "No NVIDIA GPU detected (CPU-only mode)"
fi

# Firewall
echo ""
echo "--- Security ---"
if command -v ufw &>/dev/null; then
    if ufw status | grep -q "Status: active"; then
        check_pass "UFW firewall active"
    else
        check_warn "UFW installed but not active"
    fi
else
    check_warn "UFW not installed"
fi

if systemctl is-active fail2ban &>/dev/null; then
    check_pass "fail2ban running"
else
    check_warn "fail2ban not running"
fi

# Repository
echo ""
echo "--- Repository ---"
REPO_PATH="${REPO_PATH:-/opt/basketball-analytics}"
if [ -d "$REPO_PATH" ]; then
    check_pass "Repository exists at $REPO_PATH"
    
    if [ -d "$REPO_PATH/.git" ]; then
        check_pass "Git repository initialized"
    else
        check_warn "Not a git repository"
    fi
    
    if [ -f "$REPO_PATH/.env" ]; then
        check_pass ".env file exists"
    else
        check_warn ".env file missing - copy from infra/env.example"
    fi
else
    check_fail "Repository not found at $REPO_PATH"
fi

# Data directories
echo ""
echo "--- Data Directories ---"
for dir in postgres redis matches models backups; do
    if [ -d "$REPO_PATH/data/$dir" ]; then
        check_pass "data/$dir exists"
    else
        check_warn "data/$dir missing"
    fi
done

# Summary
echo ""
echo "=========================================="
echo "Summary"
echo "=========================================="
echo -e "${GREEN}Passed:${NC} $PASS"
echo -e "${YELLOW}Warnings:${NC} $WARN"
echo -e "${RED}Failed:${NC} $FAIL"
echo ""

if [ $FAIL -eq 0 ]; then
    if [ $WARN -eq 0 ]; then
        echo -e "${GREEN}All checks passed! System ready.${NC}"
    else
        echo -e "${YELLOW}System mostly ready, review warnings above.${NC}"
    fi
    exit 0
else
    echo -e "${RED}Setup incomplete. Review failures above.${NC}"
    exit 1
fi

