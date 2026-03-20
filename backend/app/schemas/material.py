from pydantic import BaseModel
from typing import Optional, List, Any
from datetime import datetime


class MaterialResponse(BaseModel):
    id: int
    site_config_id: int
    title: str
    subject: Optional[str]
    grade_level: Optional[str]
    content: str
    chapter: Optional[str]
    section: Optional[str]
    page_url: Optional[str]
    crawled_at: Optional[datetime]
    raw_json: Optional[Any] = None
    created_at: datetime
    media_assets_count: Optional[int] = 0
    has_raw_json: bool = False  # Indicates whether raw_json is available

    class Config:
        from_attributes = True


class MaterialListResponse(BaseModel):
    id: int
    site_config_id: int
    title: str
    subject: Optional[str]
    grade_level: Optional[str]
    chapter: Optional[str]
    section: Optional[str]
    page_url: Optional[str]
    crawled_at: Optional[datetime]
    created_at: datetime

    class Config:
        from_attributes = True


class MaterialFilter(BaseModel):
    subject: Optional[str] = None
    grade_level: Optional[str] = None
    chapter: Optional[str] = None
    site_config_id: Optional[int] = None
    search: Optional[str] = None


# 课程树结构 —— 用于左侧目录导航
class TaskNode(BaseModel):
    """叶子节点：具体的 task（material）"""
    id: int
    title: str

class SectionNode(BaseModel):
    """第三级：Section"""
    name: str
    tasks: List[TaskNode] = []

class PartNode(BaseModel):
    """第二级：Part"""
    name: str
    tasks: List[TaskNode] = []       # 直属于 Part 的 task（无 Section）
    sections: List[SectionNode] = []

class UnitNode(BaseModel):
    """第一级：Unit"""
    name: str
    tasks: List[TaskNode] = []       # 直属于 Unit 的 task（无 Part）
    parts: List[PartNode] = []

class CourseTreeResponse(BaseModel):
    """整课程树，供前端渲染目录"""
    site_config_id: int
    course_title: str
    course_material_id: Optional[int]   # id=1 那条总览 material
    units: List[UnitNode] = []
    total_tasks: int = 0
