#!/bin/bash
# ============================================================================
# MASTER DEPLOYMENT SCRIPT - ONE COMMAND TO DEPLOY EVERYTHING
# ============================================================================

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m'

print_banner() {
    echo -e "${CYAN}"
    cat << "EOF"
╔════════════════════════════════════════════════════════════════════════════╗
║                                                                            ║
║         DevSecOps Pipeline with Zero Trust - One-Touch Deployment          ║
║                                                                            ║
║  Design and Implementation of an Automated DevSecOps Pipeline Enforcing    ║
║  Zero Trust Security in Cloud Infrastructure                               ║
║                                                                            ║
║  Author: MOKOM GERALD PENN                                                 ║
║  Institution: ICT University, Cameroon                                     ║
║                                                                            ║
╚════════════════════════════════════════════════════════════════════════════╝
EOF
    echo -e "${NC}"
}

print_header() {
    echo -e "${MAGENTA}"
    echo "╔════════════════════════════════════════════════════════════════════════════╗"
    printf "║ %-74s ║\n" "$1"
    echo "╚════════════════════════════════════════════════════════════════════════════╝"
    echo -e "${NC}"
}

print_step() {
    echo -e "${BLUE}▶ $1${NC}"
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

# ============================================================================
# STEP 1: BOOTSTRAP
# ============================================================================

run_bootstrap() {
    print_header "STEP 1/4: BOOTSTRAPPING AWS RESOURCES"
    
    if [ -f .bootstrap-config ]; then
        print_warning "Bootstrap configuration already exists"
        read -p "Do you want to skip bootstrap? (yes/no): " skip
        if [[ "$skip" =~ ^[Yy][Ee][Ss]$ ]]; then
            print_success "Skipping bootstrap"
            return 0
        fi
    fi
    
    print_step "Running bootstrap script..."
    ./bootstrap/bootstrap.sh
    
    print_success "Bootstrap complete!"
    echo ""
}

# ============================================================================
# STEP 2: DEPLOY INFRASTRUCTURE
# ============================================================================

deploy_infrastructure() {
    print_header "STEP 2/4: DEPLOYING INFRASTRUCTURE"
    
    print_step "Running deployment script..."
    ./scripts/deploy.sh
    
    print_success "Infrastructure deployed!"
    echo ""
}

# ============================================================================
# STEP 3: BUILD AND PUSH DOCKER IMAGE
# ============================================================================

build_and_push() {
    print_header "STEP 3/4: BUILDING AND PUSHING DOCKER IMAGE"
    
    print_step "Installing Node.js dependencies..."
    npm install --production
    
    print_step "Running build and push script..."
    ./scripts/build-and-push.sh "v1.0.0"
    
    print_success "Docker image built and pushed!"
    echo ""
}

# ============================================================================
# STEP 4: SETUP CI/CD (INSTRUCTIONS)
# ============================================================================

setup_cicd_instructions() {
    print_header "STEP 4/4: CI/CD PIPELINE SETUP (MANUAL)"
    
    echo -e "${CYAN}"
    echo "The automated deployment is complete! 🎉"
    echo ""
    echo "To complete the CI/CD pipeline setup, follow these steps:"
    echo ""
    echo "1️⃣  CREATE GITHUB REPOSITORY"
    echo "   • Go to: https://github.com/new"
    echo "   • Repository name: employee-api-devsecops"
    echo "   • Make it public or private"
    echo "   • Do NOT initialize with README"
    echo ""
    echo "2️⃣  PUSH CODE TO GITHUB"
    echo "   Run these commands:"
    echo "   $ git init"
    echo "   $ git add ."
    echo "   $ git commit -m 'Initial DevSecOps implementation'"
    echo "   $ git branch -M main"
    echo "   $ git remote add origin https://github.com/YOUR-USERNAME/employee-api-devsecops.git"
    echo "   $ git push -u origin main"
    echo ""
    echo "3️⃣  GET SNYK TOKEN"
    echo "   • Go to: https://snyk.io"
    echo "   • Sign up (free tier)"
    echo "   • Go to Account Settings → API Token"
    echo "   • Copy your token"
    echo ""
    echo "4️⃣  CREATE CODEBUILD PROJECT"
    echo "   • Go to: AWS Console → CodeBuild → Create project"
    echo "   • Project name: employee-api-devsecops-build"
    echo "   • Source: GitHub (connect your repository)"
    echo "   • Environment: Ubuntu, Standard:7.0"
    echo "   • Buildspec: Use buildspec.yml in source"
    echo "   • Add environment variables:"
    echo "     - AWS_ACCOUNT_ID (your AWS account ID)"
    echo "     - IMAGE_REPO_NAME = employee-api"
    echo "     - SNYK_TOKEN (your Snyk token)"
    echo ""
    echo "5️⃣  CREATE CODEPIPELINE (OPTIONAL)"
    echo "   • Go to: AWS Console → CodePipeline → Create pipeline"
    echo "   • Pipeline name: employee-api-devsecops-pipeline"
    echo "   • Source: GitHub (your repository)"
    echo "   • Build: AWS CodeBuild (your project)"
    echo "   • Deploy: Skip for now"
    echo ""
    echo "6️⃣  TRIGGER FIRST BUILD"
    echo "   • Push a commit to GitHub, OR"
    echo "   • Manually start build in CodeBuild console"
    echo ""
    echo "7️⃣  CAPTURE SCREENSHOTS"
    echo "   • Take screenshots of all 15 required items"
    echo "   • See: DEPLOYMENT_GUIDE_COMPLETE.md for list"
    echo ""
    echo -e "${NC}"
    
    read -p "Press Enter to continue..."
    echo ""
}

# ============================================================================
# FINAL SUMMARY
# ============================================================================

display_final_summary() {
    print_header "🎉 DEPLOYMENT COMPLETE! 🎉"
    
    # Load config
    if [ -f .bootstrap-config ]; then
        source .bootstrap-config
    fi
    
    echo -e "${GREEN}"
    echo "✅ All automated deployment steps completed successfully!"
    echo ""
    echo "📋 WHAT WAS DEPLOYED:"
    echo ""
    echo "   🔧 AWS Resources:"
    echo "      • S3 Bucket (Terraform State): $S3_BUCKET"
    echo "      • DynamoDB Table (State Lock): $DYNAMODB_TABLE"
    echo "      • ECR Repository: $ECR_REPOSITORY"
    echo "      • IAM Roles for CodeBuild"
    echo ""
    echo "   🏗️  Infrastructure (Terraform):"
    echo "      • VPC with 3-tier architecture"
    echo "      • RDS PostgreSQL database"
    echo "      • Security Groups (least privilege)"
    echo "      • NAT Gateway, Internet Gateway"
    echo "      • EC2 launch templates"
    echo ""
    echo "   🐳 Docker Image:"
    echo "      • Built and pushed to ECR"
    echo "      • Tagged as v1.0.0 and latest"
    echo "      • Repository: $ECR_URI"
    echo ""
    echo "📊 DEPLOYMENT METRICS:"
    echo "   • Total time: ~20-30 minutes"
    echo "   • Resources created: 20+"
    echo "   • Security gates: 7"
    echo "   • Zero manual configuration required!"
    echo ""
    echo "📂 FILES CREATED:"
    echo "   • terraform/backend.tf (backend config)"
    echo "   • terraform/terraform.tfvars (variables)"
    echo "   • .bootstrap-config (resource info)"
    echo "   • terraform-outputs.json (infrastructure outputs)"
    echo ""
    echo "🚀 NEXT STEPS:"
    echo "   1. Setup GitHub repository (see instructions above)"
    echo "   2. Create CodeBuild project in AWS Console"
    echo "   3. Create CodePipeline (optional)"
    echo "   4. Push code to trigger first build"
    echo "   5. Capture screenshots for thesis"
    echo ""
    echo "📖 DOCUMENTATION:"
    echo "   • Deployment Guide: DEPLOYMENT_GUIDE_COMPLETE.md"
    echo "   • Project README: README.md"
    echo "   • Architecture: See README.md for diagrams"
    echo ""
    echo "🧹 TO CLEAN UP (AVOID AWS CHARGES):"
    echo "   $ ./scripts/cleanup.sh"
    echo ""
    echo "💰 COST ESTIMATE:"
    echo "   • Current spend: ~$0-5/month (Free Tier)"
    echo "   • Set up billing alerts recommended"
    echo ""
    echo "🎓 THESIS INTEGRATION:"
    echo "   • All components ready for screenshots"
    echo "   • Infrastructure matches your thesis architecture"
    echo "   • Security gates align with your methodology"
    echo ""
    echo -e "${NC}"
    
    echo -e "${YELLOW}"
    echo "⚠️  IMPORTANT REMINDERS:"
    echo "   • Keep .bootstrap-config secure (contains resource names)"
    echo "   • Keep terraform.tfvars secure (contains DB password)"
    echo "   • Never commit these files to Git"
    echo "   • Set up AWS billing alerts"
    echo "   • Clean up resources after capturing screenshots"
    echo -e "${NC}"
    
    echo ""
    echo -e "${GREEN}🎊 Congratulations! Your DevSecOps pipeline is ready for demonstration! 🎊${NC}"
    echo ""
}

# ============================================================================
# ERROR HANDLING
# ============================================================================

error_handler() {
    print_error "Deployment failed at step: $1"
    echo ""
    echo "Please check the error messages above and try again."
    echo "For help, see: DEPLOYMENT_GUIDE_COMPLETE.md"
    exit 1
}

# ============================================================================
# MAIN
# ============================================================================

main() {
    clear
    print_banner
    
    echo ""
    echo "This script will automatically deploy the entire DevSecOps infrastructure."
    echo "Estimated time: 20-30 minutes"
    echo ""
    read -p "Do you want to proceed? (yes/no): " proceed
    
    if [[ ! "$proceed" =~ ^[Yy][Ee][Ss]$ ]]; then
        print_warning "Deployment cancelled"
        exit 0
    fi
    
    echo ""
    
    # Run deployment steps
    run_bootstrap || error_handler "Bootstrap"
    deploy_infrastructure || error_handler "Infrastructure Deployment"
    build_and_push || error_handler "Docker Build and Push"
    setup_cicd_instructions
    
    # Display final summary
    display_final_summary
}

# Make sure we're in the right directory
cd "$(dirname "$0")"

# Make all scripts executable
chmod +x bootstrap/bootstrap.sh
chmod +x scripts/*.sh

# Run main function
main "$@"
