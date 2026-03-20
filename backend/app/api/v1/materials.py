from typing import List, Optional
from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.api.deps import get_db, get_current_user, get_current_admin_user
from app.core.exceptions import NotFoundError
from app.models.material import Material
from app.models.media_asset import MediaAsset
from app.models.site_config import SiteConfig
from app.models.user import User
from app.schemas.material import (
    MaterialResponse, MaterialListResponse,
    CourseTreeResponse, UnitNode, PartNode, SectionNode, TaskNode,
)
from fastapi.responses import JSONResponse

router = APIRouter()


@router.get("/tree", response_model=CourseTreeResponse)
def get_course_tree(
    site_config_id: int = Query(..., description="Site config ID"),
    db: Session = Depends(get_db),
    _: User = Depends(get_current_user),
):
    """
    返回某个 site_config 下所有 materials 的树形结构：
    Unit → Part → Section → Task
    """
    site_config = db.query(SiteConfig).filter(SiteConfig.id == site_config_id).first()
    if not site_config:
        raise NotFoundError(f"SiteConfig {site_config_id} not found")

    materials = (
        db.query(Material)
        .filter(Material.site_config_id == site_config_id)
        .order_by(Material.id)
        .all()
    )

    # 找课程总览（chapter 为空，section 为空）
    course_material = next((m for m in materials if not m.chapter and not m.section), None)
    course_title = course_material.title if course_material else site_config.name

    # 用有序字典保持插入顺序（Python 3.7+）
    units: dict = {}  # unit_name -> {tasks: [], parts: {part_name -> {tasks: [], sections: {}}}}

    task_materials = [m for m in materials if m.chapter]

    for m in task_materials:
        unit_name = m.chapter or ""
        section_raw = m.section or ""   # e.g. "Part I Reading > Section A Before"

        if unit_name not in units:
            units[unit_name] = {"tasks": [], "parts": {}}

        if not section_raw:
            # 直属于 Unit
            units[unit_name]["tasks"].append({"id": m.id, "title": m.title})
        elif " > " in section_raw:
            # Part > Section
            part_name, sec_name = section_raw.split(" > ", 1)
            parts = units[unit_name]["parts"]
            if part_name not in parts:
                parts[part_name] = {"tasks": [], "sections": {}}
            if sec_name not in parts[part_name]["sections"]:
                parts[part_name]["sections"][sec_name] = []
            parts[part_name]["sections"][sec_name].append({"id": m.id, "title": m.title})
        else:
            # 直属于 Part（无 Section 层级）
            part_name = section_raw
            parts = units[unit_name]["parts"]
            if part_name not in parts:
                parts[part_name] = {"tasks": [], "sections": {}}
            parts[part_name]["tasks"].append({"id": m.id, "title": m.title})

    # 转换为 Pydantic 模型
    unit_nodes = []
    for unit_name, unit_data in units.items():
        part_nodes = []
        for part_name, part_data in unit_data["parts"].items():
            section_nodes = [
                SectionNode(
                    name=sec_name,
                    tasks=[TaskNode(**t) for t in tasks],
                )
                for sec_name, tasks in part_data["sections"].items()
            ]
            part_nodes.append(PartNode(
                name=part_name,
                tasks=[TaskNode(**t) for t in part_data["tasks"]],
                sections=section_nodes,
            ))
        unit_nodes.append(UnitNode(
            name=unit_name,
            tasks=[TaskNode(**t) for t in unit_data["tasks"]],
            parts=part_nodes,
        ))

    return CourseTreeResponse(
        site_config_id=site_config_id,
        course_title=course_title,
        course_material_id=course_material.id if course_material else None,
        units=unit_nodes,
        total_tasks=len(task_materials),
    )


@router.get("", response_model=List[MaterialListResponse])
def list_materials(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    search: Optional[str] = Query(None, description="Search in title, chapter, section"),
    subject: Optional[str] = Query(None),
    grade_level: Optional[str] = Query(None),
    chapter: Optional[str] = Query(None),
    site_config_id: Optional[int] = Query(None),
    db: Session = Depends(get_db),
    _: User = Depends(get_current_user),
):
    """List materials with filtering and pagination. All authenticated users."""
    query = db.query(Material)

    if search:
        query = query.filter(
            Material.title.ilike(f"%{search}%")
            | Material.chapter.ilike(f"%{search}%")
            | Material.section.ilike(f"%{search}%")
        )
    if subject:
        query = query.filter(Material.subject == subject)
    if grade_level:
        query = query.filter(Material.grade_level == grade_level)
    if chapter:
        query = query.filter(Material.chapter.ilike(f"%{chapter}%"))
    if site_config_id:
        query = query.filter(Material.site_config_id == site_config_id)

    materials = (
        query.order_by(Material.created_at.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
        .all()
    )
    return materials


@router.get("/{material_id}", response_model=MaterialResponse)
def get_material(
    material_id: int,
    db: Session = Depends(get_db),
    _: User = Depends(get_current_user),
):
    """Get a specific material. All authenticated users.
    Note: raw_json is excluded by default. Use /materials/{id}/raw-json to get it."""
    material = db.query(Material).filter(Material.id == material_id).first()
    if not material:
        raise NotFoundError(f"Material {material_id} not found")
    # Build response without raw_json to avoid large payload
    return MaterialResponse(
        id=material.id,
        site_config_id=material.site_config_id,
        title=material.title,
        subject=material.subject,
        grade_level=material.grade_level,
        content=material.content,
        chapter=material.chapter,
        section=material.section,
        page_url=material.page_url,
        crawled_at=material.crawled_at,
        raw_json=None,
        created_at=material.created_at,
        media_assets_count=len(material.media_assets) if material.media_assets else 0,
        has_raw_json=material.raw_json is not None,
    )


@router.get("/{material_id}/raw-json")
def get_material_raw_json(
    material_id: int,
    db: Session = Depends(get_db),
    _: User = Depends(get_current_user),
):
    """Get the raw API JSON response stored during crawling for a specific material."""
    material = db.query(Material).filter(Material.id == material_id).first()
    if not material:
        raise NotFoundError(f"Material {material_id} not found")
    if material.raw_json is None:
        return JSONResponse(
            status_code=404,
            content={"detail": "No raw JSON available for this material"}
        )
    return material.raw_json


@router.delete("/all", status_code=204)
def delete_all_materials(
    db: Session = Depends(get_db),
    _: User = Depends(get_current_admin_user),
):
    """Delete ALL materials. Admin only."""
    from app.models.lesson_plan import LessonPlan

    # Nullify material_id references in lesson_plans
    db.query(LessonPlan).filter(LessonPlan.material_id.isnot(None)).update(
        {LessonPlan.material_id: None}
    )
    # Delete all media assets linked to materials
    db.query(MediaAsset).filter(MediaAsset.material_id.isnot(None)).delete()
    # Delete all materials
    count = db.query(Material).delete()
    db.commit()
    return None


@router.delete("/{material_id}", status_code=204)
def delete_material(
    material_id: int,
    db: Session = Depends(get_db),
    _: User = Depends(get_current_admin_user),
):
    """Delete a material. Admin only."""
    material = db.query(Material).filter(Material.id == material_id).first()
    if not material:
        raise NotFoundError(f"Material {material_id} not found")

    # Delete associated media assets first (NOT NULL constraint on material_id)
    db.query(MediaAsset).filter(MediaAsset.material_id == material_id).delete()

    # Nullify material_id in lesson_plans (nullable field)
    from app.models.lesson_plan import LessonPlan
    db.query(LessonPlan).filter(LessonPlan.material_id == material_id).update(
        {LessonPlan.material_id: None}
    )

    db.delete(material)
    db.commit()
    return None

