#!/bin/bash
# ============================================================================
# BOOTSTRAP SCRIPT - ZERO TOUCH AUTOMATION
# Creates all AWS resources needed for DevSecOps pipeline
# ============================================================================

set -e  # Exit on any error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
PROJECT_NAME="employee-api-devsecops"
AWS_REGION="${AWS_REGION:-us-east-1}"
TIMESTAMP=$(date +%s)
BUCKET_NAME="${PROJECT_NAME}-tfstate-${TIMESTAMP}"
DYNAMODB_TABLE="${PROJECT_NAME}-tfstate-lock"
ECR_REPO_NAME="employee-api"

# ============================================================================
# HELPER FUNCTIONS
# ============================================================================

print_header() {
    echo -e "${BLUE}"
    echo "============================================================================"
    echo "$1"
    echo "============================================================================"
    echo -e "${NC}"
}

print_success() {
    echo -e "${GREEN}✅ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

print_error() {
    echo -e "${RED}❌ $1${NC}"
}

print_info() {
    echo -e "${BLUE}ℹ️  $1${NC}"
}

spinner() {
    local pid=$1
    local delay=0.1
    local spinstr='|/-\'
    while [ "$(ps a | awk '{print $1}' | grep $pid)" ]; do
        local temp=${spinstr#?}
        printf " [%c]  " "$spinstr"
        local spinstr=$temp${spinstr%"$temp"}
        sleep $delay
        printf "\b\b\b\b\b\b"
    done
    printf "    \b\b\b\b"
}

# ============================================================================
# PRE-FLIGHT CHECKS
# ============================================================================

preflight_checks() {
    print_header "RUNNING PRE-FLIGHT CHECKS"
    
    local all_checks_passed=true
    
    # Check AWS CLI
    print_info "Checking AWS CLI..."
    if command -v aws &> /dev/null; then
        AWS_CLI_VERSION=$(aws --version 2>&1 | cut -d' ' -f1 | cut -d'/' -f2)
        print_success "AWS CLI installed (version $AWS_CLI_VERSION)"
    else
        print_error "AWS CLI not found. Please install: https://aws.amazon.com/cli/"
        all_checks_passed=false
    fi
    
    # Check AWS credentials
    print_info "Checking AWS credentials..."
    if aws sts get-caller-identity &> /dev/null; then
        AWS_ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
        AWS_USER=$(aws sts get-caller-identity --query Arn --output text | cut -d'/' -f2)
        print_success "AWS credentials configured"
        print_info "Account ID: $AWS_ACCOUNT"
        print_info "User/Role: $AWS_USER"
    else
        print_error "AWS credentials not configured. Run: aws configure"
        all_checks_passed=false
    fi
    
    # Check Terraform
    print_info "Checking Terraform..."
    if command -v terraform &> /dev/null; then
        TERRAFORM_VERSION=$(terraform version -json | jq -r '.terraform_version')
        print_success "Terraform installed (version $TERRAFORM_VERSION)"
    else
        print_warning "Terraform not found. Will attempt to install..."
    fi
    
    # Check Docker
    print_info "Checking Docker..."
    if command -v docker &> /dev/null; then
        DOCKER_VERSION=$(docker --version | cut -d' ' -f3 | tr -d ',')
        print_success "Docker installed (version $DOCKER_VERSION)"
        
        # Check if Docker daemon is running
        if docker info &> /dev/null; then
            print_success "Docker daemon is running"
        else
            print_warning "Docker daemon not running. Please start Docker."
        fi
    else
        print_warning "Docker not found. Container features will be limited."
    fi
    
    # Check Node.js
    print_info "Checking Node.js..."
    if command -v node &> /dev/null; then
        NODE_VERSION=$(node --version | tr -d 'v')
        print_success "Node.js installed (version $NODE_VERSION)"
    else
        print_warning "Node.js not found. Application won't run locally."
    fi
    
    # Check jq
    print_info "Checking jq..."
    if command -v jq &> /dev/null; then
        print_success "jq installed"
    else
        print_warning "jq not found. Installing..."
        if [[ "$OSTYPE" == "darwin"* ]]; then
            brew install jq 2>/dev/null || print_error "Failed to install jq"
        elif [[ "$OSTYPE" == "linux-gnu"* ]]; then
            sudo apt-get install -y jq 2>/dev/null || sudo yum install -y jq 2>/dev/null || print_error "Failed to install jq"
        fi
    fi
    
    echo ""
    if [ "$all_checks_passed" = true ]; then
        print_success "All critical pre-flight checks passed!"
        return 0
    else
        print_error "Some critical checks failed. Please fix issues above."
        return 1
    fi
}

# ============================================================================
# CREATE S3 BUCKET FOR TERRAFORM STATE
# ============================================================================

create_s3_bucket() {
    print_header "CREATING S3 BUCKET FOR TERRAFORM STATE"
    
    print_info "Bucket name: $BUCKET_NAME"
    print_info "Region: $AWS_REGION"
    
    # Check if bucket already exists
    if aws s3 ls "s3://${BUCKET_NAME}" 2>&1 | grep -q 'NoSuchBucket'; then
        print_info "Creating S3 bucket..."
        
        if [ "$AWS_REGION" = "us-east-1" ]; then
            aws s3api create-bucket \
                --bucket "$BUCKET_NAME" \
                --region "$AWS_REGION" > /dev/null
        else
            aws s3api create-bucket \
                --bucket "$BUCKET_NAME" \
                --region "$AWS_REGION" \
                --create-bucket-configuration LocationConstraint="$AWS_REGION" > /dev/null
        fi
        
        print_success "S3 bucket created: $BUCKET_NAME"
    else
        print_warning "Bucket $BUCKET_NAME already exists, skipping creation"
    fi
    
    # Enable versioning
    print_info "Enabling versioning..."
    aws s3api put-bucket-versioning \
        --bucket "$BUCKET_NAME" \
        --versioning-configuration Status=Enabled
    print_success "Versioning enabled"
    
    # Enable encryption
    print_info "Enabling server-side encryption..."
    aws s3api put-bucket-encryption \
        --bucket "$BUCKET_NAME" \
        --server-side-encryption-configuration '{
            "Rules": [{
                "ApplyServerSideEncryptionByDefault": {
                    "SSEAlgorithm": "AES256"
                },
                "BucketKeyEnabled": true
            }]
        }'
    print_success "Encryption enabled"
    
    # Block public access
    print_info "Blocking public access..."
    aws s3api put-public-access-block \
        --bucket "$BUCKET_NAME" \
        --public-access-block-configuration \
            "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"
    print_success "Public access blocked"
    
    # Add lifecycle policy to manage old versions
    print_info "Configuring lifecycle policy..."
    aws s3api put-bucket-lifecycle-configuration \
        --bucket "$BUCKET_NAME" \
        --lifecycle-configuration '{
            "Rules": [{
                "Id": "DeleteOldVersions",
                "Status": "Enabled",
                "NoncurrentVersionExpiration": {
                    "NoncurrentDays": 90
                }
            }]
        }'
    print_success "Lifecycle policy configured"
    
    echo ""
}

# ============================================================================
# CREATE DYNAMODB TABLE FOR STATE LOCKING
# ============================================================================

create_dynamodb_table() {
    print_header "CREATING DYNAMODB TABLE FOR STATE LOCKING"
    
    print_info "Table name: $DYNAMODB_TABLE"
    
    # Check if table already exists
    if aws dynamodb describe-table --table-name "$DYNAMODB_TABLE" --region "$AWS_REGION" &> /dev/null; then
        print_warning "DynamoDB table $DYNAMODB_TABLE already exists, skipping creation"
    else
        print_info "Creating DynamoDB table..."
        
        aws dynamodb create-table \
            --table-name "$DYNAMODB_TABLE" \
            --attribute-definitions AttributeName=LockID,AttributeType=S \
            --key-schema AttributeName=LockID,KeyType=HASH \
            --billing-mode PAY_PER_REQUEST \
            --region "$AWS_REGION" \
            --tags Key=Project,Value="$PROJECT_NAME" Key=ManagedBy,Value=Bootstrap > /dev/null
        
        print_success "DynamoDB table created: $DYNAMODB_TABLE"
        
        # Wait for table to be active
        print_info "Waiting for table to become active..."
        aws dynamodb wait table-exists --table-name "$DYNAMODB_TABLE" --region "$AWS_REGION"
        print_success "Table is active"
    fi
    
    # Enable point-in-time recovery
    print_info "Enabling point-in-time recovery..."
    aws dynamodb update-continuous-backups \
        --table-name "$DYNAMODB_TABLE" \
        --point-in-time-recovery-specification PointInTimeRecoveryEnabled=true \
        --region "$AWS_REGION" > /dev/null
    print_success "Point-in-time recovery enabled"
    
    echo ""
}

# ============================================================================
# CREATE ECR REPOSITORY
# ============================================================================

create_ecr_repository() {
    print_header "CREATING ECR REPOSITORY"
    
    print_info "Repository name: $ECR_REPO_NAME"
    
    # Check if repository already exists
    if aws ecr describe-repositories --repository-names "$ECR_REPO_NAME" --region "$AWS_REGION" &> /dev/null; then
        print_warning "ECR repository $ECR_REPO_NAME already exists, skipping creation"
    else
        print_info "Creating ECR repository..."
        
        aws ecr create-repository \
            --repository-name "$ECR_REPO_NAME" \
            --image-scanning-configuration scanOnPush=true \
            --encryption-configuration encryptionType=AES256 \
            --region "$AWS_REGION" \
            --tags Key=Project,Value="$PROJECT_NAME" Key=ManagedBy,Value=Bootstrap > /dev/null
        
        print_success "ECR repository created: $ECR_REPO_NAME"
    fi
    
    # Set lifecycle policy to cleanup old images
    print_info "Setting lifecycle policy..."
    aws ecr put-lifecycle-policy \
        --repository-name "$ECR_REPO_NAME" \
        --region "$AWS_REGION" \
        --lifecycle-policy-text '{
            "rules": [{
                "rulePriority": 1,
                "description": "Keep last 10 images",
                "selection": {
                    "tagStatus": "any",
                    "countType": "imageCountMoreThan",
                    "countNumber": 10
                },
                "action": {
                    "type": "expire"
                }
            }]
        }' > /dev/null
    print_success "Lifecycle policy configured"
    
    # Get repository URI
    ECR_URI=$(aws ecr describe-repositories \
        --repository-names "$ECR_REPO_NAME" \
        --region "$AWS_REGION" \
        --query 'repositories[0].repositoryUri' \
        --output text)
    print_info "Repository URI: $ECR_URI"
    
    echo ""
}

# ============================================================================
# CREATE IAM ROLES FOR CODEBUILD
# ============================================================================

create_iam_roles() {
    print_header "CREATING IAM ROLES"
    
    local role_name="codebuild-${PROJECT_NAME}-role"
    
    # Check if role already exists
    if aws iam get-role --role-name "$role_name" &> /dev/null; then
        print_warning "IAM role $role_name already exists, skipping creation"
    else
        print_info "Creating CodeBuild IAM role..."
        
        # Create trust policy
        cat > /tmp/codebuild-trust-policy.json << EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Service": "codebuild.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
EOF
        
        # Create role
        aws iam create-role \
            --role-name "$role_name" \
            --assume-role-policy-document file:///tmp/codebuild-trust-policy.json \
            --tags Key=Project,Value="$PROJECT_NAME" Key=ManagedBy,Value=Bootstrap > /dev/null
        
        print_success "IAM role created: $role_name"
        
        # Attach managed policies
        print_info "Attaching policies..."
        
        aws iam attach-role-policy \
            --role-name "$role_name" \
            --policy-arn arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPowerUser
        
        aws iam attach-role-policy \
            --role-name "$role_name" \
            --policy-arn arn:aws:iam::aws:policy/CloudWatchLogsFullAccess
        
        # Create inline policy for S3 access
        cat > /tmp/codebuild-policy.json << EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "s3:GetObject",
        "s3:PutObject",
        "s3:GetObjectVersion"
      ],
      "Resource": "arn:aws:s3:::${BUCKET_NAME}/*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "s3:ListBucket"
      ],
      "Resource": "arn:aws:s3:::${BUCKET_NAME}"
    }
  ]
}
EOF
        
        aws iam put-role-policy \
            --role-name "$role_name" \
            --policy-name "S3Access" \
            --policy-document file:///tmp/codebuild-policy.json
        
        print_success "Policies attached"
        
        # Cleanup temp files
        rm -f /tmp/codebuild-trust-policy.json /tmp/codebuild-policy.json
    fi
    
    echo ""
}

# ============================================================================
# UPDATE TERRAFORM BACKEND CONFIGURATION
# ============================================================================

update_terraform_backend() {
    print_header "UPDATING TERRAFORM BACKEND CONFIGURATION"
    
    print_info "Updating terraform/main.tf with backend configuration..."
    
    # Create backend configuration
    cat > terraform/backend.tf << EOF
# Auto-generated by bootstrap script
# DO NOT EDIT MANUALLY

terraform {
  backend "s3" {
    bucket         = "$BUCKET_NAME"
    key            = "employee-api/terraform.tfstate"
    region         = "$AWS_REGION"
    encrypt        = true
    dynamodb_table = "$DYNAMODB_TABLE"
  }
}
EOF
    
    print_success "Backend configuration created: terraform/backend.tf"
    
    echo ""
}

# ============================================================================
# CREATE CONFIGURATION FILE
# ============================================================================

create_config_file() {
    print_header "CREATING CONFIGURATION FILE"
    
    cat > .bootstrap-config << EOF
# Auto-generated bootstrap configuration
# Created: $(date)

PROJECT_NAME=$PROJECT_NAME
AWS_REGION=$AWS_REGION
AWS_ACCOUNT=$AWS_ACCOUNT
S3_BUCKET=$BUCKET_NAME
DYNAMODB_TABLE=$DYNAMODB_TABLE
ECR_REPOSITORY=$ECR_REPO_NAME
ECR_URI=$ECR_URI
CODEBUILD_ROLE=codebuild-${PROJECT_NAME}-role
EOF
    
    print_success "Configuration saved to .bootstrap-config"
    
    echo ""
}

# ============================================================================
# GENERATE TERRAFORM VARIABLES
# ============================================================================

generate_terraform_vars() {
    print_header "GENERATING TERRAFORM VARIABLES"
    
    # Generate random password for database
    DB_PASSWORD=$(openssl rand -base64 16 | tr -d "=+/" | cut -c1-16)
    
    cat > terraform/terraform.tfvars << EOF
# Auto-generated by bootstrap script
# Edit as needed

aws_region   = "$AWS_REGION"
environment  = "dev"
project_name = "$PROJECT_NAME"
vpc_cidr     = "10.0.0.0/16"
db_name      = "employeedb"
db_username  = "dbadmin"
db_password  = "$DB_PASSWORD"
EOF
    
    print_success "Terraform variables created: terraform/terraform.tfvars"
    print_warning "Database password saved in terraform.tfvars - keep this secure!"
    
    echo ""
}

# ============================================================================
# DISPLAY SUMMARY
# ============================================================================

display_summary() {
    print_header "BOOTSTRAP COMPLETE! 🎉"
    
    echo -e "${GREEN}"
    echo "✅ All AWS resources have been created successfully!"
    echo ""
    echo "📋 RESOURCES CREATED:"
    echo "   • S3 Bucket (Terraform State): $BUCKET_NAME"
    echo "   • DynamoDB Table (State Lock): $DYNAMODB_TABLE"
    echo "   • ECR Repository: $ECR_REPO_NAME"
    echo "   • IAM Role: codebuild-${PROJECT_NAME}-role"
    echo ""
    echo "📁 FILES CREATED:"
    echo "   • terraform/backend.tf (backend configuration)"
    echo "   • terraform/terraform.tfvars (variables)"
    echo "   • .bootstrap-config (resource info)"
    echo ""
    echo "🚀 NEXT STEPS:"
    echo "   1. Review terraform/terraform.tfvars and update if needed"
    echo "   2. Run: ./scripts/deploy.sh to deploy infrastructure"
    echo "   3. Run: ./scripts/build-and-push.sh to build and push Docker image"
    echo "   4. Setup CodePipeline in AWS Console"
    echo ""
    echo "📖 For detailed instructions, see: DEPLOYMENT_GUIDE_COMPLETE.md"
    echo -e "${NC}"
}

# ============================================================================
# MAIN EXECUTION
# ============================================================================

main() {
    clear
    
    print_header "DevSecOps Zero-Touch Bootstrap"
    echo "This script will automatically create all AWS resources needed"
    echo "for the DevSecOps pipeline with Zero Trust architecture."
    echo ""
    
    # Run pre-flight checks
    if ! preflight_checks; then
        print_error "Pre-flight checks failed. Exiting."
        exit 1
    fi
    
    # Ask for confirmation
    echo ""
    read -p "Do you want to proceed with bootstrap? (yes/no): " confirmation
    if [[ ! "$confirmation" =~ ^[Yy][Ee][Ss]$ ]]; then
        print_warning "Bootstrap cancelled by user"
        exit 0
    fi
    
    echo ""
    
    # Execute bootstrap steps
    create_s3_bucket
    create_dynamodb_table
    create_ecr_repository
    create_iam_roles
    update_terraform_backend
    generate_terraform_vars
    create_config_file
    
    # Display summary
    display_summary
}

# Run main function
main "$@"
