from fastapi import APIRouter
from app.api.v1 import auth, users, site_configs, crawler, materials, templates, lesson_plans, export, media

api_router = APIRouter()

api_router.include_router(auth.router, prefix="/auth", tags=["auth"])
api_router.include_router(users.router, prefix="/users", tags=["users"])
api_router.include_router(site_configs.router, prefix="/site-configs", tags=["site-configs"])
api_router.include_router(crawler.router, prefix="/crawler", tags=["crawler"])
api_router.include_router(materials.router, prefix="/materials", tags=["materials"])
api_router.include_router(templates.router, prefix="/templates", tags=["templates"])
api_router.include_router(lesson_plans.router, prefix="/lesson-plans", tags=["lesson-plans"])
api_router.include_router(export.router, prefix="/export", tags=["export"])
api_router.include_router(media.router, prefix="/media", tags=["media"])
