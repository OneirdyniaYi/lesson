from typing import List, Optional
from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.api.deps import get_db, get_current_admin_user
from app.core.exceptions import NotFoundError
from app.models.site_config import SiteConfig
from app.models.user import User
from app.schemas.site_config import (
    SiteConfigCreate,
    SiteConfigUpdate,
    SiteConfigResponse,
    SiteConfigTestResult,
)
from app.services.crawler import CrawlerService

router = APIRouter()


@router.get("", response_model=List[SiteConfigResponse])
def list_site_configs(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    db: Session = Depends(get_db),
    _: User = Depends(get_current_admin_user),
):
    """List all site configs. Admin only."""
    configs = (
        db.query(SiteConfig)
        .offset((page - 1) * page_size)
        .limit(page_size)
        .all()
    )
    return configs


@router.post("", response_model=SiteConfigResponse, status_code=201)
def create_site_config(
    config_in: SiteConfigCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_admin_user),
):
    """Create a new site config. Admin only."""
    config = SiteConfig(
        name=config_in.name,
        base_url=config_in.base_url,
        description=config_in.description,
        selectors=config_in.selectors,
        is_active=config_in.is_active,
        created_by=current_user.id,
    )
    db.add(config)
    db.commit()
    db.refresh(config)
    return config


@router.get("/{config_id}", response_model=SiteConfigResponse)
def get_site_config(
    config_id: int,
    db: Session = Depends(get_db),
    _: User = Depends(get_current_admin_user),
):
    """Get a specific site config. Admin only."""
    config = db.query(SiteConfig).filter(SiteConfig.id == config_id).first()
    if not config:
        raise NotFoundError(f"Site config {config_id} not found")
    return config


@router.put("/{config_id}", response_model=SiteConfigResponse)
def update_site_config(
    config_id: int,
    config_in: SiteConfigUpdate,
    db: Session = Depends(get_db),
    _: User = Depends(get_current_admin_user),
):
    """Update a site config. Admin only."""
    config = db.query(SiteConfig).filter(SiteConfig.id == config_id).first()
    if not config:
        raise NotFoundError(f"Site config {config_id} not found")

    update_data = config_in.model_dump(exclude_unset=True)
    for field, value in update_data.items():
        setattr(config, field, value)

    db.commit()
    db.refresh(config)
    return config


@router.delete("/{config_id}", status_code=204)
def delete_site_config(
    config_id: int,
    db: Session = Depends(get_db),
    _: User = Depends(get_current_admin_user),
):
    """Delete a site config. Admin only."""
    config = db.query(SiteConfig).filter(SiteConfig.id == config_id).first()
    if not config:
        raise NotFoundError(f"Site config {config_id} not found")
    db.delete(config)
    db.commit()
    return None


@router.post("/{config_id}/test", response_model=SiteConfigTestResult)
async def test_site_config(
    config_id: int,
    db: Session = Depends(get_db),
    _: User = Depends(get_current_admin_user),
):
    """Test crawl a site config (preview only). Admin only."""
    config = db.query(SiteConfig).filter(SiteConfig.id == config_id).first()
    if not config:
        raise NotFoundError(f"Site config {config_id} not found")

    crawler = CrawlerService()
    result = await crawler.test_crawl(config)
    return result
