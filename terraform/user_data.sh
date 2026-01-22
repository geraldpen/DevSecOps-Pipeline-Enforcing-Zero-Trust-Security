#!/bin/bash
# User Data Script for EC2 Application Servers
# This script runs on instance launch

set -e

# Update system packages
yum update -y

# Install Node.js 18
curl -sL https://rpm.nodesource.com/setup_18.x | bash -
yum install -y nodejs

# Install Docker
yum install -y docker
systemctl start docker
systemctl enable docker
usermod -a -G docker ec2-user

# Install CloudWatch Agent
wget https://s3.amazonaws.com/amazoncloudwatch-agent/amazon_linux/amd64/latest/amazon-cloudwatch-agent.rpm
rpm -U ./amazon-cloudwatch-agent.rpm

# Install AWS CLI
yum install -y aws-cli

# Create application directory
mkdir -p /opt/employee-api
cd /opt/employee-api

# Create environment file
cat > /opt/employee-api/.env << 'EOF'
NODE_ENV=production
PORT=3000
DB_HOST=${db_host}
DB_NAME=${db_name}
DB_USER=${db_user}
DB_PASSWORD=${db_password}
AWS_REGION=${aws_region}
EOF

# Pull application from ECR (will be configured in CI/CD pipeline)
# For now, we'll use a placeholder

# Create systemd service for application
cat > /etc/systemd/system/employee-api.service << 'EOF'
[Unit]
Description=Employee Management API
After=network.target

[Service]
Type=simple
User=ec2-user
WorkingDirectory=/opt/employee-api
EnvironmentFile=/opt/employee-api/.env
ExecStart=/usr/bin/node /opt/employee-api/app.js
Restart=always
RestartSec=10
StandardOutput=journal
StandardError=journal
SyslogIdentifier=employee-api

[Install]
WantedBy=multi-user.target
EOF

# Configure CloudWatch Logs
cat > /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json << 'EOF'
{
  "logs": {
    "logs_collected": {
      "files": {
        "collect_list": [
          {
            "file_path": "/var/log/employee-api.log",
            "log_group_name": "/aws/ec2/employee-api",
            "log_stream_name": "{instance_id}"
          }
        ]
      }
    }
  },
  "metrics": {
    "namespace": "EmployeeAPI",
    "metrics_collected": {
      "cpu": {
        "measurement": [
          {"name": "cpu_usage_idle", "rename": "CPU_IDLE", "unit": "Percent"}
        ],
        "totalcpu": false
      },
      "mem": {
        "measurement": [
          {"name": "mem_used_percent", "rename": "MEMORY_USED", "unit": "Percent"}
        ]
      }
    }
  }
}
EOF

# Start CloudWatch Agent
/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a fetch-config \
  -m ec2 \
  -s \
  -c file:/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json

# Enable and start application service
# systemctl enable employee-api
# systemctl start employee-api

echo "✅ User data script completed successfully"
