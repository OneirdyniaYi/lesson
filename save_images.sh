#!/bin/bash
# ============================================================
# Lesson Plan Platform — Docker 镜像导出/导入脚本
# ============================================================
# 用途：
#   导出：将当前运行的 Docker 镜像保存为 tar 文件，方便离线部署
#   导入：在新服务器上从 tar 文件恢复镜像
#
# 使用方法：
#   chmod +x save_images.sh
#   ./save_images.sh save      # 导出所有镜像
#   ./save_images.sh load      # 导入所有镜像
#   ./save_images.sh save-all  # 导出镜像 + 打包整个项目
# ============================================================

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
IMAGES_DIR="$PROJECT_DIR/docker_images"

log_info()  { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }
log_step()  { echo -e "${BLUE}[STEP]${NC} $1"; }

# ── 获取后端镜像名称 ──────────────────────────────────────────
get_backend_image() {
    # Try to find the backend image from running containers or docker images
    local image_name=""

    # Method 1: from running container
    image_name=$(docker inspect lesson_plan_backend --format='{{.Config.Image}}' 2>/dev/null || true)

    # Method 2: from docker compose config
    if [ -z "$image_name" ]; then
        image_name=$(docker images --format '{{.Repository}}:{{.Tag}}' | grep -i "lesson.*plan.*backend\|lesson-plan.*backend" | head -1 || true)
    fi

    # Method 3: common naming patterns
    if [ -z "$image_name" ]; then
        image_name=$(docker images --format '{{.Repository}}:{{.Tag}}' | grep -i "backend" | head -1 || true)
    fi

    echo "$image_name"
}

# ── 导出镜像 ─────────────────────────────────────────────────
save_images() {
    log_step "开始导出 Docker 镜像..."

    mkdir -p "$IMAGES_DIR"

    # 1. Backend image (custom built)
    log_step "[1/4] 导出后端镜像..."
    BACKEND_IMAGE=$(get_backend_image)
    if [ -n "$BACKEND_IMAGE" ]; then
        docker save "$BACKEND_IMAGE" | gzip > "$IMAGES_DIR/backend.tar.gz"
        log_info "后端镜像已保存: backend.tar.gz ($(du -h "$IMAGES_DIR/backend.tar.gz" | cut -f1))"
    else
        log_warn "未找到后端镜像，尝试从 docker compose 构建后再导出..."
        cd "$PROJECT_DIR"
        docker compose --env-file .env.production build backend 2>/dev/null || docker-compose --env-file .env.production build backend
        BACKEND_IMAGE=$(get_backend_image)
        if [ -n "$BACKEND_IMAGE" ]; then
            docker save "$BACKEND_IMAGE" | gzip > "$IMAGES_DIR/backend.tar.gz"
            log_info "后端镜像已保存: backend.tar.gz ($(du -h "$IMAGES_DIR/backend.tar.gz" | cut -f1))"
        else
            log_error "无法找到后端镜像！请先运行 docker compose build"
            exit 1
        fi
    fi

    # 2. PostgreSQL
    log_step "[2/4] 导出 PostgreSQL 镜像..."
    docker save postgres:16-alpine | gzip > "$IMAGES_DIR/postgres.tar.gz"
    log_info "PostgreSQL 镜像已保存: postgres.tar.gz ($(du -h "$IMAGES_DIR/postgres.tar.gz" | cut -f1))"

    # 3. Redis
    log_step "[3/4] 导出 Redis 镜像..."
    docker save redis:7-alpine | gzip > "$IMAGES_DIR/redis.tar.gz"
    log_info "Redis 镜像已保存: redis.tar.gz ($(du -h "$IMAGES_DIR/redis.tar.gz" | cut -f1))"

    # 4. Nginx
    log_step "[4/4] 导出 Nginx 镜像..."
    docker save nginx:alpine | gzip > "$IMAGES_DIR/nginx.tar.gz"
    log_info "Nginx 镜像已保存: nginx.tar.gz ($(du -h "$IMAGES_DIR/nginx.tar.gz" | cut -f1))"

    # Save image metadata
    echo "BACKEND_IMAGE=$BACKEND_IMAGE" > "$IMAGES_DIR/image_info.txt"
    echo "POSTGRES_IMAGE=postgres:16-alpine" >> "$IMAGES_DIR/image_info.txt"
    echo "REDIS_IMAGE=redis:7-alpine" >> "$IMAGES_DIR/image_info.txt"
    echo "NGINX_IMAGE=nginx:alpine" >> "$IMAGES_DIR/image_info.txt"
    echo "EXPORT_DATE=$(date '+%Y-%m-%d %H:%M:%S')" >> "$IMAGES_DIR/image_info.txt"

    echo ""
    log_info "=========================================="
    log_info "  所有镜像导出完成！"
    log_info "=========================================="
    echo ""
    log_info "导出目录: $IMAGES_DIR"
    log_info "文件列表:"
    ls -lh "$IMAGES_DIR"/*.tar.gz
    echo ""
    TOTAL_SIZE=$(du -sh "$IMAGES_DIR" | cut -f1)
    log_info "总大小: $TOTAL_SIZE"
    echo ""
    log_info "将 docker_images/ 目录和项目文件一起复制到目标服务器即可。"
}

# ── 导入镜像 ─────────────────────────────────────────────────
load_images() {
    log_step "开始导入 Docker 镜像..."

    if [ ! -d "$IMAGES_DIR" ]; then
        log_error "未找到镜像目录: $IMAGES_DIR"
        log_error "请确保 docker_images/ 目录存在且包含导出的 tar.gz 文件"
        exit 1
    fi

    # 1. Backend
    if [ -f "$IMAGES_DIR/backend.tar.gz" ]; then
        log_step "[1/4] 导入后端镜像..."
        gunzip -c "$IMAGES_DIR/backend.tar.gz" | docker load
        log_info "后端镜像导入完成"
    else
        log_warn "未找到 backend.tar.gz，跳过（将在部署时自动构建）"
    fi

    # 2. PostgreSQL
    if [ -f "$IMAGES_DIR/postgres.tar.gz" ]; then
        log_step "[2/4] 导入 PostgreSQL 镜像..."
        gunzip -c "$IMAGES_DIR/postgres.tar.gz" | docker load
        log_info "PostgreSQL 镜像导入完成"
    else
        log_warn "未找到 postgres.tar.gz"
    fi

    # 3. Redis
    if [ -f "$IMAGES_DIR/redis.tar.gz" ]; then
        log_step "[3/4] 导入 Redis 镜像..."
        gunzip -c "$IMAGES_DIR/redis.tar.gz" | docker load
        log_info "Redis 镜像导入完成"
    else
        log_warn "未找到 redis.tar.gz"
    fi

    # 4. Nginx
    if [ -f "$IMAGES_DIR/nginx.tar.gz" ]; then
        log_step "[4/4] 导入 Nginx 镜像..."
        gunzip -c "$IMAGES_DIR/nginx.tar.gz" | docker load
        log_info "Nginx 镜像导入完成"
    else
        log_warn "未找到 nginx.tar.gz"
    fi

    echo ""
    log_info "=========================================="
    log_info "  所有镜像导入完成！"
    log_info "=========================================="
    echo ""
    log_info "已导入的镜像:"
    docker images | head -20
    echo ""
    log_info "下一步：运行 ./deploy.sh deploy 启动服务"
}

# ── 打包整个项目（镜像+代码） ─────────────────────────────────
save_all() {
    # First save images
    save_images

    TIMESTAMP=$(date +%Y%m%d_%H%M%S)
    PACKAGE_NAME="lesson-plan-platform_${TIMESTAMP}.tar.gz"

    log_step "正在打包整个项目（含镜像）..."

    cd "$PROJECT_DIR/.."
    tar czf "$PROJECT_DIR/$PACKAGE_NAME" \
        --exclude='lesson-plan-platform/.git' \
        --exclude='lesson-plan-platform/__pycache__' \
        --exclude='lesson-plan-platform/backend/__pycache__' \
        --exclude='lesson-plan-platform/backend/app/__pycache__' \
        --exclude='lesson-plan-platform/frontend/.dart_tool' \
        --exclude='lesson-plan-platform/frontend/build' \
        --exclude='lesson-plan-platform/backups' \
        "lesson-plan-platform/"

    echo ""
    log_info "=========================================="
    log_info "  完整部署包已生成！"
    log_info "=========================================="
    echo ""
    log_info "部署包: $PROJECT_DIR/$PACKAGE_NAME"
    log_info "大小: $(du -h "$PROJECT_DIR/$PACKAGE_NAME" | cut -f1)"
    echo ""
    log_info "使用方法："
    log_info "  1. 将 $PACKAGE_NAME 复制到目标服务器"
    log_info "  2. tar xzf $PACKAGE_NAME"
    log_info "  3. cd lesson-plan-platform"
    log_info "  4. ./save_images.sh load     # 导入镜像"
    log_info "  5. vi .env.production         # 修改配置"
    log_info "  6. ./deploy.sh deploy         # 启动服务"
}

# ── Main ─────────────────────────────────────────────────────
case "${1:-help}" in
    save)
        save_images
        ;;
    load)
        load_images
        ;;
    save-all)
        save_all
        ;;
    *)
        echo ""
        echo "教案管理平台 — Docker 镜像管理脚本"
        echo ""
        echo "用法: $0 {save|load|save-all}"
        echo ""
        echo "命令说明:"
        echo "  save      - 导出所有 Docker 镜像为 tar.gz 文件"
        echo "  load      - 从 tar.gz 文件导入 Docker 镜像"
        echo "  save-all  - 导出镜像 + 打包整个项目为一个部署包"
        echo ""
        echo "示例:"
        echo "  # 在当前服务器导出"
        echo "  ./save_images.sh save"
        echo ""
        echo "  # 在新服务器导入"
        echo "  ./save_images.sh load"
        echo "  ./deploy.sh deploy"
        echo ""
        exit 0
        ;;
esac
