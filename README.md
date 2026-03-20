# 教案管理平台

基于 FastAPI + PostgreSQL + Redis 构建的教案管理系统后端，支持教材爬取、模板管理、AI 辅助生成教案、多格式导出（HTML/PDF/DOCX）。

## 🚀 技术栈

| 层级 | 技术 |
|------|------|
| Web 框架 | FastAPI 0.109 + Uvicorn |
| 数据库 ORM | SQLAlchemy 2.0 + Alembic |
| 数据库 | PostgreSQL 16 |
| 缓存/任务队列 | Redis 7 |
| 爬虫 | Playwright + BeautifulSoup4 |
| 格式导出 | python-docx + weasyprint + markdown2 |
| 鉴权 | JWT (python-jose + passlib/bcrypt) |
| AI 集成 | OpenAI SDK（兼容 OpenAI 格式的任意 API） |
| 部署 | Docker Compose + Nginx |

---

## 📂 项目结构

```
lesson-plan-platform/
├── backend/
│   ├── app/
│   │   ├── main.py              # FastAPI 入口 + 全局异常处理
│   │   ├── config.py            # 环境变量配置（pydantic-settings）
│   │   ├── database.py          # SQLAlchemy 引擎 + Session
│   │   ├── models/              # 数据库 ORM 模型
│   │   │   ├── user.py          # 用户表
│   │   │   ├── site_config.py   # 爬取网站配置
│   │   │   ├── material.py      # 教材内容
│   │   │   ├── template.py      # 教案模板
│   │   │   └── lesson_plan.py   # 教案文件
│   │   ├── schemas/             # Pydantic 请求/响应 schemas
│   │   ├── api/
│   │   │   ├── deps.py          # 依赖注入（get_db / get_current_user）
│   │   │   └── v1/              # v1 路由集合
│   │   ├── services/
│   │   │   ├── crawler.py       # Playwright 爬虫核心
│   │   │   ├── generator.py     # 模板填充 + AI 生成
│   │   │   ├── exporter.py      # HTML/PDF/DOCX 导出
│   │   │   └── ai_client.py     # AI 大模型统一接口
│   │   └── core/
│   │       ├── security.py      # JWT + bcrypt
│   │       └── exceptions.py    # 统一异常类
│   ├── alembic/                 # 数据库迁移
│   │   └── versions/
│   │       └── 001_initial.py   # 初始建表迁移
│   ├── requirements.txt
│   ├── Dockerfile
│   └── alembic.ini
├── nginx/
│   └── nginx.conf               # Nginx 反向代理配置
├── docker-compose.yml           # 生产部署
├── docker-compose.dev.yml       # 开发环境（热重载）
├── .env.example                 # 环境变量模板
└── README.md
```

---

## ⚡ 快速启动

### 方式一：Docker Compose（推荐）

```bash
# 1. 克隆/进入项目目录
cd lesson-plan-platform

# 2. 复制并配置环境变量
cp .env.example .env
# 编辑 .env，至少设置 SECRET_KEY 和 OPENAI_API_KEY

# 3. 启动所有服务（首次会构建镜像，耗时 3~5 分钟）
docker-compose up -d

# 4. 查看日志
docker-compose logs -f backend

# 5. 访问 API 文档
open http://localhost/docs
```

服务端口：
- `http://localhost` → Nginx 反向代理（推荐）
- `http://localhost:8000` → 直接访问 FastAPI（仅开发）
- `postgres:5432` → PostgreSQL
- `redis:6379` → Redis

### 方式二：开发模式（热重载）

```bash
# 启动开发环境（代码变更自动重载）
docker-compose -f docker-compose.dev.yml up -d

# 访问
open http://localhost:8000/docs
```

### 方式三：本地运行（不使用 Docker）

```bash
# 需要本地已有 PostgreSQL 和 Redis

cd backend

# 创建虚拟环境
python3.11 -m venv .venv
source .venv/bin/activate

# 安装依赖
pip install -r requirements.txt

# 安装 Playwright 浏览器
playwright install chromium

# 配置环境变量
cp ../.env.example .env
# 修改 DATABASE_URL 和 REDIS_URL 为本地地址

# 执行数据库迁移
alembic upgrade head

# 启动服务
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

---

## 🔑 首次使用

1. 注册管理员账号：

```bash
curl -X POST http://localhost/api/v1/auth/register \
  -H "Content-Type: application/json" \
  -d '{"email": "admin@example.com", "username": "admin", "password": "Admin123!"}'
```

2. 手动将该用户设为 admin（直接操作数据库，或通过另一个已有 admin 账号调用 API）：

```sql
UPDATE users SET role = 'admin' WHERE username = 'admin';
```

3. 登录获取 token：

```bash
curl -X POST http://localhost/api/v1/auth/login \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "username=admin&password=Admin123!"
```

---

## 📋 API 文档

启动后访问 **http://localhost/docs**（Swagger UI）或 **http://localhost/redoc**。

### API 概览

| 方法 | 路径 | 说明 | 权限 |
|------|------|------|------|
| POST | `/api/v1/auth/register` | 用户注册 | 公开 |
| POST | `/api/v1/auth/login` | 登录，返回 token | 公开 |
| POST | `/api/v1/auth/refresh` | 刷新 access token | 公开 |
| GET  | `/api/v1/auth/me` | 获取当前用户信息 | 登录 |
| GET  | `/api/v1/users` | 用户列表 | 管理员 |
| PUT  | `/api/v1/users/{id}/role` | 修改用户角色 | 管理员 |
| DELETE | `/api/v1/users/{id}` | 删除用户 | 管理员 |
| GET/POST | `/api/v1/site-configs` | 网站配置列表/创建 | 管理员 |
| GET/PUT/DELETE | `/api/v1/site-configs/{id}` | 网站配置详情/更新/删除 | 管理员 |
| POST | `/api/v1/site-configs/{id}/test` | 测试爬取预览 | 管理员 |
| POST | `/api/v1/crawler/start` | 启动爬取任务 | 管理员 |
| GET  | `/api/v1/crawler/jobs` | 爬取任务列表 | 管理员 |
| GET  | `/api/v1/crawler/jobs/{job_id}` | 爬取任务详情 | 管理员 |
| GET  | `/api/v1/materials` | 教材列表（含搜索/筛选） | 登录 |
| GET  | `/api/v1/materials/{id}` | 教材详情 | 登录 |
| DELETE | `/api/v1/materials/{id}` | 删除教材 | 管理员 |
| GET/POST | `/api/v1/templates` | 模板列表/创建 | 登录 |
| POST | `/api/v1/templates/upload` | 上传 .md/.docx 模板 | 登录 |
| GET/PUT/DELETE | `/api/v1/templates/{id}` | 模板详情/更新/删除 | 登录（本人/管理员） |
| GET/POST | `/api/v1/lesson-plans` | 教案列表/创建 | 登录 |
| GET/PUT/DELETE | `/api/v1/lesson-plans/{id}` | 教案详情/更新/删除 | 登录（本人/管理员） |
| POST | `/api/v1/lesson-plans/{id}/generate-ai` | AI 生成/重生成教案 | 登录 |
| GET  | `/api/v1/export/{id}/html` | 导出 HTML | 登录 |
| GET  | `/api/v1/export/{id}/pdf` | 导出 PDF | 登录 |
| GET  | `/api/v1/export/{id}/docx` | 导出 DOCX | 登录 |
| GET  | `/health` | 健康检查 | 公开 |

---

## 🤖 AI 配置

在 `.env` 中配置 AI provider：

### OpenAI
```env
AI_PROVIDER=openai
OPENAI_API_KEY=sk-xxxxx
OPENAI_BASE_URL=https://api.openai.com/v1
OPENAI_MODEL=gpt-4o
```

### 自定义兼容 API（如本地 Ollama、腾讯混元等）
```env
AI_PROVIDER=custom
OPENAI_API_KEY=your-api-key
OPENAI_BASE_URL=http://your-api-host/v1
OPENAI_MODEL=your-model-name
```

### Azure OpenAI
```env
AI_PROVIDER=azure_openai
AZURE_OPENAI_ENDPOINT=https://your-resource.openai.azure.com
AZURE_OPENAI_API_KEY=your-key
AZURE_OPENAI_API_VERSION=2024-02-15-preview
AZURE_OPENAI_DEPLOYMENT=your-deployment-name
```

---

## 🕷️ 爬虫配置

在管理后台创建 `site_config`，配置 CSS 选择器：

```json
{
  "title": "h1.chapter-title",
  "content": "div.content-body",
  "chapter": "nav.breadcrumb span:nth-child(2)",
  "section": "h2.section-title",
  "next_page": "a.next-page"
}
```

爬虫支持：
- **JS 渲染**：使用 Playwright headless Chromium
- **分页抓取**：自动跟随 `next_page` 选择器
- **频率限制**：每页间隔 1 秒
- **结果存储**：爬取内容转为 Markdown 存入 `materials` 表

---

## 📦 数据库迁移

```bash
# 在 backend/ 目录下执行

# 查看当前版本
alembic current

# 升级到最新
alembic upgrade head

# 降级一步
alembic downgrade -1

# 生成新迁移（自动检测模型变化）
alembic revision --autogenerate -m "描述变化"
```

---

## 🐳 生产部署注意事项

1. **修改 `SECRET_KEY`**：在 `.env` 中设置强随机密钥
2. **修改数据库密码**：修改 `docker-compose.yml` 中 postgres 密码
3. **HTTPS**：建议在 nginx 配置中添加 SSL 证书
4. **CORS**：生产环境将 `CORS_ORIGINS` 改为前端实际域名
5. **备份**：定期备份 `postgres_data` volume

```bash
# 备份数据库
docker exec lesson_plan_postgres pg_dump -U lessonplan lessonplan > backup.sql

# 恢复
docker exec -i lesson_plan_postgres psql -U lessonplan lessonplan < backup.sql
```

---

## 🛠️ 常用命令

```bash
# 查看服务状态
docker-compose ps

# 重启后端
docker-compose restart backend

# 查看后端日志
docker-compose logs -f backend

# 进入后端容器
docker exec -it lesson_plan_backend bash

# 停止所有服务
docker-compose down

# 停止并删除数据（慎用）
docker-compose down -v
```

---

## 📝 模板语法

模板使用 `{{变量名}}` 占位符：

```markdown
# {{subject}} 教案

**年级：** {{grade}}  
**课时：** {{duration}}

## 教学目标
{{objectives}}

## 教材内容
{{material_content}}

## 教学过程
...
```

`material_content` 是特殊变量，绑定 `material_id` 后自动注入教材内容。

---

*由 ⚡ 皮卡丘 构建 · 教案管理平台 v1.0.0*
