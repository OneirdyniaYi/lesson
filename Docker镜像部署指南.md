# 教案管理平台 — Docker 镜像包部署指南

> **版本**：1.1.0  
> **最后更新**：2026年3月20日  
> **适用对象**：运维人员、系统管理员

---

## 目录

1. [概述](#1-概述)
2. [环境要求](#2-环境要求)
3. [镜像打包（源服务器）](#3-镜像打包源服务器)
4. [部署流程（目标服务器）](#4-部署流程目标服务器)
5. [配置说明](#5-配置说明)
6. [验证部署](#6-验证部署)
7. [日常运维](#7-日常运维)
8. [常见问题](#8-常见问题)
9. [附录](#9-附录)

---

## 1. 概述

### 1.1 什么是镜像包部署

镜像包部署是将 Docker 镜像导出为离线文件，传输到目标服务器后导入并启动的部署方式。适用于以下场景：

- 目标服务器**无法访问互联网**（内网/离线环境）
- 需要**快速复制**相同环境到多台服务器
- 避免在目标服务器上构建镜像（节省时间和资源）

### 1.2 系统架构

```
用户浏览器 ──→ Nginx(:80)
                 ├── /app/*      → 前端静态文件（HTML/JS/CSS）
                 ├── /api/*      → FastAPI 后端（API Server）
                 └── /docs       → API 文档（Swagger UI）
                 
后端服务连接：
  FastAPI → PostgreSQL (数据存储)
  FastAPI → Redis (缓存/任务状态)
```

### 1.3 包含的 Docker 镜像

| 镜像 | 说明 | 基础镜像 | 导出文件 |
|------|------|---------|---------|
| 后端应用 | FastAPI + Playwright + Alembic | python:3.11-slim | backend.tar.gz |
| PostgreSQL | 数据库 | postgres:16-alpine | postgres.tar.gz |
| Redis | 缓存 | redis:7-alpine | redis.tar.gz |
| Nginx | 反向代理 | nginx:alpine | nginx.tar.gz |

### 1.4 部署包目录结构

```
lesson-plan-platform/
├── docker-compose.yml          # Docker Compose 编排文件
├── .env.production             # 环境变量配置（需修改）
├── deploy.sh                   # 一键部署脚本
├── save_images.sh              # 镜像导出/导入脚本
├── docker_images/              # 导出的镜像文件（离线部署用）
│   ├── backend.tar.gz          # 后端应用镜像（约 1~2 GB）
│   ├── postgres.tar.gz         # PostgreSQL 镜像（约 100 MB）
│   ├── redis.tar.gz            # Redis 镜像（约 30 MB）
│   ├── nginx.tar.gz            # Nginx 镜像（约 40 MB）
│   └── image_info.txt          # 镜像元数据
├── backend/                    # 后端源代码
├── web/                        # 前端静态文件
├── nginx/
│   └── nginx.conf              # Nginx 配置文件
├── 操作手册.md                  # 管理员操作手册
├── 用户使用手册.md              # 教师用户手册
└── Docker镜像部署指南.md        # 本文档
```

---

## 2. 环境要求

### 2.1 硬件要求

| 项目 | 最低要求 | 推荐配置 |
|------|---------|---------|
| CPU | 2 核 | 4 核及以上 |
| 内存 | 4 GB | 8 GB 及以上 |
| 磁盘 | 20 GB | 50 GB 及以上（SSD） |

### 2.2 软件要求

| 软件 | 最低版本 | 检查命令 |
|------|---------|---------|
| 操作系统 | CentOS 7+ / Ubuntu 18.04+ / Debian 10+ | `cat /etc/os-release` |
| Docker | 20.10+ | `docker --version` |
| Docker Compose | V2 (推荐) 或 V1 (1.29+) | `docker compose version` |

### 2.3 安装 Docker（如未安装）

```bash
# ── 方法一：官方一键安装脚本（需联网） ──
curl -fsSL https://get.docker.com | bash -s docker

# 启动 Docker
sudo systemctl start docker
sudo systemctl enable docker

# ── 方法二：离线安装 ──
# 从有网络的机器下载离线包：https://download.docker.com/linux/static/stable/
# 解压后复制到 /usr/bin/，手动创建 systemd 服务文件
```

### 2.4 防火墙配置

```bash
# 开放 80 端口（HTTP）
sudo firewall-cmd --permanent --add-port=80/tcp
sudo firewall-cmd --reload

# 如使用 HTTPS，还需开放 443 端口
sudo firewall-cmd --permanent --add-port=443/tcp
sudo firewall-cmd --reload

# Ubuntu/Debian 使用 ufw
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
```

---

## 3. 镜像打包（源服务器）

在**已经正常运行**的服务器上执行以下操作，生成部署包。

### 3.1 方式一：仅导出镜像

适用于：目标服务器已有项目代码，仅需更新镜像。

```bash
cd /path/to/lesson-plan-platform

# 赋予脚本执行权限
chmod +x save_images.sh

# 导出所有镜像到 docker_images/ 目录
./save_images.sh save
```

输出示例：

```
[STEP] 开始导出 Docker 镜像...
[STEP] [1/4] 导出后端镜像...
[INFO] 后端镜像已保存: backend.tar.gz (1.5G)
[STEP] [2/4] 导出 PostgreSQL 镜像...
[INFO] PostgreSQL 镜像已保存: postgres.tar.gz (98M)
[STEP] [3/4] 导出 Redis 镜像...
[INFO] Redis 镜像已保存: redis.tar.gz (28M)
[STEP] [4/4] 导出 Nginx 镜像...
[INFO] Nginx 镜像已保存: nginx.tar.gz (41M)
[INFO] ==========================================
[INFO]   所有镜像导出完成！
[INFO] ==========================================
[INFO] 总大小: 1.7G
```

### 3.2 方式二：打包完整部署包（推荐）

适用于：目标服务器是**全新环境**，需要包含代码+镜像的完整部署包。

```bash
cd /path/to/lesson-plan-platform

chmod +x save_images.sh

# 导出镜像 + 打包整个项目
./save_images.sh save-all
```

将生成一个文件：`lesson-plan-platform_YYYYMMDD_HHMMSS.tar.gz`（约 1.7 GB）

### 3.3 传输到目标服务器

```bash
# 方式一：SCP 传输
scp lesson-plan-platform_*.tar.gz root@目标服务器IP:/opt/

# 方式二：如果是内网，使用 U 盘拷贝
# 将 tar.gz 文件拷贝到 U 盘，再从 U 盘复制到目标服务器的 /opt/ 目录

# 方式三：局域网内可用 rsync（支持断点续传）
rsync -avz --progress lesson-plan-platform_*.tar.gz root@目标服务器IP:/opt/
```

---

## 4. 部署流程（目标服务器）

### 4.1 完整部署流程（图解）

```
┌─────────────────────────────────────────────────────────────┐
│                    目标服务器部署流程                          │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  ① 解压部署包                                                │
│     tar xzf lesson-plan-platform_*.tar.gz                   │
│                          ↓                                  │
│  ② 导入 Docker 镜像                                         │
│     ./save_images.sh load                                   │
│                          ↓                                  │
│  ③ 修改配置文件                                              │
│     vi .env.production                                      │
│                          ↓                                  │
│  ④ 启动服务                                                  │
│     ./deploy.sh deploy                                      │
│                          ↓                                  │
│  ⑤ 验证部署                                                  │
│     curl http://localhost/health                            │
│     浏览器访问 http://服务器IP/app/                            │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

### 4.2 步骤一：解压部署包

```bash
# 进入存放目录
cd /opt

# 解压
tar xzf lesson-plan-platform_*.tar.gz

# 进入项目目录
cd lesson-plan-platform

# 赋予脚本执行权限
chmod +x deploy.sh save_images.sh
```

### 4.3 步骤二：导入 Docker 镜像

```bash
./save_images.sh load
```

输出示例：

```
[STEP] 开始导入 Docker 镜像...
[STEP] [1/4] 导入后端镜像...
Loaded image: lesson-plan-platform-backend:latest
[INFO] 后端镜像导入完成
[STEP] [2/4] 导入 PostgreSQL 镜像...
Loaded image: postgres:16-alpine
[INFO] PostgreSQL 镜像导入完成
[STEP] [3/4] 导入 Redis 镜像...
Loaded image: redis:7-alpine
[INFO] Redis 镜像导入完成
[STEP] [4/4] 导入 Nginx 镜像...
Loaded image: nginx:alpine
[INFO] Nginx 镜像导入完成
```

导入完成后可验证：

```bash
docker images
```

应看到以下 4 个镜像：

```
REPOSITORY                        TAG            SIZE
lesson-plan-platform-backend      latest         ~1.5GB
postgres                          16-alpine      ~230MB
redis                             7-alpine       ~30MB
nginx                             alpine         ~40MB
```

### 4.4 步骤三：修改配置文件

```bash
vi .env.production
```

**必须修改的配置项：**

```env
# ① 数据库密码（设置强密码）
#    ⚠️ 密码中不能包含 @ : / # ? [ ] 等 URL 特殊字符！
#    原因：密码会拼接到 DATABASE_URL 中，特殊字符会导致 URL 解析错误。
#    ❌ 错误示例：test1234@@（包含 @）
#    ✅ 正确示例：Test1234abc!Xyz（不含 URL 特殊字符）
POSTGRES_PASSWORD=你的强密码

# ② JWT 密钥（务必重新生成，不要使用默认值）
#    生成命令：python3 -c "import secrets; print(secrets.token_urlsafe(64))"
SECRET_KEY=重新生成的随机密钥

# ③ AI 服务配置（教案生成功能依赖此配置）
AI_PROVIDER=deepseek
OPENAI_API_KEY=sk-你的API密钥
OPENAI_BASE_URL=https://api.deepseek.com
OPENAI_MODEL=DeepSeek-V3.2

# ④ 可选：自定义端口（默认 80）
HTTP_PORT=80

# ⑤ 可选：Worker 数量（推荐：2 × CPU 核心数 + 1）
UVICORN_WORKERS=2
```

### 4.5 步骤四：启动服务

```bash
./deploy.sh deploy
```

脚本会自动执行以下操作：
1. ✅ 检查 Docker 环境
2. ✅ 检查配置文件
3. ✅ 启动所有容器（按依赖顺序：postgres → redis → backend → nginx）
4. ✅ 等待健康检查通过
5. ✅ 显示服务状态

成功输出示例：

```
[STEP] Checking prerequisites...
[INFO] Docker version: Docker version 24.0.7
[STEP] Checking environment configuration...
[INFO] Environment configuration OK.
[STEP] Starting services...
[INFO] ==========================================
[INFO]   Deployment completed successfully!
[INFO] ==========================================
[INFO] Access the platform at: http://YOUR_SERVER_IP:80/app/
[INFO] API docs at:            http://YOUR_SERVER_IP:80/docs
[INFO] Default admin login:
[INFO]   Username: admin
[INFO]   Password: admin123456
```

### 4.6 步骤五：验证部署

参见 [第 6 章 验证部署](#6-验证部署)。

---

## 5. 配置说明

### 5.1 完整配置项

| 变量名 | 说明 | 默认值 | 是否必改 |
|--------|------|--------|---------|
| `POSTGRES_PASSWORD` | PostgreSQL 密码（**不能含 URL 特殊字符**） | lessonplan123 | ⚠️ **必须** |
| `SECRET_KEY` | JWT 签名密钥 | (预设值) | ⚠️ **必须** |
| `OPENAI_API_KEY` | AI 接口密钥 | 无 | ⚠️ **必须** |
| `OPENAI_BASE_URL` | AI 接口地址 | https://api.deepseek.com | 按需 |
| `OPENAI_MODEL` | AI 模型名 | DeepSeek-V3.2 | 按需 |
| `AI_PROVIDER` | AI 提供商 | deepseek | 按需 |
| `HTTP_PORT` | Nginx 对外端口 | 80 | 可选 |
| `UVICORN_WORKERS` | 后端 Worker 数 | 2 | 可选 |
| `ACCESS_TOKEN_EXPIRE_MINUTES` | Token 有效期（分钟） | 60 | 可选 |
| `REFRESH_TOKEN_EXPIRE_DAYS` | 刷新Token有效期（天） | 7 | 可选 |
| `CORS_ORIGINS_STR` | 跨域白名单 | * | 生产建议限制 |
| `DEBUG` | 调试模式 | false | 生产保持 false |

### 5.2 Docker 容器说明

| 容器名 | 镜像 | 端口 | 说明 |
|--------|------|------|------|
| lesson_plan_backend | 自建镜像 | 8000 (内部) | FastAPI 后端 + Alembic 迁移 + Playwright |
| lesson_plan_postgres | postgres:16-alpine | 5432 (内部) | PostgreSQL 数据库 |
| lesson_plan_redis | redis:7-alpine | 6379 (内部) | Redis 缓存 |
| lesson_plan_nginx | nginx:alpine | 80 (对外) | 反向代理 + 前端静态文件 |

> 除 Nginx 的 80 端口外，其他容器端口**仅在 Docker 内网通信**，不暴露给外部。

### 5.3 数据卷说明

| 卷名 | 容器挂载路径 | 说明 |
|------|-------------|------|
| postgres_data | /var/lib/postgresql/data | 数据库持久化存储 |
| redis_data | /data | Redis 持久化存储 |
| app_data | /app/data | 应用数据（爬虫缓存、导出文件等） |

---

## 6. 验证部署

### 6.1 检查容器状态

```bash
./deploy.sh status
```

正常状态应为：

```
NAME                   IMAGE               STATUS              PORTS
lesson_plan_nginx      nginx:alpine        Up X minutes        0.0.0.0:80->80/tcp
lesson_plan_backend    ...                 Up X minutes        8000/tcp
lesson_plan_postgres   postgres:16-alpine  Up X minutes (healthy)  
lesson_plan_redis      redis:7-alpine      Up X minutes (healthy)  
```

> ⚠️ 所有容器状态应为 `Up`。如有 `Restarting`，请参阅 [第 8 章 常见问题](#8-常见问题)。

### 6.2 健康检查

```bash
curl http://localhost/health
```

正常响应：

```json
{"status": "ok"}
```

### 6.3 访问页面

| 地址 | 说明 |
|------|------|
| `http://服务器IP/app/` | 前端页面 |
| `http://服务器IP/docs` | API 文档 |
| `http://服务器IP/health` | 健康检查接口 |

### 6.4 登录测试

- 访问 `http://服务器IP/app/`
- 使用默认管理员账号登录：
  - **用户名**：`admin`
  - **密码**：`admin123456`
- ⚠️ **登录后请立即修改管理员密码**

---

## 7. 日常运维

### 7.1 常用命令速查

```bash
# 查看服务状态
./deploy.sh status

# 查看日志（所有服务）
./deploy.sh logs

# 查看某个服务的日志
./deploy.sh logs backend
./deploy.sh logs postgres
./deploy.sh logs nginx

# 停止所有服务
./deploy.sh stop

# 重启所有服务
./deploy.sh stop && ./deploy.sh deploy

# 仅重启某个容器
docker restart lesson_plan_backend
docker restart lesson_plan_nginx

# 备份数据库
./deploy.sh backup
# 备份文件保存在 backups/ 目录下
```

### 7.2 数据备份与恢复

#### 备份数据库

```bash
# 方式一：使用部署脚本
./deploy.sh backup

# 方式二：手动备份
docker exec lesson_plan_postgres \
  pg_dump -U lessonplan lessonplan | gzip > backup_$(date +%Y%m%d).sql.gz
```

#### 恢复数据库

```bash
# 从备份文件恢复
gunzip -c backup_20260320.sql.gz | \
  docker exec -i lesson_plan_postgres \
  psql -U lessonplan -d lessonplan
```

#### 备份所有数据卷

```bash
# 停止服务
./deploy.sh stop

# 备份数据卷
docker run --rm -v lesson-plan-platform_postgres_data:/data -v $(pwd):/backup \
  alpine tar czf /backup/postgres_data_backup.tar.gz -C /data .

docker run --rm -v lesson-plan-platform_redis_data:/data -v $(pwd):/backup \
  alpine tar czf /backup/redis_data_backup.tar.gz -C /data .

# 重新启动
./deploy.sh deploy
```

### 7.3 更新部署

当有新版本的镜像包时：

```bash
# ① 备份数据库（重要！）
./deploy.sh backup

# ② 停止旧服务
./deploy.sh stop

# ③ 导入新镜像
./save_images.sh load

# ④ 重新启动（数据会保留）
./deploy.sh deploy
```

### 7.4 清除并重新部署

如需完全重置（**会清除所有数据**）：

```bash
# ⚠️ 危险操作！会删除所有数据！
# 停止服务并清除数据卷
docker compose --env-file .env.production down -v

# 重新启动
./deploy.sh deploy
```

---

## 8. 常见问题

### Q1: 后端容器不断重启（Restarting）

**查看日志定位原因：**

```bash
docker logs lesson_plan_backend --tail 200
```

**常见原因及修复：**

| 日志关键词 | 原因 | 修复方法 |
|-----------|------|---------|
| `socket "@@postgres/.s.PGSQL.5432"` | 密码含 `@` 等 URL 特殊字符 | 修改 `.env.production` 中密码，然后 `docker compose down -v` 重建 |
| `FATAL: password authentication failed` | 密码不匹配 | 修改密码后 `docker compose down -v` 清除旧数据卷重建 |
| `IndentationError: unexpected indent` | Python 代码缩进错误 | 检查代码文件，确保使用最新版本 |
| `datetime('now')` | SQLite 语法不兼容 PostgreSQL | 确保使用最新代码（已修复为 `now()`） |
| `Connection refused` | PostgreSQL 未就绪 | 等待片刻后重试，或检查 postgres 容器状态 |

### Q2: 访问 /app/ 返回 Nginx 404

**原因：** nginx 配置或文件挂载路径有误。

**检查方法：**

```bash
# 确认 web 目录下有 index.html
ls -la web/index.html

# 进入 nginx 容器确认文件存在
docker exec lesson_plan_nginx ls -la /usr/share/nginx/html/app/

# 确认 nginx 配置正确（使用 root 而非 alias）
docker exec lesson_plan_nginx cat /etc/nginx/conf.d/default.conf | grep -A5 "location /app/"
```

> nginx 配置中 `/app/` 使用的是 `root /usr/share/nginx/html` 指令（非 alias），docker-compose 中挂载路径为 `./web:/usr/share/nginx/html/app:ro`。

### Q3: 启动时报 "duplicate key" 错误（admin 用户）

**这不是严重错误，服务正常运行。**

原因：多个 Worker 进程并发启动，同时尝试创建默认 admin 用户，第一个成功，后续的触发唯一约束冲突。系统已做异常处理，可以忽略。

### Q4: 导入镜像时报 "No such image" 或镜像名不匹配

```bash
# 查看导入后的镜像列表
docker images

# 如果后端镜像名称不匹配，手动重新 tag
docker tag <导入的镜像ID> lesson-plan-platform-backend:latest
```

### Q5: 磁盘空间不足

```bash
# 查看 Docker 占用的磁盘空间
docker system df

# 清理无用的镜像、容器、卷
docker system prune -a --volumes

# ⚠️ 注意：以上命令会清理所有未使用的资源，请确保不会误删
```

### Q6: 如何修改访问端口

修改 `.env.production` 中的 `HTTP_PORT`：

```env
HTTP_PORT=8080
```

然后重启：

```bash
./deploy.sh stop
./deploy.sh deploy
```

### Q7: 如何配置 HTTPS

1. 准备 SSL 证书文件（`cert.pem` 和 `key.pem`）
2. 将证书放入 `nginx/ssl/` 目录
3. 修改 `docker-compose.yml`，取消 443 端口和 ssl 挂载的注释
4. 修改 `nginx/nginx.conf`，添加 SSL 配置
5. 重新部署

### Q8: AI 生成教案功能不可用

```bash
# 检查 AI 配置
grep "OPENAI" .env.production

# 确保以下配置正确：
# - OPENAI_API_KEY 已填写有效的 API Key
# - OPENAI_BASE_URL 地址可从服务器访问
# - OPENAI_MODEL 模型名称正确
```

---

## 9. 附录

### 9.1 脚本命令参考

#### deploy.sh

```
用法: ./deploy.sh {deploy|update|stop|logs|status|backup}

命令：
  deploy   - 首次完整部署
  update   - 重新构建并重启服务
  stop     - 停止所有服务
  logs     - 查看日志（可指定服务名）
  status   - 查看服务状态
  backup   - 备份 PostgreSQL 数据库
```

#### save_images.sh

```
用法: ./save_images.sh {save|load|save-all}

命令：
  save      - 导出所有 Docker 镜像为 tar.gz
  load      - 从 tar.gz 导入 Docker 镜像
  save-all  - 导出镜像 + 打包整个项目为一个部署包
```

### 9.2 端口占用检查

```bash
# 检查 80 端口是否被占用
ss -tlnp | grep :80

# 如被占用，找到占用进程
lsof -i :80

# 停止占用进程（例如 Apache）
sudo systemctl stop apache2
sudo systemctl stop httpd
```

### 9.3 Docker 常用命令

```bash
# 查看运行中的容器
docker ps

# 查看所有容器（包括停止的）
docker ps -a

# 进入容器内部
docker exec -it lesson_plan_backend bash
docker exec -it lesson_plan_postgres psql -U lessonplan -d lessonplan

# 查看容器日志
docker logs lesson_plan_backend --tail 100 -f

# 查看镜像列表
docker images

# 查看磁盘使用
docker system df
```

### 9.4 一键部署速查（5 步完成）

```bash
# ① 解压
tar xzf lesson-plan-platform_*.tar.gz && cd lesson-plan-platform

# ② 导入镜像
chmod +x save_images.sh deploy.sh && ./save_images.sh load

# ③ 改配置（至少改密码和 API Key）
vi .env.production

# ④ 启动
./deploy.sh deploy

# ⑤ 验证
curl http://localhost/health
# 浏览器打开 http://服务器IP/app/
# 登录：admin / admin123456
```

---

> 📄 **相关文档**
> - [操作手册.md](./操作手册.md) — 管理员完整操作手册
> - [用户使用手册.md](./用户使用手册.md) — 教师用户使用指南
