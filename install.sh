#!/bin/bash
# ------------------------------------------------------------
# WordPress on AWS EC2 (Apache) + MySQL on AWS RDS
# Tested target: Amazon Linux 2023, run as ec2-user
# Usage: chmod +x install.sh && ./install.sh
# ------------------------------------------------------------
set -euo pipefail

WEB_ROOT="/var/www/html"

# ---------- 1. Ask for DB details (nothing hardcoded) ----------
read -rp  "RDS endpoint (e.g. mydb.xxxx.ap-south-1.rds.amazonaws.com): " DB_HOST
read -rp  "DB username: " DB_USER
read -rsp "DB password: " DB_PASS
echo
read -rp  "Database name to create [wordpress]: " DB_NAME
DB_NAME=${DB_NAME:-wordpress}

# Escape characters that would break sed
esc() { printf '%s' "$1" | sed -e 's/[\/&|]/\\&/g'; }

# ---------- 2. Update system ----------
echo ">>> Updating packages..."
sudo dnf update -y

# ---------- 3. Install Apache, PHP and MySQL client ----------
# On AL2023 PHP is versioned (check with: dnf list 'php*')
echo ">>> Installing Apache, PHP and MariaDB client..."
sudo dnf install -y httpd php8.2 php8.2-mysqlnd php8.2-gd php8.2-xml php8.2-mbstring mariadb105

# ---------- 4. Create the WordPress database on RDS ----------
echo ">>> Creating database '${DB_NAME}' on RDS..."
MYSQL_PWD="$DB_PASS" mysql -h "$DB_HOST" -u "$DB_USER" \
  -e "CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\`; SHOW DATABASES;"

# ---------- 5. Download and extract WordPress ----------
echo ">>> Downloading WordPress..."
cd /tmp
wget -q https://wordpress.org/latest.tar.gz
tar -xzf latest.tar.gz
sudo cp -r wordpress/* "$WEB_ROOT"/
rm -rf wordpress latest.tar.gz

# ---------- 6. Configure wp-config.php ----------
echo ">>> Configuring wp-config.php..."
cd "$WEB_ROOT"
sudo cp wp-config-sample.php wp-config.php
sudo sed -i "s|database_name_here|$(esc "$DB_NAME")|" wp-config.php
sudo sed -i "s|username_here|$(esc "$DB_USER")|"      wp-config.php
sudo sed -i "s|password_here|$(esc "$DB_PASS")|"      wp-config.php
sudo sed -i "s|localhost|$(esc "$DB_HOST")|"          wp-config.php

# Allow theme/plugin install from the dashboard
echo "define('FS_METHOD', 'direct');" | sudo tee -a wp-config.php > /dev/null

# ---------- 7. Permissions ----------
sudo chown -R apache:apache "$WEB_ROOT"
sudo find "$WEB_ROOT" -type d -exec chmod 755 {} \;
sudo find "$WEB_ROOT" -type f -exec chmod 644 {} \;

# ---------- 8. Start Apache and enable on boot ----------
sudo systemctl enable httpd
sudo systemctl restart httpd

# ---------- Done ----------
PUBLIC_IP=$(curl -s -H "X-aws-ec2-metadata-token: $(curl -s -X PUT 'http://169.254.169.254/latest/api/token' -H 'X-aws-ec2-metadata-token-ttl-seconds: 60')" http://169.254.169.254/latest/meta-data/public-ipv4 || true)
echo
echo "Done! Open http://${PUBLIC_IP:-<your-ec2-public-ip>} in your browser to finish the WordPress setup."
