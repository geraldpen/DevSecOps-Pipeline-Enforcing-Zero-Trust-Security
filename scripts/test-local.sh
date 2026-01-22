#!/bin/bash
# ============================================================================
# LOCAL TESTING SCRIPT - Test application locally before deployment
# ============================================================================

set -e

# Colors
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

print_header() {
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}"
}

print_success() { echo -e "${GREEN}✅ $1${NC}"; }
print_info() { echo -e "${BLUE}ℹ️  $1${NC}"; }

# ============================================================================
# TEST ENVIRONMENT SETUP
# ============================================================================

print_header "SETTING UP TEST ENVIRONMENT"

# Check if .env exists
if [ ! -f .env ]; then
    print_info "Creating .env from template..."
    cp .env.template .env
    
    # Generate random values
    JWT_SECRET=$(openssl rand -base64 32)
    DB_PASSWORD=$(openssl rand -base64 16)
    
    # Update .env with generated values
    sed -i.bak "s/REPLACE_WITH_SECURE_PASSWORD_FROM_AWS_SECRETS_MANAGER/$DB_PASSWORD/" .env
    sed -i.bak "s/REPLACE_WITH_SECURE_RANDOM_STRING_FROM_AWS_SECRETS_MANAGER/$JWT_SECRET/" .env
    
    rm .env.bak
    
    print_success ".env file created"
else
    print_success ".env file exists"
fi

# ============================================================================
# INSTALL DEPENDENCIES
# ============================================================================

print_header "INSTALLING DEPENDENCIES"

print_info "Installing Node.js packages..."
npm install

print_success "Dependencies installed"
echo ""

# ============================================================================
# START POSTGRES (DOCKER)
# ============================================================================

print_header "STARTING POSTGRESQL DATABASE"

print_info "Checking if PostgreSQL container is running..."

if docker ps | grep -q postgres-test; then
    print_success "PostgreSQL already running"
else
    print_info "Starting PostgreSQL container..."
    
    docker run -d \
        --name postgres-test \
        -e POSTGRES_DB=employeedb \
        -e POSTGRES_USER=dbadmin \
        -e POSTGRES_PASSWORD=testpassword123 \
        -p 5432:5432 \
        postgres:15-alpine
    
    print_success "PostgreSQL started"
    print_info "Waiting for database to be ready..."
    sleep 5
fi

# Update .env for local testing
cat > .env << EOF
NODE_ENV=development
PORT=3000
DB_HOST=localhost
DB_PORT=5432
DB_NAME=employeedb
DB_USER=dbadmin
DB_PASSWORD=testpassword123
JWT_SECRET=$(openssl rand -base64 32)
AWS_REGION=us-east-1
EOF

print_success "Environment configured for local testing"
echo ""

# ============================================================================
# RUN TESTS
# ============================================================================

print_header "RUNNING APPLICATION"

print_info "Starting Node.js application..."
print_info "API will be available at: http://localhost:3000"
print_info ""
print_info "Press Ctrl+C to stop"
print_info ""

npm start
