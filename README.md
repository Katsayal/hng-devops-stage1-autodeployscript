# Automated Deployment Bash Script

### 🚀 Overview

This is an **automated deployment script** for Dockerized applications. The script automates the entire process of setting up a remote server, cloning a Git repository, deploying the Dockerized application, configuring Nginx as a reverse proxy, and validating the deployment.

The script is designed for DevOps automation, and it supports:

* **Docker and Docker Compose** installation
* **SSH connection** to remote servers
* **Nginx configuration** for reverse proxying
* **SSL certificates** generation (optional, self-signed or using Certbot)

### 📝 Features

* Collects parameters for repository URL, SSH credentials, Docker configurations, etc.
* Supports both **Dockerfile** and **docker-compose.yml** for deployment.
* **Logs** all actions to a timestamped log file for debugging and audit.
* **Nginx** reverse proxy configuration with optional SSL certificate generation.
* **Idempotent**: Can safely be re-run without breaking existing setups.
* **Cleanup**: Optionally removes old deployments with `--cleanup` flag.

### 🛠️ Prerequisites

Before running the script, ensure that:

* **Git** is installed on the local machine.
* **Docker** and **Docker Compose** are installed on the remote server (automatically handled by the script).
* **Nginx** is installed and running on the remote server (automatically handled by the script).
* You have **SSH access** to the remote server.

### 🚀 How to Use

1. **Clone this repository** to your local machine:

   ```bash
   git clone https://github.com/Katsayal/hng-devops-stage1-autodeployscript.git
   cd repository-name
   ```

2. **Make the script executable**:

   ```bash
   chmod +x deploy.sh
   ```

3. **Run the deployment script**:

   ```bash
   ./deploy.sh
   ```

   The script will prompt you for the following inputs:

   * Git Repository URL
   * Personal Access Token (PAT) for authentication
   * Branch name (optional, defaults to `main`)
   * SSH Username
   * SSH Server IP address
   * Path to your SSH private key
   * Internal container port for the application

   The script will:

   * Clone or pull the latest changes from the repository.
   * Set up Docker, Docker Compose, and Nginx on the remote server.
   * Deploy the application using Docker or Docker Compose.
   * Configure Nginx as a reverse proxy for your application.
   * Optionally generate a self-signed SSL certificate.

4. **(Optional) Clean up old deployments**:

   You can pass the `--cleanup` flag to the script to remove old deployments:

   ```bash
   ./deploy.sh --cleanup
   ```

   This will:

   * Stop and remove any running containers.
   * Remove old Nginx configurations.

### 📄 Script Breakdown

1. **Collect User Input**:
   The script prompts the user for necessary information such as Git repository URL, SSH details, and port settings.

2. **Clone or Pull the Repository**:
   It authenticates with the Git repository using the provided Personal Access Token (PAT), clones the repository, or pulls the latest changes from the specified branch.

3. **SSH into the Remote Server**:
   The script establishes an SSH connection to the remote server and installs necessary tools (Docker, Docker Compose, Nginx).

4. **Prepare the Remote Server**:
   Updates the system, installs Docker, Docker Compose, and Nginx, and ensures the server is ready for deployment.

5. **Deploy the Application**:
   Transfers the project files to the remote server, builds and runs the Docker containers using either Dockerfile or docker-compose.yml.

6. **Configure Nginx**:
   Sets up Nginx to reverse proxy traffic from port 80 to the internal port of the Docker container, and optionally configures SSL certificates.

7. **Test Deployment**:
   Verifies that the application is running and accessible via the configured port.

8. **Logging and Error Handling**:
   Logs all actions to a timestamped log file for debugging purposes. The script uses error traps and handles unexpected issues gracefully.

### 🧹 Cleanup (Optional)

To clean up old deployments, including removing containers, volumes, and Nginx configuration, use the `--cleanup` flag when running the script:

```bash
./deploy.sh --cleanup
```

This will:

* Stop and remove any running Docker containers.
* Clean up unused Docker volumes.
* Remove the Nginx site configuration for the previous deployment.

### ⚙️ Logging

The script automatically logs all actions to a timestamped log file in the current directory. Example:

```bash
deploy_20251022_020128.log
```

This log includes both success and error messages for tracking the deployment process.

### 📋 Example Usage

```bash
./deploy.sh
Enter Git Repository URL: https://github.com/your-username/your-repo.git
Enter Personal Access Token (PAT): your_token
Enter Branch Name (default 'main'): main
Enter SSH Username: your_ssh_username
Enter SSH Server IP Address: 192.168.1.1
Enter Path to SSH Private Key: /path/to/your/private_key
Enter Internal Container Port (e.g. 3000): 3000
```

### ⚠️ Troubleshooting

* **SSH connection fails**: Ensure that your SSH key is correctly configured and the remote server's IP and username are correct.
* **Docker or Nginx not installed**: The script installs Docker, Docker Compose, and Nginx automatically, but ensure that the user has proper sudo privileges on the remote server.
* **Nginx reverse proxy configuration fails**: Check the Nginx logs for errors, and verify that there are no conflicts in the server block configuration.