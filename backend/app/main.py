from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse, FileResponse, Response
from fastapi.exceptions import RequestValidationError
from fastapi.staticfiles import StaticFiles
from starlette.exceptions import HTTPException as StarletteHTTPException
from starlette.middleware.base import BaseHTTPMiddleware
import logging
import os

from app.config import settings
from app.api.v1.router import api_router
from app.database import SessionLocal
from app.models.user import User, UserRole
from app.core.security import get_password_hash

# ── 日志配置 ─────────────────────────────────────────────────────────────────
# force=True ensures our config takes effect even if uvicorn already
# configured the root logger before our module was imported.
logging.basicConfig(
    level=logging.INFO,
    format="%(levelname)s:     %(name)s - %(message)s",
    force=True,
)

app = FastAPI(
    title=settings.APP_NAME,
    version=settings.APP_VERSION,
    description="教案管理平台 API — 支持教材爬取、模板管理、AI生成教案、多格式导出",
    docs_url="/docs",
    redoc_url="/redoc",
    openapi_url="/openapi.json",
)

# ── CORS ──────────────────────────────────────────────────────────────────────
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.CORS_ORIGINS,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# ── 静态资源不缓存（开发期，避免 JS/CSS 更新后浏览器仍用旧版本）─────────────────
class NoCacheStaticMiddleware(BaseHTTPMiddleware):
    async def dispatch(self, request: Request, call_next):
        response = await call_next(request)
        path = request.url.path
        if path.startswith("/app/") and any(path.endswith(ext) for ext in (".js", ".css", ".html")):
            response.headers["Cache-Control"] = "no-cache, no-store, must-revalidate"
            response.headers["Pragma"] = "no-cache"
            response.headers["Expires"] = "0"
        return response

app.add_middleware(NoCacheStaticMiddleware)

# ── Exception Handlers ────────────────────────────────────────────────────────

@app.exception_handler(StarletteHTTPException)
async def http_exception_handler(request: Request, exc: StarletteHTTPException):
    return JSONResponse(
        status_code=exc.status_code,
        content={"detail": exc.detail},
    )


@app.exception_handler(RequestValidationError)
async def validation_exception_handler(request: Request, exc: RequestValidationError):
    return JSONResponse(
        status_code=422,
        content={"detail": exc.errors(), "body": str(exc.body) if hasattr(exc, "body") else None},
    )


@app.exception_handler(Exception)
async def unhandled_exception_handler(request: Request, exc: Exception):
    return JSONResponse(
        status_code=500,
        content={"detail": f"Internal server error: {str(exc)}"},
    )


# ── Routes ────────────────────────────────────────────────────────────────────
app.include_router(api_router, prefix="/api/v1")


@app.on_event("startup")
def run_db_migrations():
    """Auto-run Alembic migrations on startup to keep DB schema in sync."""
    try:
        from alembic.config import Config
        from alembic import command
        from sqlalchemy import inspect, text
        from app.database import engine

        alembic_cfg = Config(
            os.path.join(os.path.dirname(__file__), "..", "alembic.ini")
        )
        alembic_cfg.set_main_option(
            "script_location",
            os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "alembic"))
        )
        alembic_cfg.set_main_option("sqlalchemy.url", settings.DATABASE_URL)

        inspector = inspect(engine)
        existing_tables = inspector.get_table_names()
        has_app_tables = "users" in existing_tables
        has_alembic_version = "alembic_version" in existing_tables

        # Determine if alembic_version has valid content
        has_valid_version = False
        if has_alembic_version:
            with engine.connect() as conn:
                result = conn.execute(text("SELECT COUNT(*) FROM alembic_version"))
                has_valid_version = result.scalar() > 0

        if has_app_tables and not has_valid_version:
            # DB was created outside Alembic (via create_all or prior setup).
            # Detect which migration the actual schema matches, stamp there,
            # then upgrade to pick up any remaining migrations.
            logging.info(
                "Existing DB detected without valid alembic version. "
                "Detecting actual schema level..."
            )
            stamp_rev = _detect_schema_revision(inspector)
            logging.info(f"Detected schema matches revision: {stamp_rev}")
            command.stamp(alembic_cfg, stamp_rev)
            logging.info(f"Stamped DB to {stamp_rev}. Running remaining upgrades...")
            command.upgrade(alembic_cfg, "head")
            logging.info("Database migrations applied successfully.")
        elif has_valid_version:
            # Normal case: alembic tracks the version, just upgrade.
            command.upgrade(alembic_cfg, "head")
            logging.info("Database migrations applied successfully.")
        else:
            # Fresh DB — run all migrations from scratch.
            command.upgrade(alembic_cfg, "head")
            logging.info("Database migrations applied successfully (fresh DB).")

        # Post-migration integrity check: fix schema drift caused by
        # previous incorrect stamp-to-head (version says 003 but column
        # was never actually added).
        _fix_schema_drift(engine)
    except Exception as e:
        logging.error(f"Failed to run database migrations: {e}")
        logging.warning(
            "Falling back to create_all for any missing tables/columns..."
        )
        try:
            from app.database import engine, Base
            from app.models import user, site_config, material, template, lesson_plan  # noqa: F401
            Base.metadata.create_all(bind=engine)
            logging.info("Fallback create_all completed.")
            # Also fix any missing columns that create_all can't add
            # to existing tables.
            _fix_schema_drift(engine)
        except Exception as e2:
            logging.error(f"Fallback create_all also failed: {e2}")


def _detect_schema_revision(inspector) -> str:
    """
    Inspect the actual database schema and return the Alembic revision ID
    that best matches the current state. This lets us stamp correctly
    instead of blindly stamping to head (which would skip real migrations).

    Migration chain:
      001_initial       — creates users, site_configs, materials, templates, lesson_plans
      002_media_assets  — creates media_assets table
      003_add_raw_json  — adds raw_json column to materials
      004_add_material_ids — adds material_ids column to lesson_plans
    """
    existing_tables = inspector.get_table_names()

    # Check 004: lesson_plans.material_ids column exists?
    has_material_ids = False
    if "lesson_plans" in existing_tables:
        lp_cols = [c["name"] for c in inspector.get_columns("lesson_plans")]
        has_material_ids = "material_ids" in lp_cols

    # Check 003: materials.raw_json column exists?
    has_raw_json = False
    if "materials" in existing_tables:
        mat_cols = [c["name"] for c in inspector.get_columns("materials")]
        has_raw_json = "raw_json" in mat_cols

    # Check 002: media_assets table exists?
    has_media_assets = "media_assets" in existing_tables

    if has_material_ids:
        return "004_add_material_ids"  # schema is fully up-to-date
    elif has_raw_json:
        return "003_add_raw_json"   # need 004
    elif has_media_assets:
        return "002_media_assets"   # need 003 + 004
    elif "users" in existing_tables:
        return "001_initial"        # need 002 + 003 + 004
    else:
        return "base"               # need all migrations


def _fix_schema_drift(engine):
    """
    Fix schema drift: alembic_version may claim a migration was applied
    (due to a previous incorrect stamp-to-head) but the actual DDL change
    was never executed.  This checks for known columns and adds them if missing.
    """
    from sqlalchemy import inspect, text

    inspector = inspect(engine)
    existing_tables = inspector.get_table_names()

    fixes_applied = []

    # Fix 003: materials.raw_json column
    if "materials" in existing_tables:
        mat_cols = [c["name"] for c in inspector.get_columns("materials")]
        if "raw_json" not in mat_cols:
            logging.warning(
                "[Schema Fix] Column 'raw_json' missing from 'materials' table. Adding..."
            )
            try:
                with engine.begin() as conn:
                    conn.execute(text(
                        "ALTER TABLE materials ADD COLUMN raw_json JSON"
                    ))
                fixes_applied.append("materials.raw_json")
                logging.info("[Schema Fix] Column 'raw_json' added successfully.")
            except Exception as e:
                logging.error(f"[Schema Fix] Failed to add raw_json column: {e}")

    # Fix 004: lesson_plans.material_ids column
    if "lesson_plans" in existing_tables:
        lp_cols = [c["name"] for c in inspector.get_columns("lesson_plans")]
        if "material_ids" not in lp_cols:
            logging.warning(
                "[Schema Fix] Column 'material_ids' missing from 'lesson_plans' table. Adding..."
            )
            try:
                with engine.begin() as conn:
                    conn.execute(text(
                        "ALTER TABLE lesson_plans ADD COLUMN material_ids JSON"
                    ))
                fixes_applied.append("lesson_plans.material_ids")
                logging.info("[Schema Fix] Column 'material_ids' added successfully.")
            except Exception as e:
                logging.error(f"[Schema Fix] Failed to add material_ids column: {e}")

    # Fix 002: media_assets table
    if "media_assets" not in existing_tables:
        logging.warning(
            "[Schema Fix] Table 'media_assets' missing. Creating..."
        )
        try:
            with engine.begin() as conn:
                conn.execute(text("""
                    CREATE TABLE IF NOT EXISTS media_assets (
                        id SERIAL PRIMARY KEY,
                        material_id INTEGER NOT NULL REFERENCES materials(id),
                        type VARCHAR(20) NOT NULL,
                        original_url VARCHAR(2048) NOT NULL,
                        local_path VARCHAR(500),
                        file_size INTEGER,
                        mime_type VARCHAR(100),
                        status VARCHAR(20) NOT NULL DEFAULT 'pending',
                        created_at TIMESTAMP WITH TIME ZONE DEFAULT now()
                    )
                """))
            fixes_applied.append("media_assets table")
            logging.info("[Schema Fix] Table 'media_assets' created successfully.")
        except Exception as e:
            logging.error(f"[Schema Fix] Failed to create media_assets table: {e}")

    if fixes_applied:
        logging.info(f"[Schema Fix] All fixes applied: {', '.join(fixes_applied)}")
    else:
        logging.info("[Schema Fix] No schema drift detected.")


@app.on_event("startup")
def create_default_admin():
    """Auto-create default admin account on first startup if no admin exists."""
    db = SessionLocal()
    try:
        admin = db.query(User).filter(User.role == UserRole.admin).first()
        if admin is None:
            # Check if username/email already exists as a regular user
            existing = db.query(User).filter(
                (User.username == settings.DEFAULT_ADMIN_USERNAME)
                | (User.email == settings.DEFAULT_ADMIN_EMAIL)
            ).first()
            if existing:
                # Promote existing user to admin
                existing.role = UserRole.admin
                db.commit()
                logging.info(
                    f"Promoted existing user '{existing.username}' to admin."
                )
            else:
                # Create new admin user
                admin_user = User(
                    email=settings.DEFAULT_ADMIN_EMAIL,
                    username=settings.DEFAULT_ADMIN_USERNAME,
                    hashed_password=get_password_hash(
                        settings.DEFAULT_ADMIN_PASSWORD
                    ),
                    role=UserRole.admin,
                )
                db.add(admin_user)
                try:
                    db.commit()
                    logging.info(
                        f"Default admin account created: "
                        f"username='{settings.DEFAULT_ADMIN_USERNAME}', "
                        f"password='{settings.DEFAULT_ADMIN_PASSWORD}'"
                    )
                except Exception:
                    # Another worker process may have created the admin
                    # concurrently — this is harmless, just roll back.
                    db.rollback()
                    logging.info(
                        "Default admin already created by another process."
                    )
        else:
            logging.info(f"Admin account already exists: '{admin.username}'")
    except Exception as e:
        logging.error(f"Failed to create default admin: {e}")
    finally:
        db.close()


@app.on_event("startup")
def fix_pointhouse_site_configs():
    """
    Auto-fix site_configs that target pointhouse.cn but are missing the
    '_platform' field in selectors. Without '_platform': 'pointhouse',
    the crawler falls back to Playwright mode and cannot extract content
    from this SPA site.
    """
    from app.models.site_config import SiteConfig as SiteConfigModel
    db = SessionLocal()
    try:
        configs = db.query(SiteConfigModel).filter(
            SiteConfigModel.base_url.contains("pointhouse.cn")
        ).all()
        for cfg in configs:
            selectors = cfg.selectors or {}
            if selectors.get("_platform") == "pointhouse":
                continue  # Already correct
            # This config targets pointhouse but is missing _platform
            logging.warning(
                f"[Startup Fix] site_config id={cfg.id} targets pointhouse.cn "
                f"but missing '_platform' field. Fixing..."
            )
            selectors["_platform"] = "pointhouse"
            if "_api_base" not in selectors:
                selectors["_api_base"] = "https://www.pointhouse.cn"
            cfg.selectors = selectors
            # Force SQLAlchemy to detect the change on JSON column
            from sqlalchemy.orm.attributes import flag_modified
            flag_modified(cfg, "selectors")
            db.commit()
            logging.info(
                f"[Startup Fix] site_config id={cfg.id} fixed: "
                f"selectors now includes _platform='pointhouse'"
            )
    except Exception as e:
        logging.error(f"[Startup Fix] Failed to fix site_configs: {e}")
    finally:
        db.close()


@app.get("/health", tags=["health"])
def health_check():
    """Health check endpoint."""
    return {"status": "ok", "version": settings.APP_VERSION}


@app.get("/", tags=["root"])
def root():
    return {
        "name": settings.APP_NAME,
        "version": settings.APP_VERSION,
        "docs": "/docs",
        "health": "/health",
        "ui":"/app"
    }


# ── Static Frontend ───────────────────────────────────────────────────────────
# Serve HTML frontend under /app — works both via nginx proxy and direct port access
_WEB_DIR = os.path.join(os.path.dirname(__file__), "..", "..", "web")
_WEB_DIR = os.path.abspath(_WEB_DIR)

if os.path.isdir(_WEB_DIR):
    app.mount("/app", StaticFiles(directory=_WEB_DIR, html=True), name="frontend")
