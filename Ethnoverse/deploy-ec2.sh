#!/bin/bash

# Exit on any error
set -e

echo "=========================================="
echo "Ethnoverse EC2 Deployment Script"
echo "=========================================="
echo ""
echo "!!! IMPORTANT: EC2 INSTANCE REQUIREMENTS !!!"
echo "To keep costs minimal while ensuring the application runs:"
echo "- Minimum Instance Type: t3.medium (4 vCPUs, 4GB RAM)"
echo "- Recommended Instance Type: t3.large (2 vCPUs, 8GB RAM)"
echo "- Storage: At least 20GB of EBS storage (gp3 recommended)"
echo "- OS: Ubuntu Server 22.04 LTS or 24.04 LTS"
echo "------------------------------------------"
echo "WARNING: Using a t2.micro or t3.micro (1GB RAM) will likely cause"
echo "the system to crash or freeze due to Neo4j and AI agents."
echo "=========================================="
echo ""
echo "Starting deployment in 5 seconds... (Press Ctrl+C to cancel)"
sleep 5

echo "[1/6] Updating system packages..."
sudo apt-get update -y
sudo apt-get upgrade -y

echo "[2/6] Creating 2GB Swap File (Crucial for t3.small)..."
if [ ! -f /swapfile ]; then
    sudo fallocate -l 2G /swapfile
    sudo chmod 600 /swapfile
    sudo mkswap /swapfile
    sudo swapon /swapfile
    echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
    echo "Swap file created successfully."
else
    echo "Swap file already exists."
fi

echo "[3/6] Installing Docker and Docker Compose..."
# Remove old versions if they exist
sudo apt-get remove -y docker docker-engine docker.io containerd runc || true

# Install prerequisites
sudo apt-get install -y \
    ca-certificates \
    curl \
    gnupg \
    lsb-release

# Add Docker's official GPG key
sudo mkdir -p /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg --yes

# Set up the repository
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
  $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

# Install Docker Engine and Compose plugin
sudo apt-get update -y
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

echo "[4/6] Starting and enabling Docker service..."
sudo systemctl enable docker
sudo systemctl start docker

# Add the current user to the docker group so you don't need sudo to run docker
if ! groups $USER | grep -q '\bdocker\b'; then
    sudo usermod -aG docker $USER
    echo "Added user $USER to the docker group."
    echo "NOTE: You may need to log out and log back in for group changes to take effect."
fi

echo "[5/5] Deploying Ethnoverse with Docker Compose..."
cd backend

# Ensure environment files exist before deploying
echo "Checking for .env files..."
if [ ! -f .env ]; then
    echo "WARNING: backend/.env is missing. Ensure you create it with necessary credentials."
fi

# Bring up the containers
echo "Building and starting containers in detached mode..."
sudo docker compose -f docker-compose.prod.yml up -d --build

echo "=========================================="
echo "Deployment Complete!"
echo "Check container status with: sudo docker compose -f backend/docker-compose.prod.yml ps"
echo "Check logs with: sudo docker compose -f backend/docker-compose.prod.yml logs -f"
echo ""
echo "IMPORTANT COST ADVICE:"
echo "- You mentioned keeping EC2 costs minimal."
echo "- However, Neo4j, Redis, ChromaDB, and multiple AI/transcription services consume significant memory."
echo "- A t3.micro (1GB RAM) will likely crash or freeze during build or runtime."
echo "- Consider a t3.medium (4GB RAM) or t3.large (8GB RAM) for stability."
echo "- Ensure your EC2 Security Group allows inbound traffic on port 80 (HTTP)."
echo "=========================================="
