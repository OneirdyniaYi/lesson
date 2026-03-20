from pydantic import BaseModel
from typing import Optional, Dict, Any, List
from datetime import datetime


class LessonPlanCreate(BaseModel):
    title: str
    template_id: Optional[int] = None
    material_id: Optional[int] = None
    material_ids: Optional[List[int]] = None  # Multiple material IDs
    content: Optional[str] = None  # Direct content or filled from template
    variables_data: Optional[Dict[str, Any]] = None  # Variables to fill template


class LessonPlanUpdate(BaseModel):
    title: Optional[str] = None
    content: Optional[str] = None
    variables_data: Optional[Dict[str, Any]] = None


class LessonPlanGenerateAI(BaseModel):
    prompt_hint: Optional[str] = None  # Additional guidance for AI
    variables_data: Optional[Dict[str, Any]] = None  # Variables override


class LessonPlanResponse(BaseModel):
    id: int
    title: str
    user_id: int
    template_id: Optional[int]
    material_id: Optional[int]
    material_ids: Optional[List[int]] = None
    content: str
    variables_data: Optional[Dict[str, Any]]
    ai_generated: bool
    ai_model: Optional[str]
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True


class LessonPlanListResponse(BaseModel):
    id: int
    title: str
    user_id: int
    template_id: Optional[int]
    material_id: Optional[int]
    material_ids: Optional[List[int]] = None
    ai_generated: bool
    ai_model: Optional[str]
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True


class CrawlerJobStatus(BaseModel):
    job_id: str
    site_config_id: int
    status: str  # pending / running / completed / failed
    total_pages: int = 0
    crawled_pages: int = 0
    saved_materials: int = 0
    error: Optional[str] = None
    started_at: Optional[datetime] = None
    completed_at: Optional[datetime] = None
