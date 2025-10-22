#!/bin/bash 

# Timestamped log file
LOG_FILE="deploy_$(date +%Y%m%d_%H%M%S).log"
exec > >(tee -a "$LOG_FILE") 2>&1  # Log everything to file and screen

# Handle unexpected errors
trap 'echo "[ERROR] ❌ Unexpected error occurred at line $LINENO."; exit 1' ERR

echo "===== 🚀 DevOps Automated Deployment Script ====="

# Collect parameters from user input
read -p "Enter Git Repository URL: " REPO_URL
read -p "Enter Personal Access Token (PAT): " PAT
read -p "Enter Branch Name (default 'main'): " BRANCH
BRANCH=${BRANCH:-main}

read -p "Enter SSH Username: " SSH_USER
read -p "Enter SSH Server IP Address: " SERVER_IP
read -p "Enter Path to SSH Private Key (e.g. /home/youruser/.ssh/id_rsa): " SSH_KEY_PATH
read -p "Enter Internal Container Port (e.g. 3000): " APP_PORT

if [[ -z "$REPO_URL" || -z "$SSH_USER" || -z "$SERVER_IP" || -z "$SSH_KEY_PATH" || -z "$APP_PORT" ]]; then
  echo "[ERROR] ❌ All fields are required. Exiting."
  exit 1
fi

echo "[INFO] ✅ All input parameters collected successfully!"

# Extract repo name
REPO_NAME=$(basename "$REPO_URL" .git)
AUTH_REPO_URL=$(echo "$REPO_URL" | sed "s#https://#https://$PAT@#")

# Clone or pull repo
if [ -d "$REPO_NAME" ]; then
    echo "[INFO] 📁 Repo exists. Pulling latest changes..."
    cd "$REPO_NAME"
    git checkout "$BRANCH" || { echo "[ERROR] ❌ Branch '$BRANCH' not found."; exit 1; }
    git pull origin "$BRANCH" || { echo "[ERROR] ❌ Git pull failed."; exit 1; }
else
    echo "[INFO] 🔄 Cloning repository..."
    git clone --branch "$BRANCH" "$AUTH_REPO_URL" || { echo "[ERROR] ❌ Git clone failed."; exit 1; }
    cd "$REPO_NAME"
fi

echo "[INFO] ✅ Repository on branch '$BRANCH' is ready."

# Check for Dockerfile/docker-compose
if [[ -f "Dockerfile" ]]; then
    echo "[INFO] ✅ Dockerfile found."
elif [[ -f "docker-compose.yml" || -f "docker-compose.yaml" ]]; then
    echo "[INFO] ✅ docker-compose file found."
else
    echo "[ERROR] ❌ No Dockerfile or docker-compose.yml found in repo."
    exit 1
fi

# Test SSH connection with retry mechanism
MAX_RETRIES=5
RETRY_COUNT=0
while ! ssh -o BatchMode=yes -o StrictHostKeyChecking=no -i "$SSH_KEY_PATH" "$SSH_USER@$SERVER_IP" "echo 'SSH OK'" 2>/dev/null; do
    if [ $RETRY_COUNT -ge $MAX_RETRIES ]; then
        echo "[ERROR] ❌ SSH connection failed after $MAX_RETRIES attempts."
        exit 1
    fi
    RETRY_COUNT=$((RETRY_COUNT+1))
    echo "[INFO] Retrying SSH connection ($RETRY_COUNT/$MAX_RETRIES)..."
    sleep 5
done
echo "[INFO] ✅ SSH connection succeeded."

# Prepare remote server
echo "[INFO] 🛠️ Setting up remote environment..."

ssh -o StrictHostKeyChecking=no -i "$SSH_KEY_PATH" "$SSH_USER@$SERVER_IP" << EOF
  set -e
  echo "[REMOTE] Updating packages..."
  sudo apt-get update -y

  echo "[REMOTE] Installing Docker, Docker Compose, and Nginx..."
  sudo apt-get install -y docker.io docker-compose nginx

  echo "[REMOTE] Adding user to docker group..."
  sudo usermod -aG docker $SSH_USER

  echo "[REMOTE] Enabling and starting services..."
  sudo systemctl enable docker
  sudo systemctl start docker || {
    echo "[REMOTE] ❌ Docker failed to start. Check logs with: journalctl -xeu docker"
    exit 1
  }

  sudo systemctl enable nginx
  sudo systemctl start nginx
  
  echo "[REMOTE] 🔍 Versions:"
  docker --version || echo "Docker not found"
  docker-compose --version || echo "Docker Compose not found"
  nginx -v || echo "Nginx not found"
EOF

echo "[INFO] ✅ Remote setup complete."

# Transfer project
SSH_CMD="ssh -o StrictHostKeyChecking=no -i $SSH_KEY_PATH $SSH_USER@$SERVER_IP"
cd .. || { echo "[ERROR] ❌ Failed to go to parent dir."; exit 1; }

echo "[INFO] 🗑️ Removing old project on server..."
$SSH_CMD "rm -rf /home/$SSH_USER/$REPO_NAME" || echo "[WARN] Could not delete old project."

echo "[INFO] 📁 Transferring project to remote server..."
scp -r -i "$SSH_KEY_PATH" "$REPO_NAME" "$SSH_USER@$SERVER_IP:/home/$SSH_USER/" || {
  echo "[ERROR] ❌ File transfer failed."; exit 1;
}
echo "[INFO] ✅ Project transferred."

# Deploy Docker
DEPLOY_CMDS=$(cat << EOF
  set -e
  cd "/home/$SSH_USER/$REPO_NAME"

  echo "[REMOTE] 🚀 Deploying Docker..."

  if [ -f "docker-compose.yml" ] || [ -f "docker-compose.yaml" ]; then
    echo "[REMOTE] Using docker-compose..."
    sudo docker-compose down || true
    sudo docker-compose up -d --build
  elif [ -f "Dockerfile" ]; then
    IMAGE_NAME="${REPO_NAME,,}:latest"
    CONTAINER_NAME="${REPO_NAME,,}"

    echo "[REMOTE] Using Dockerfile..."
    sudo docker build -t \$IMAGE_NAME .
    sudo docker stop \$CONTAINER_NAME || true
    sudo docker rm \$CONTAINER_NAME || true
    sudo docker run -d --name \$CONTAINER_NAME -p 8080:$APP_PORT \$IMAGE_NAME
  else
    echo "[REMOTE] ❌ No valid deployment file found."
    exit 1
  fi

  echo "[REMOTE] ✅ Docker deployed."
EOF
)

echo "[INFO] 🚀 Deploying Docker on server..."
$SSH_CMD "$DEPLOY_CMDS"

# Configure NGINX
NGINX_CONFIG=$(cat << 'EOF'
server {
    listen 80;
    server_name _;

    location / {
        proxy_pass http://localhost:8080;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection upgrade;
        proxy_set_header Host \$host;
        proxy_cache_bypass \$http_upgrade;
    }
}
EOF
)

echo "[INFO] 🌐 Setting up NGINX reverse proxy..."

$SSH_CMD << EOF
  if ! test -f "/etc/nginx/sites-available/$REPO_NAME"; then
    echo "$NGINX_CONFIG" | sudo tee /etc/nginx/sites-available/$REPO_NAME > /dev/null
    sudo ln -sf /etc/nginx/sites-available/$REPO_NAME /etc/nginx/sites-enabled/
  else
    echo "[INFO] Nginx config already exists, skipping creation..."
  fi

  echo "[REMOTE] 🔄 Starting Nginx config..."
  sudo nginx -t && sudo systemctl start nginx || {
    echo "[REMOTE] ❌ Nginx config failed."; exit 1;
  }

  echo "[REMOTE] ✅ Nginx reverse proxy to port $APP_PORT configured."
EOF

# Test if the application is reachable
echo "[INFO] Testing application endpoint..."
curl -s --head http://$SERVER_IP:$APP_PORT | head -n 10 || {
  echo "[ERROR] ❌ App is not reachable."
  exit 1
}
echo "[INFO] ✅ App is reachable."

# SSL Setup (Optional Self-Signed Cert)
echo "[INFO] Generating SSL self-signed certificate..."
sudo mkdir -p /etc/ssl/certs/$REPO_NAME
sudo openssl req -x509 -newkey rsa:4096 -keyout /etc/ssl/certs/$REPO_NAME.key -out /etc/ssl/certs/$REPO_NAME.crt -days 365 -nodes -subj "/CN=$SERVER_IP"

# Optional cleanup flag
if [ "$1" == "--cleanup" ]; then
  echo "[INFO] Cleaning up old deployments..."
  docker stop $CONTAINER_NAME && docker rm $CONTAINER_NAME
  docker volume prune -f
  sudo rm -rf /etc/nginx/sites-enabled/$REPO_NAME
  docker system prune -af
  docker network prune -f
  echo "[INFO] Cleanup complete."
fi

echo "[INFO] ✅ Deployment complete!"
