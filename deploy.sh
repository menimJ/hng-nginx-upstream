#!/bin/bash
set -e

echo "🚀 Starting Docker + Compose installation on Linode..."

# --- Update system ---
apt update -y && apt upgrade -y

# --- Install dependencies ---
apt install -y ca-certificates curl gnupg lsb-release

# --- Add Docker’s official GPG key ---
mkdir -p /etc/apt/keyrings
if [ ! -f /etc/apt/keyrings/docker.gpg ]; then
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
fi

# --- Set up Docker repository ---
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
  https://download.docker.com/linux/ubuntu \
  $(lsb_release -cs) stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null

# --- Install Docker Engine & Compose plugin ---
apt update -y
apt install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin

# --- Enable and start Docker ---
systemctl enable docker
systemctl start docker

# --- Add current user to Docker group (optional for non-root) ---
if [ "$SUDO_USER" ]; then
  usermod -aG docker $SUDO_USER
  echo "✅ Added user '$SUDO_USER' to docker group. Log out and back in for it to take effect."
fi

# --- Test Docker installation ---
docker --version
docker compose version

echo "✅ Docker and Docker Compose installed successfully!"
echo "💡 Next steps:"
echo "1️⃣ Upload your project: scp -r -i ~/.ssh/<your-key>.pem . root@<your-linode-ip>:/root/bluegreen"
echo "2️⃣ Run: cd /root/bluegreen && docker compose up -d --build"
echo "3️⃣ Access your app at: http://<your-linode-ip>:8080"
