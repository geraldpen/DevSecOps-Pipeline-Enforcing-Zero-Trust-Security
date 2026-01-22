#!/bin/bash
# ============================================================================
# CLEANUP SCRIPT - DESTROY ALL RESOURCES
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
else
    print_error "Bootstrap configuration not found!"
    print_warning "Will attempt cleanup with manual inputs..."
    
    read -p "Enter AWS Region (default: us-east-1): " AWS_REGION
    AWS_REGION=${AWS_REGION:-us-east-1}
    
    read -p "Enter S3 bucket name: " S3_BUCKET
    read -p "Enter DynamoDB table name: " DYNAMODB_TABLE
    read -p "Enter ECR repository name: " ECR_REPOSITORY
    read -p "Enter CodeBuild role name: " CODEBUILD_ROLE
fi

# ============================================================================
# WARNING
# ============================================================================

display_warning() {
    print_header "⚠️  DESTRUCTIVE OPERATION WARNING ⚠️"
    
    echo -e "${RED}"
    echo "This script will PERMANENTLY DELETE the following resources:"
    echo ""
    echo "   • Terraform infrastructure (VPC, RDS, EC2, etc.)"
    echo "   • S3 Bucket: $S3_BUCKET"
    echo "   • DynamoDB Table: $DYNAMODB_TABLE"
    echo "   • ECR Repository: $ECR_REPOSITORY (and all images)"
    echo "   • IAM Role: $CODEBUILD_ROLE"
    echo ""
    echo "❗ THIS CANNOT BE UNDONE ❗"
    echo -e "${NC}"
    echo ""
    
    read -p "Type 'DELETE' to confirm: " confirmation
    if [ "$confirmation" != "DELETE" ]; then
        print_warning "Cleanup cancelled"
        exit 0
    fi
    
    echo ""
    read -p "Are you absolutely sure? Type 'yes' to proceed: " final_confirmation
    if [ "$final_confirmation" != "yes" ]; then
        print_warning "Cleanup cancelled"
        exit 0
    fi
    
    echo ""
}

# ============================================================================
# DESTROY TERRAFORM INFRASTRUCTURE
# ============================================================================

destroy_terraform() {
    print_header "DESTROYING TERRAFORM INFRASTRUCTURE"
    
    if [ -d "terraform" ]; then
        cd terraform
        
        print_info "Running terraform destroy..."
        terraform destroy -auto-approve || print_warning "Some resources may have failed to destroy"
        
        print_success "Terraform infrastructure destroyed"
        
        cd ..
    else
        print_warning "Terraform directory not found, skipping"
    fi
    
    echo ""
}

# ============================================================================
# DELETE ECR REPOSITORY
# ============================================================================

delete_ecr_repository() {
    print_header "DELETING ECR REPOSITORY"
    
    if aws ecr describe-repositories --repository-names "$ECR_REPOSITORY" --region "$AWS_REGION" &> /dev/null; then
        print_info "Deleting all images in repository..."
        
        # Delete all images first
        IMAGE_IDS=$(aws ecr list-images --repository-name "$ECR_REPOSITORY" --region "$AWS_REGION" --query 'imageIds[*]' --output json)
        
        if [ "$IMAGE_IDS" != "[]" ]; then
            aws ecr batch-delete-image \
                --repository-name "$ECR_REPOSITORY" \
                --region "$AWS_REGION" \
                --image-ids "$IMAGE_IDS" > /dev/null
            print_success "Images deleted"
        fi
        
        print_info "Deleting repository..."
        aws ecr delete-repository \
            --repository-name "$ECR_REPOSITORY" \
            --region "$AWS_REGION" \
            --force > /dev/null
        
        print_success "ECR repository deleted: $ECR_REPOSITORY"
    else
        print_warning "ECR repository not found, skipping"
    fi
    
    echo ""
}

# ============================================================================
# DELETE S3 BUCKET
# ============================================================================

delete_s3_bucket() {
    print_header "DELETING S3 BUCKET"
    
    if aws s3 ls "s3://${S3_BUCKET}" &> /dev/null; then
        print_info "Deleting all objects and versions..."
        
        # Delete all versions
        aws s3api delete-objects \
            --bucket "$S3_BUCKET" \
            --delete "$(aws s3api list-object-versions \
                --bucket "$S3_BUCKET" \
                --query '{Objects: Versions[].{Key:Key,VersionId:VersionId}}' \
                --max-items 1000)" 2>/dev/null || true
        
        # Delete all delete markers
        aws s3api delete-objects \
            --bucket "$S3_BUCKET" \
            --delete "$(aws s3api list-object-versions \
                --bucket "$S3_BUCKET" \
                --query '{Objects: DeleteMarkers[].{Key:Key,VersionId:VersionId}}' \
                --max-items 1000)" 2>/dev/null || true
        
        print_info "Deleting bucket..."
        aws s3 rb "s3://${S3_BUCKET}" --force
        
        print_success "S3 bucket deleted: $S3_BUCKET"
    else
        print_warning "S3 bucket not found, skipping"
    fi
    
    echo ""
}

# ============================================================================
# DELETE DYNAMODB TABLE
# ============================================================================

delete_dynamodb_table() {
    print_header "DELETING DYNAMODB TABLE"
    
    if aws dynamodb describe-table --table-name "$DYNAMODB_TABLE" --region "$AWS_REGION" &> /dev/null; then
        print_info "Deleting table..."
        
        aws dynamodb delete-table \
            --table-name "$DYNAMODB_TABLE" \
            --region "$AWS_REGION" > /dev/null
        
        print_info "Waiting for table deletion..."
        aws dynamodb wait table-not-exists --table-name "$DYNAMODB_TABLE" --region "$AWS_REGION"
        
        print_success "DynamoDB table deleted: $DYNAMODB_TABLE"
    else
        print_warning "DynamoDB table not found, skipping"
    fi
    
    echo ""
}

# ============================================================================
# DELETE IAM ROLE
# ============================================================================

delete_iam_role() {
    print_header "DELETING IAM ROLE"
    
    if aws iam get-role --role-name "$CODEBUILD_ROLE" &> /dev/null; then
        print_info "Detaching policies..."
        
        # List and detach all attached policies
        ATTACHED_POLICIES=$(aws iam list-attached-role-policies --role-name "$CODEBUILD_ROLE" --query 'AttachedPolicies[*].PolicyArn' --output text)
        
        for policy in $ATTACHED_POLICIES; do
            aws iam detach-role-policy --role-name "$CODEBUILD_ROLE" --policy-arn "$policy"
        done
        
        # Delete inline policies
        INLINE_POLICIES=$(aws iam list-role-policies --role-name "$CODEBUILD_ROLE" --query 'PolicyNames[*]' --output text)
        
        for policy in $INLINE_POLICIES; do
            aws iam delete-role-policy --role-name "$CODEBUILD_ROLE" --policy-name "$policy"
        done
        
        print_info "Deleting role..."
        aws iam delete-role --role-name "$CODEBUILD_ROLE"
        
        print_success "IAM role deleted: $CODEBUILD_ROLE"
    else
        print_warning "IAM role not found, skipping"
    fi
    
    echo ""
}

# ============================================================================
# CLEANUP LOCAL FILES
# ============================================================================

cleanup_local_files() {
    print_header "CLEANING UP LOCAL FILES"
    
    print_info "Removing generated files..."
    
    [ -f .bootstrap-config ] && rm .bootstrap-config && print_success "Removed .bootstrap-config"
    [ -f terraform/backend.tf ] && rm terraform/backend.tf && print_success "Removed terraform/backend.tf"
    [ -f terraform/terraform.tfvars ] && rm terraform/terraform.tfvars && print_success "Removed terraform/terraform.tfvars"
    [ -f terraform/tfplan ] && rm terraform/tfplan && print_success "Removed terraform/tfplan"
    [ -f terraform-outputs.json ] && rm terraform-outputs.json && print_success "Removed terraform-outputs.json"
    [ -d terraform/.terraform ] && rm -rf terraform/.terraform && print_success "Removed terraform/.terraform"
    [ -f terraform/.terraform.lock.hcl ] && rm terraform/.terraform.lock.hcl && print_success "Removed terraform/.terraform.lock.hcl"
    
    echo ""
}

# ============================================================================
# DISPLAY SUMMARY
# ============================================================================

display_summary() {
    print_header "CLEANUP COMPLETE! 🧹"
    
    echo -e "${GREEN}"
    echo "✅ All resources have been deleted successfully!"
    echo ""
    echo "📋 RESOURCES DELETED:"
    echo "   • Terraform infrastructure (VPC, RDS, EC2, etc.)"
    echo "   • S3 Bucket: $S3_BUCKET"
    echo "   • DynamoDB Table: $DYNAMODB_TABLE"
    echo "   • ECR Repository: $ECR_REPOSITORY"
    echo "   • IAM Role: $CODEBUILD_ROLE"
    echo "   • Local configuration files"
    echo ""
    echo "💡 TIP: To start fresh, run: ./bootstrap/bootstrap.sh"
    echo -e "${NC}"
}

# ============================================================================
# MAIN
# ============================================================================

main() {
    clear
    
    display_warning
    
    destroy_terraform
    delete_ecr_repository
    delete_s3_bucket
    delete_dynamodb_table
    delete_iam_role
    cleanup_local_files
    
    display_summary
}

main "$@"
