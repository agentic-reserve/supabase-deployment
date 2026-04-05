#!/bin/bash
# ARGUS Supabase Deployment Script
# Usage: ./deploy.sh [docker|k8s] [dev|staging|prod]

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_NAME="argus-supabase"
DEPLOYMENT_TYPE="${1:-docker}"
ENVIRONMENT="${2:-dev}"

# Logging functions
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Check dependencies
check_dependencies() {
    log_info "Checking dependencies..."
    
    if [[ "$DEPLOYMENT_TYPE" == "docker" ]]; then
        if ! command -v docker &> /dev/null; then
            log_error "Docker is not installed"
            exit 1
        fi
        
        if ! command -v docker-compose &> /dev/null; then
            log_error "Docker Compose is not installed"
            exit 1
        fi
        
        # Check Docker is running
        if ! docker info &> /dev/null; then
            log_error "Docker daemon is not running"
            exit 1
        fi
        
    elif [[ "$DEPLOYMENT_TYPE" == "k8s" ]] || [[ "$DEPLOYMENT_TYPE" == "kubernetes" ]]; then
        if ! command -v kubectl &> /dev/null; then
            log_error "kubectl is not installed"
            exit 1
        fi
        
        if ! command -v helm &> /dev/null; then
            log_error "Helm is not installed"
            exit 1
        fi
        
        # Check cluster connection
        if ! kubectl cluster-info &> /dev/null; then
            log_error "Cannot connect to Kubernetes cluster"
            exit 1
        fi
    fi
    
    log_success "Dependencies check passed"
}

# Generate secrets
generate_secrets() {
    log_info "Generating secrets..."
    
    local env_file="$SCRIPT_DIR/../docker/.env"
    
    if [[ -f "$env_file" ]]; then
        log_warning ".env file already exists. Skipping generation."
        return 0
    fi
    
    # Copy example file
    cp "$SCRIPT_DIR/../docker/.env.example" "$env_file"
    
    # Generate JWT secret
    JWT_SECRET=$(openssl rand -hex 32)
    sed -i "s/your-jwt-secret-key-here-32bytes-long/$JWT_SECRET/g" "$env_file"
    
    # Generate PostgreSQL password
    POSTGRES_PASSWORD=$(openssl rand -base64 32)
    sed -i "s/your-super-secret-and-long-postgres-password-here/$POSTGRES_PASSWORD/g" "$env_file"
    
    # Generate Realtime secret
    REALTIME_SECRET=$(openssl rand -base64 48)
    sed -i "s/your-realtime-secret-key-base-here-48bytes-long-base64-encoded/$REALTIME_SECRET/g" "$env_file"
    
    # Generate storage encryption key
    STORAGE_KEY=$(openssl rand -hex 32)
    sed -i "s/your-storage-encryption-key-here-32bytes/$STORAGE_KEY/g" "$env_file"
    
    # Generate logflare encryption key
    LOGFLARE_KEY=$(openssl rand -hex 32)
    sed -i "s/your-logflare-encryption-key-here/$LOGFLARE_KEY/g" "$env_file"
    
    log_success "Secrets generated in $env_file"
    log_warning "Please update the remaining values in .env file before deploying to production"
}

# Setup libcrux TLS certificates
setup_libcrux_tls() {
    log_info "Setting up libcrux TLS certificates..."
    
    local tls_dir="$SCRIPT_DIR/../docker/tls"
    mkdir -p "$tls_dir"
    
    # Generate CA key and certificate
    if [[ ! -f "$tls_dir/ca.crt" ]]; then
        openssl genrsa -out "$tls_dir/ca.key" 4096
        openssl req -new -x509 -days 3650 -key "$tls_dir/ca.key" -out "$tls_dir/ca.crt" \
            -subj "/C=US/ST=State/L=City/O=ARGUS Enterprise/OU=Security/CN=ARGUS CA"
        log_success "CA certificate generated"
    fi
    
    # Generate server certificate
    if [[ ! -f "$tls_dir/server.crt" ]]; then
        openssl genrsa -out "$tls_dir/server.key" 2048
        openssl req -new -key "$tls_dir/server.key" -out "$tls_dir/server.csr" \
            -subj "/C=US/ST=State/L=City/O=ARGUS Enterprise/OU=Database/CN=supabase-db"
        openssl x509 -req -in "$tls_dir/server.csr" -CA "$tls_dir/ca.crt" \
            -CAkey "$tls_dir/ca.key" -CAcreateserial -out "$tls_dir/server.crt" -days 365
        log_success "Server certificate generated"
    fi
    
    # Generate Kong certificate
    if [[ ! -f "$tls_dir/kong.crt" ]]; then
        openssl genrsa -out "$tls_dir/kong.key" 2048
        openssl req -new -key "$tls_dir/kong.key" -out "$tls_dir/kong.csr" \
            -subj "/C=US/ST=State/L=City/O=ARGUS Enterprise/OU=Gateway/CN=kong"
        openssl x509 -req -in "$tls_dir/kong.csr" -CA "$tls_dir/ca.crt" \
            -CAkey "$tls_dir/ca.key" -CAcreateserial -out "$tls_dir/kong.crt" -days 365
        log_success "Kong certificate generated"
    fi
    
    # Set proper permissions
    chmod 600 "$tls_dir"/*.key
    chmod 644 "$tls_dir"/*.crt
    
    log_success "TLS certificates configured"
}

# Deploy with Docker
deploy_docker() {
    log_info "Deploying Supabase with Docker..."
    
    cd "$SCRIPT_DIR/../docker"
    
    # Create volumes directories
    mkdir -p volumes/db volumes/storage volumes/functions
    
    # Generate secrets if needed
    generate_secrets
    
    # Setup TLS
    setup_libcrux_tls
    
    # Start services
    log_info "Starting services..."
    docker-compose up -d
    
    # Wait for database to be healthy
    log_info "Waiting for database to be ready..."
    until docker-compose exec -T db pg_isready -U postgres; do
        sleep 2
    done
    
    log_success "Supabase deployed successfully!"
    log_info "Studio Dashboard: http://localhost:8000"
    log_info "REST API: http://localhost:8000/rest/v1"
    log_info "Auth API: http://localhost:8000/auth/v1"
}

# Deploy with Kubernetes
deploy_kubernetes() {
    log_info "Deploying Supabase to Kubernetes..."
    
    cd "$SCRIPT_DIR/../kubernetes"
    
    # Update Helm dependencies
    helm dependency update
    
    # Create namespace
    kubectl create namespace "$PROJECT_NAME" --dry-run=client -o yaml | kubectl apply -f -
    
    # Generate secrets for Kubernetes
    log_info "Creating Kubernetes secrets..."
    
    kubectl create secret generic argus-jwt-secret \
        --from-literal=secret="$(openssl rand -hex 32)" \
        --namespace="$PROJECT_NAME" --dry-run=client -o yaml | kubectl apply -f -
    
    kubectl create secret generic argus-db-credentials \
        --from-literal=password="$(openssl rand -base64 32)" \
        --namespace="$PROJECT_NAME" --dry-run=client -o yaml | kubectl apply -f -
    
    # Choose values file based on environment
    local values_file="values.yaml"
    if [[ "$ENVIRONMENT" == "prod" ]] || [[ "$ENVIRONMENT" == "production" ]]; then
        values_file="values-production.yaml"
    fi
    
    # Deploy with Helm
    log_info "Installing Helm chart with $values_file..."
    helm upgrade --install "$PROJECT_NAME" . \
        --namespace "$PROJECT_NAME" \
        -f "$values_file" \
        --wait \
        --timeout 10m
    
    log_success "Supabase deployed to Kubernetes!"
    log_info "Namespace: $PROJECT_NAME"
    
    # Get service endpoint
    local service_ip=$(kubectl get svc "$PROJECT_NAME-kong" -n "$PROJECT_NAME" -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || echo "pending")
    if [[ "$service_ip" != "pending" ]]; then
        log_info "Service endpoint: http://$service_ip"
    fi
}

# Health check
health_check() {
    log_info "Running health checks..."
    
    local base_url="http://localhost:8000"
    if [[ "$DEPLOYMENT_TYPE" == "k8s" ]]; then
        base_url="http://$(kubectl get svc argus-supabase-kong -n argus-supabase -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || echo 'localhost:8000')"
    fi
    
    # Check services
    local services=("auth/v1/health" "rest/v1/" "realtime/v1/api/health" "storage/v1/status")
    
    for service in "${services[@]}"; do
        if curl -sf "${base_url}/${service}" > /dev/null 2>&1; then
            log_success "$service is healthy"
        else
            log_warning "$service health check failed"
        fi
    done
}

# Backup function
backup() {
    log_info "Creating backup..."
    
    local backup_dir="$SCRIPT_DIR/../backups/$(date +%Y%m%d_%H%M%S)"
    mkdir -p "$backup_dir"
    
    if [[ "$DEPLOYMENT_TYPE" == "docker" ]]; then
        cd "$SCRIPT_DIR/../docker"
        docker-compose exec -T db pg_dumpall -c -U postgres > "$backup_dir/db_dump.sql"
    else
        kubectl exec -n "$PROJECT_NAME" "$PROJECT_NAME-db-0" -- pg_dumpall -c -U postgres > "$backup_dir/db_dump.sql"
    fi
    
    log_success "Backup created at $backup_dir"
}

# Main function
main() {
    log_info "ARGUS Supabase Deployment Script"
    log_info "Deployment type: $DEPLOYMENT_TYPE"
    log_info "Environment: $ENVIRONMENT"
    
    check_dependencies
    
    case "$DEPLOYMENT_TYPE" in
        docker)
            deploy_docker
            ;;
        k8s|kubernetes)
            deploy_kubernetes
            ;;
        health)
            health_check
            ;;
        backup)
            backup
            ;;
        *)
            log_error "Unknown deployment type: $DEPLOYMENT_TYPE"
            log_info "Usage: $0 [docker|k8s|health|backup] [dev|staging|prod]"
            exit 1
            ;;
    esac
    
    log_success "Deployment complete!"
}

# Run main function
main "$@"
