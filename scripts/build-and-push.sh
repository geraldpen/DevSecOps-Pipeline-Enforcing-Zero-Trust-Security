#!/bin/bash
# ============================================================================
# BUILD AND PUSH DOCKER IMAGE SCRIPT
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
    print_info "Please run: ./bootstrap/bootstrap.sh first"
    exit 1
fi

# ============================================================================
# CHECK DOCKER
# ============================================================================

check_docker() {
    print_header "CHECKING DOCKER"
    
    if ! command -v docker &> /dev/null; then
        print_error "Docker not found. Please install Docker."
        exit 1
    fi
    
    if ! docker info &> /dev/null; then
        print_error "Docker daemon not running. Please start Docker."
        exit 1
    fi
    
    print_success "Docker is ready"
    echo ""
}

# ============================================================================
# BUILD IMAGE
# ============================================================================

build_image() {
    print_header "BUILDING DOCKER IMAGE"
    
    IMAGE_TAG=${1:-latest}
    IMAGE_NAME="$ECR_REPOSITORY:$IMAGE_TAG"
    
    print_info "Building image: $IMAGE_NAME"
    
    docker build -t "$IMAGE_NAME" .
    
    # Also tag as latest
    if [ "$IMAGE_TAG" != "latest" ]; then
        docker tag "$IMAGE_NAME" "$ECR_REPOSITORY:latest"
    fi
    
    print_success "Image built successfully"
    echo ""
}

# ============================================================================
# SCAN IMAGE (LOCAL)
# ============================================================================

scan_image_local() {
    print_header "SCANNING IMAGE LOCALLY (OPTIONAL)"
    
    IMAGE_TAG=${1:-latest}
    IMAGE_NAME="$ECR_REPOSITORY:$IMAGE_TAG"
    
    # Check if Trivy is installed
    if command -v trivy &> /dev/null; then
        print_info "Running Trivy scan..."
        trivy image "$IMAGE_NAME" --severity HIGH,CRITICAL
        print_success "Local scan complete"
    else
        print_warning "Trivy not installed. Skipping local scan."
        print_info "Image will be scanned in ECR automatically."
    fi
    
    echo ""
}

# ============================================================================
# LOGIN TO ECR
# ============================================================================

login_to_ecr() {
    print_header "LOGGING INTO ECR"
    
    print_info "Authenticating with ECR..."
    
    aws ecr get-login-password --region "$AWS_REGION" | \
        docker login --username AWS --password-stdin "$ECR_URI" | head -1
    
    print_success "Logged into ECR"
    echo ""
}

# ============================================================================
# PUSH IMAGE
# ============================================================================

push_image() {
    print_header "PUSHING IMAGE TO ECR"
    
    IMAGE_TAG=${1:-latest}
    
    # Tag for ECR
    docker tag "$ECR_REPOSITORY:$IMAGE_TAG" "$ECR_URI:$IMAGE_TAG"
    docker tag "$ECR_REPOSITORY:latest" "$ECR_URI:latest"
    
    print_info "Pushing $ECR_URI:$IMAGE_TAG..."
    docker push "$ECR_URI:$IMAGE_TAG"
    
    print_info "Pushing $ECR_URI:latest..."
    docker push "$ECR_URI:latest"
    
    print_success "Images pushed successfully"
    echo ""
}

# ============================================================================
# DISPLAY SUMMARY
# ============================================================================

display_summary() {
    print_header "BUILD AND PUSH COMPLETE! 🎉"
    
    IMAGE_TAG=${1:-latest}
    
    echo -e "${GREEN}"
    echo "✅ Docker image built and pushed successfully!"
    echo ""
    echo "📦 IMAGE DETAILS:"
    echo "   • Repository: $ECR_URI"
    echo "   • Tag: $IMAGE_TAG"
    echo "   • Latest: $ECR_URI:latest"
    echo ""
    echo "🔍 NEXT STEPS:"
    echo "   • Image will be scanned automatically by ECR"
    echo "   • View scan results in ECR console"
    echo "   • Deploy using this image in your infrastructure"
    echo ""
    echo "📖 View in AWS Console:"
    echo "   https://console.aws.amazon.com/ecr/repositories/${ECR_REPOSITORY}?region=${AWS_REGION}"
    echo -e "${NC}"
}

# ============================================================================
# MAIN
# ============================================================================

main() {
    clear
    print_header "Docker Build and Push to ECR"
    echo ""
    
    # Get image tag from argument or use latest
    IMAGE_TAG=${1:-latest}
    
    check_docker
    build_image "$IMAGE_TAG"
    scan_image_local "$IMAGE_TAG"
    login_to_ecr
    push_image "$IMAGE_TAG"
    display_summary "$IMAGE_TAG"
}

main "$@"
