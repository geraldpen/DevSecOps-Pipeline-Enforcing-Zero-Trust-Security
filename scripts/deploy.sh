#!/bin/bash
# ============================================================================
# DEPLOYMENT SCRIPT - ONE-COMMAND INFRASTRUCTURE DEPLOYMENT
# ============================================================================

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

print_header() {
    echo -e "${BLUE}============================================================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}============================================================================${NC}"
}

print_success() { echo -e "${GREEN}✅ $1${NC}"; }
print_warning() { echo -e "${YELLOW}⚠️  $1${NC}"; }
print_error() { echo -e "${RED}❌ $1${NC}"; }
print_info() { echo -e "${BLUE}ℹ️  $1${NC}"; }

# Load configuration
if [ -f .bootstrap-config ]; then
    source .bootstrap-config
    print_success "Loaded bootstrap configuration"
else
    print_error "Bootstrap configuration not found!"
    print_info "Please run: ./bootstrap/bootstrap.sh first"
    exit 1
fi

# ============================================================================
# CHECK PREREQUISITES
# ============================================================================

check_prerequisites() {
    print_header "CHECKING PREREQUISITES"
    
    # Check Terraform
    if ! command -v terraform &> /dev/null; then
        print_error "Terraform not found. Installing..."
        
        # Auto-install Terraform
        TERRAFORM_VERSION="1.6.6"
        if [[ "$OSTYPE" == "darwin"* ]]; then
            brew tap hashicorp/tap
            brew install hashicorp/tap/terraform
        elif [[ "$OSTYPE" == "linux-gnu"* ]]; then
            wget https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_amd64.zip
            unzip terraform_${TERRAFORM_VERSION}_linux_amd64.zip
            sudo mv terraform /usr/local/bin/
            rm terraform_${TERRAFORM_VERSION}_linux_amd64.zip
        fi
        
        print_success "Terraform installed"
    else
        print_success "Terraform found: $(terraform version -json | jq -r '.terraform_version')"
    fi
    
    # Check AWS credentials
    if ! aws sts get-caller-identity &> /dev/null; then
        print_error "AWS credentials not configured"
        exit 1
    fi
    
    print_success "AWS credentials valid"
    echo ""
}

# ============================================================================
# TERRAFORM INIT
# ============================================================================

terraform_init() {
    print_header "INITIALIZING TERRAFORM"
    
    cd terraform
    
    print_info "Running terraform init..."
    terraform init -upgrade
    
    print_success "Terraform initialized"
    echo ""
    
    cd ..
}

# ============================================================================
# TERRAFORM PLAN
# ============================================================================

terraform_plan() {
    print_header "PLANNING INFRASTRUCTURE CHANGES"
    
    cd terraform
    
    print_info "Running terraform plan..."
    terraform plan -out=tfplan
    
    print_success "Plan created successfully"
    echo ""
    
    # Show summary
    print_info "Review the plan above. This will create:"
    terraform show -json tfplan | jq -r '.resource_changes[] | select(.change.actions[] | contains("create")) | .type' | sort | uniq -c
    
    echo ""
    cd ..
}

# ============================================================================
# TERRAFORM APPLY
# ============================================================================

terraform_apply() {
    print_header "DEPLOYING INFRASTRUCTURE"
    
    cd terraform
    
    # Ask for confirmation
    echo ""
    read -p "Do you want to apply these changes? (yes/no): " confirmation
    if [[ ! "$confirmation" =~ ^[Yy][Ee][Ss]$ ]]; then
        print_warning "Deployment cancelled"
        cd ..
        exit 0
    fi
    
    print_info "Applying terraform plan..."
    terraform apply tfplan
    
    print_success "Infrastructure deployed successfully!"
    echo ""
    
    # Save outputs
    terraform output -json > ../terraform-outputs.json
    
    cd ..
}

# ============================================================================
# DISPLAY OUTPUTS
# ============================================================================

display_outputs() {
    print_header "DEPLOYMENT COMPLETE! 🎉"
    
    if [ -f terraform-outputs.json ]; then
        echo -e "${GREEN}"
        echo "📋 INFRASTRUCTURE OUTPUTS:"
        echo ""
        
        # Extract and display key outputs
        if command -v jq &> /dev/null; then
            VPC_ID=$(jq -r '.vpc_id.value // "N/A"' terraform-outputs.json)
            DB_ENDPOINT=$(jq -r '.database_endpoint.value // "N/A"' terraform-outputs.json)
            
            echo "   • VPC ID: $VPC_ID"
            echo "   • Database Endpoint: $DB_ENDPOINT"
            echo ""
        fi
        
        echo "📝 Full outputs saved to: terraform-outputs.json"
        echo ""
        echo "🚀 NEXT STEPS:"
        echo "   1. Build Docker image: ./scripts/build-and-push.sh"
        echo "   2. Setup CodePipeline in AWS Console"
        echo "   3. Push code to GitHub to trigger pipeline"
        echo ""
        echo -e "${NC}"
    fi
}

# ============================================================================
# MAIN
# ============================================================================

main() {
    clear
    print_header "DevSecOps Infrastructure Deployment"
    echo ""
    
    check_prerequisites
    terraform_init
    terraform_plan
    terraform_apply
    display_outputs
}

main "$@"
