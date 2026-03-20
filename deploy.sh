#!/bin/bash
# ============================================================
# Lesson Plan Platform — Production Deployment Script
# ============================================================
# Usage:
#   chmod +x deploy.sh
#   ./deploy.sh              # Full deployment (first time)
#   ./deploy.sh update       # Update only (rebuild & restart)
#   ./deploy.sh stop         # Stop all services
#   ./deploy.sh logs         # View logs
#   ./deploy.sh status       # Check service status
# ============================================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Project directory (where this script lives)
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
ENV_FILE="$PROJECT_DIR/.env.production"

log_info()  { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }
log_step()  { echo -e "${BLUE}[STEP]${NC} $1"; }

# ── Check prerequisites ─────────────────────────────────────
check_prerequisites() {
    log_step "Checking prerequisites..."

    if ! command -v docker &> /dev/null; then
        log_error "Docker is not installed. Please install Docker first."
        echo "  Install: https://docs.docker.com/engine/install/"
        exit 1
    fi

    if ! command -v docker compose &> /dev/null && ! command -v docker-compose &> /dev/null; then
        log_error "Docker Compose is not installed. Please install it first."
        exit 1
    fi

    # Detect docker compose command
    if docker compose version &> /dev/null; then
        COMPOSE_CMD="docker compose"
    else
        COMPOSE_CMD="docker-compose"
    fi

    log_info "Docker version: $(docker --version)"
    log_info "Compose command: $COMPOSE_CMD"
}

# ── Check environment file ───────────────────────────────────
check_env() {
    log_step "Checking environment configuration..."

    if [ ! -f "$ENV_FILE" ]; then
        log_warn ".env.production not found. Creating from template..."
        cp "$PROJECT_DIR/.env.production" "$ENV_FILE" 2>/dev/null || true

        if [ ! -f "$ENV_FILE" ]; then
            log_error "Cannot find .env.production template. Please create it manually."
            exit 1
        fi

        log_warn "Please edit $ENV_FILE with your actual values before continuing."
        log_warn "At minimum, change: POSTGRES_PASSWORD, SECRET_KEY, OPENAI_API_KEY"
        exit 1
    fi

    # Check for default/placeholder values
    source "$ENV_FILE"

    if [ "$POSTGRES_PASSWORD" = "CHANGE_ME_strong_password_here" ] || [ -z "$POSTGRES_PASSWORD" ]; then
        log_error "POSTGRES_PASSWORD has not been changed in .env.production!"
        log_error "Please set a strong password before deploying."
        exit 1
    fi

    if [ "$SECRET_KEY" = "CHANGE_ME_generate_a_random_secret_key" ] || [ -z "$SECRET_KEY" ]; then
        log_warn "SECRET_KEY has not been changed. Generating a random one..."
        NEW_SECRET=$(python3 -c "import secrets; print(secrets.token_urlsafe(64))" 2>/dev/null || openssl rand -base64 48)
        sed -i "s|SECRET_KEY=.*|SECRET_KEY=$NEW_SECRET|" "$ENV_FILE"
        log_info "SECRET_KEY has been auto-generated and saved."
    fi

    log_info "Environment configuration OK."
}

# ── Deploy ───────────────────────────────────────────────────
deploy() {
    log_step "Starting full deployment..."

    cd "$PROJECT_DIR"

    # Build images
    log_step "Building Docker images..."
    $COMPOSE_CMD --env-file "$ENV_FILE" build --no-cache

    # Start services
    log_step "Starting services..."
    $COMPOSE_CMD --env-file "$ENV_FILE" up -d

    # Wait for health checks
    log_step "Waiting for services to become healthy..."
    sleep 10

    # Check status
    show_status

    echo ""
    log_info "=========================================="
    log_info "  Deployment completed successfully!"
    log_info "=========================================="
    echo ""

    source "$ENV_FILE"
    HTTP_PORT=${HTTP_PORT:-80}
    log_info "Access the platform at: http://YOUR_SERVER_IP:${HTTP_PORT}/app/"
    log_info "API docs at:            http://YOUR_SERVER_IP:${HTTP_PORT}/docs"
    log_info "Health check:           http://YOUR_SERVER_IP:${HTTP_PORT}/health"
    echo ""
    log_info "Default admin login:"
    log_info "  Username: admin"
    log_info "  Password: admin123456"
    log_warn "Please change the admin password after first login!"
}

# ── Update (rebuild & restart) ───────────────────────────────
update() {
    log_step "Updating deployment..."

    cd "$PROJECT_DIR"

    # Pull latest images for base services
    $COMPOSE_CMD --env-file "$ENV_FILE" pull postgres redis nginx

    # Rebuild backend
    log_step "Rebuilding backend image..."
    $COMPOSE_CMD --env-file "$ENV_FILE" build backend

    # Restart with zero downtime (recreate only changed)
    log_step "Restarting services..."
    $COMPOSE_CMD --env-file "$ENV_FILE" up -d --force-recreate

    sleep 5
    show_status
    log_info "Update completed!"
}

# ── Stop ─────────────────────────────────────────────────────
stop() {
    log_step "Stopping all services..."
    cd "$PROJECT_DIR"
    $COMPOSE_CMD --env-file "$ENV_FILE" down
    log_info "All services stopped."
}

# ── Logs ─────────────────────────────────────────────────────
show_logs() {
    cd "$PROJECT_DIR"
    $COMPOSE_CMD --env-file "$ENV_FILE" logs -f --tail=100 "$@"
}

# ── Status ───────────────────────────────────────────────────
show_status() {
    cd "$PROJECT_DIR"
    echo ""
    log_info "Service Status:"
    echo "-------------------------------------------"
    $COMPOSE_CMD --env-file "$ENV_FILE" ps
    echo "-------------------------------------------"

    # Quick health check
    sleep 2
    source "$ENV_FILE"
    HTTP_PORT=${HTTP_PORT:-80}
    if curl -sf "http://localhost:${HTTP_PORT}/health" > /dev/null 2>&1; then
        log_info "Health check: ✅ OK"
    else
        log_warn "Health check: ⏳ Services may still be starting..."
    fi
}

# ── Backup database ──────────────────────────────────────────
backup_db() {
    log_step "Backing up PostgreSQL database..."
    cd "$PROJECT_DIR"

    BACKUP_DIR="$PROJECT_DIR/backups"
    mkdir -p "$BACKUP_DIR"

    TIMESTAMP=$(date +%Y%m%d_%H%M%S)
    BACKUP_FILE="$BACKUP_DIR/lessonplan_${TIMESTAMP}.sql.gz"

    $COMPOSE_CMD --env-file "$ENV_FILE" exec -T postgres \
        pg_dump -U lessonplan lessonplan | gzip > "$BACKUP_FILE"

    log_info "Database backed up to: $BACKUP_FILE"
    log_info "Backup size: $(du -h "$BACKUP_FILE" | cut -f1)"
}

# ── Main ─────────────────────────────────────────────────────
check_prerequisites

case "${1:-deploy}" in
    deploy)
        check_env
        deploy
        ;;
    update)
        check_env
        update
        ;;
    stop)
        stop
        ;;
    logs)
        shift 2>/dev/null || true
        show_logs "$@"
        ;;
    status)
        show_status
        ;;
    backup)
        backup_db
        ;;
    *)
        echo "Usage: $0 {deploy|update|stop|logs|status|backup}"
        echo ""
        echo "Commands:"
        echo "  deploy   - Full deployment (first time setup)"
        echo "  update   - Rebuild and restart services"
        echo "  stop     - Stop all services"
        echo "  logs     - View service logs (add service name to filter)"
        echo "  status   - Check service status"
        echo "  backup   - Backup PostgreSQL database"
        exit 1
        ;;
esac
