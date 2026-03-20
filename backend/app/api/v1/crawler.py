"""
crawler API - 去掉 Redis 依赖，改用内存字典存储 job 状态
"""
import uuid
from datetime import datetime
from typing import List, Optional, Dict
from fastapi import APIRouter, Depends, BackgroundTasks
from sqlalchemy.orm import Session

from app.api.deps import get_db, get_current_admin_user
from app.core.exceptions import NotFoundError
from app.models.site_config import SiteConfig
from app.models.user import User
from app.schemas.lesson_plan import CrawlerJobStatus
from app.services.crawler import CrawlerService
from app.database import SessionLocal as _SessionLocal

router = APIRouter()

# 内存存储 job 状态（服务重启会丢失，生产环境可换 DB）
_jobs: Dict[str, dict] = {}
_job_order: List[str] = []  # 保持顺序，最新在前


def _save_job(job: CrawlerJobStatus):
    _jobs[job.job_id] = job.model_dump()
    if job.job_id not in _job_order:
        _job_order.insert(0, job.job_id)
    # 只保留最近 100 条
    while len(_job_order) > 100:
        old_id = _job_order.pop()
        _jobs.pop(old_id, None)


def _get_job(job_id: str) -> Optional[CrawlerJobStatus]:
    data = _jobs.get(job_id)
    if not data:
        return None
    return CrawlerJobStatus(**data)


def _update_job(job_id: str, **kwargs):
    if job_id in _jobs:
        _jobs[job_id].update(kwargs)


async def _run_crawler_job(job_id: str, site_config_id: int):
    """Run the crawler job in the background with its own DB session."""
    import logging as _logging
    import sys
    import json as _json
    import traceback as _tb

    # Use root logger to guarantee output (named loggers may miss handlers
    # when uvicorn reconfigures logging after basicConfig).
    _log = _logging.getLogger("app.crawler.job")
    # Ensure this logger propagates to root and has at least one handler
    if not _log.handlers and not _log.parent:
        _log.addHandler(_logging.StreamHandler(sys.stderr))
    _log.setLevel(_logging.DEBUG)

    def _info(msg):
        _log.info(msg)
        print(f"INFO:     crawler.job - {msg}", file=sys.stderr, flush=True)

    def _error(msg, exc=None):
        _log.error(msg, exc_info=exc)
        print(f"ERROR:    crawler.job - {msg}", file=sys.stderr, flush=True)
        if exc:
            _tb.print_exc(file=sys.stderr)

    _info(f"[CrawlerJob {job_id}] Background task started for site_config_id={site_config_id}")
    _update_job(job_id, status="running", started_at=datetime.utcnow().isoformat())

    db = _SessionLocal()
    try:
        # Re-fetch config from DB using our own session
        config = db.query(SiteConfig).filter(SiteConfig.id == site_config_id).first()
        if not config:
            raise ValueError(f"SiteConfig {site_config_id} not found in DB")

        # Auto-fix: if base_url targets pointhouse.cn but selectors is
        # missing '_platform', patch it on-the-fly and persist to DB so
        # future runs don't need this fix again.
        selectors = config.selectors or {}
        if "pointhouse.cn" in (config.base_url or "") and selectors.get("_platform") != "pointhouse":
            _info(f"[CrawlerJob {job_id}] Auto-fixing: adding _platform='pointhouse' for {config.base_url}")
            selectors["_platform"] = "pointhouse"
            if "_api_base" not in selectors:
                selectors["_api_base"] = "https://www.pointhouse.cn"
            config.selectors = selectors
            from sqlalchemy.orm.attributes import flag_modified
            flag_modified(config, "selectors")
            db.commit()

        _info(
            f"[CrawlerJob {job_id}] Config loaded: name={config.name!r}, "
            f"base_url={config.base_url!r}, "
            f"platform={config.selectors.get('_platform', 'generic') if config.selectors else 'N/A'}"
        )

        crawler = CrawlerService()

        # JSON serializer that handles datetime objects
        def _json_default(obj):
            if hasattr(obj, 'isoformat'):
                return obj.isoformat()
            return str(obj)

        # Wrap the callback in a _FakeRedis so crawl_site's update_cb works correctly
        class _FakeRedis:
            def get(self, key):
                # Return current job state as JSON so update_cb's "if job_data:" passes
                job_data = _jobs.get(job_id)
                if job_data:
                    return _json.dumps(job_data, default=_json_default)
                return None

            def set(self, key, val, ex=None):
                try:
                    d = _json.loads(val)
                    _update_job(job_id, **{k: v for k, v in d.items() if k in ("crawled_pages", "saved_materials", "total_pages")})
                except Exception:
                    pass

        _info(f"[CrawlerJob {job_id}] Starting crawl_site...")
        saved = await crawler.crawl_site(config, db, job_id=job_id, redis=_FakeRedis(), key_prefix="")
        db.commit()
        _update_job(job_id, status="completed", saved_materials=saved, completed_at=datetime.utcnow().isoformat())
        _info(f"[CrawlerJob {job_id}] Completed successfully, saved={saved}")
    except Exception as e:
        _error(f"[CrawlerJob {job_id}] Failed with error: {e}", exc=e)
        try:
            db.rollback()
        except Exception:
            pass
        _update_job(job_id, status="failed", error=str(e), completed_at=datetime.utcnow().isoformat())
    finally:
        db.close()
        _info(f"[CrawlerJob {job_id}] Background task finished, DB session closed.")


@router.post("/start", response_model=CrawlerJobStatus, status_code=202)
async def start_crawler(
    site_config_id: int,
    background_tasks: BackgroundTasks,
    db: Session = Depends(get_db),
    _: User = Depends(get_current_admin_user),
):
    config = db.query(SiteConfig).filter(SiteConfig.id == site_config_id, SiteConfig.is_active == True).first()
    if not config:
        raise NotFoundError(f"Active site config {site_config_id} not found")

    job_id = str(uuid.uuid4())
    job = CrawlerJobStatus(job_id=job_id, site_config_id=site_config_id, status="pending")
    _save_job(job)
    # Pass only the site_config_id — the background task will re-fetch
    # the config from DB using its own session, avoiding stale/detached ORM issues.
    background_tasks.add_task(_run_crawler_job, job_id, site_config_id)
    return job


@router.get("/jobs", response_model=List[CrawlerJobStatus])
def list_crawler_jobs(_: User = Depends(get_current_admin_user)):
    return [CrawlerJobStatus(**_jobs[jid]) for jid in _job_order if jid in _jobs]


@router.get("/jobs/{job_id}", response_model=CrawlerJobStatus)
def get_crawler_job(job_id: str, _: User = Depends(get_current_admin_user)):
    job = _get_job(job_id)
    if not job:
        raise NotFoundError(f"Job {job_id} not found")
    return job
