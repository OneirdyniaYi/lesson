from typing import List, Optional
from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.api.deps import get_db, get_current_user, get_current_admin_user
from app.core.exceptions import NotFoundError, ForbiddenError, BadRequestError
from app.models.lesson_plan import LessonPlan
from app.models.template import Template
from app.models.material import Material
from app.models.user import User, UserRole
from app.schemas.lesson_plan import (
    LessonPlanCreate,
    LessonPlanUpdate,
    LessonPlanResponse,
    LessonPlanListResponse,
    LessonPlanGenerateAI,
)
from app.services.generator import LessonPlanGenerator

router = APIRouter()


@router.get("", response_model=List[LessonPlanListResponse])
def list_lesson_plans(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """List lesson plans for the current user."""
    lesson_plans = (
        db.query(LessonPlan)
        .filter(LessonPlan.user_id == current_user.id)
        .order_by(LessonPlan.created_at.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
        .all()
    )
    return lesson_plans


@router.get("/admin/all", response_model=List[LessonPlanListResponse])
def admin_list_all_lesson_plans(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    search: Optional[str] = Query(None, description="Search in title"),
    db: Session = Depends(get_db),
    _: User = Depends(get_current_admin_user),
):
    """List all lesson plans across all users. Admin only."""
    query = db.query(LessonPlan)
    if search:
        query = query.filter(LessonPlan.title.ilike(f"%{search}%"))
    lesson_plans = (
        query.order_by(LessonPlan.created_at.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
        .all()
    )
    return lesson_plans


@router.post("", response_model=LessonPlanResponse, status_code=201)
def create_lesson_plan(
    plan_in: LessonPlanCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Create a lesson plan. Can fill from template + variables or provide content directly."""
    content = plan_in.content or ""

    # Resolve material_ids: prefer material_ids over material_id for backward compat
    resolved_ids = plan_in.material_ids or ([plan_in.material_id] if plan_in.material_id else [])
    primary_material_id = resolved_ids[0] if resolved_ids else None

    # If template_id provided, fill template with variables
    if plan_in.template_id:
        template = db.query(Template).filter(Template.id == plan_in.template_id).first()
        if not template:
            raise NotFoundError(f"Template {plan_in.template_id} not found")
        if not template.is_public and template.created_by != current_user.id:
            raise ForbiddenError("Access denied to this template")

        generator = LessonPlanGenerator()
        materials = []
        if resolved_ids:
            materials = db.query(Material).filter(Material.id.in_(resolved_ids)).all()

        content = generator.fill_template(
            template_content=template.content,
            variables_data=plan_in.variables_data or {},
            material=materials[0] if materials else None,
            materials=materials if len(materials) > 1 else None,
        )
    elif not content:
        raise BadRequestError("Either content or template_id must be provided")

    plan = LessonPlan(
        title=plan_in.title,
        user_id=current_user.id,
        template_id=plan_in.template_id,
        material_id=primary_material_id,
        material_ids=resolved_ids or None,
        content=content,
        variables_data=plan_in.variables_data,
        ai_generated=False,
    )
    db.add(plan)
    db.commit()
    db.refresh(plan)
    return plan


@router.get("/{plan_id}", response_model=LessonPlanResponse)
def get_lesson_plan(
    plan_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Get a specific lesson plan."""
    plan = db.query(LessonPlan).filter(LessonPlan.id == plan_id).first()
    if not plan:
        raise NotFoundError(f"Lesson plan {plan_id} not found")
    if plan.user_id != current_user.id and current_user.role != UserRole.admin:
        raise ForbiddenError("Access denied to this lesson plan")
    return plan


@router.put("/{plan_id}", response_model=LessonPlanResponse)
def update_lesson_plan(
    plan_id: int,
    plan_in: LessonPlanUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Update a lesson plan. Owner only."""
    plan = db.query(LessonPlan).filter(LessonPlan.id == plan_id).first()
    if not plan:
        raise NotFoundError(f"Lesson plan {plan_id} not found")
    if plan.user_id != current_user.id:
        raise ForbiddenError("You can only edit your own lesson plans")

    update_data = plan_in.model_dump(exclude_unset=True)
    for field, value in update_data.items():
        setattr(plan, field, value)

    db.commit()
    db.refresh(plan)
    return plan


@router.delete("/{plan_id}", status_code=204)
def delete_lesson_plan(
    plan_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Delete a lesson plan. Owner or admin."""
    plan = db.query(LessonPlan).filter(LessonPlan.id == plan_id).first()
    if not plan:
        raise NotFoundError(f"Lesson plan {plan_id} not found")
    if plan.user_id != current_user.id and current_user.role != UserRole.admin:
        raise ForbiddenError("Access denied")
    db.delete(plan)
    db.commit()
    return None


@router.post("/{plan_id}/generate-ai", response_model=LessonPlanResponse)
async def generate_ai_lesson_plan(
    plan_id: int,
    gen_in: LessonPlanGenerateAI,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Generate/regenerate lesson plan content using AI."""
    plan = db.query(LessonPlan).filter(LessonPlan.id == plan_id).first()
    if not plan:
        raise NotFoundError(f"Lesson plan {plan_id} not found")
    if plan.user_id != current_user.id:
        raise ForbiddenError("You can only AI-generate your own lesson plans")

    template = None
    if plan.template_id:
        template = db.query(Template).filter(Template.id == plan.template_id).first()

    # Load materials (support multi-material)
    materials = []
    if plan.material_ids:
        materials = db.query(Material).filter(Material.id.in_(plan.material_ids)).all()
    elif plan.material_id:
        mat = db.query(Material).filter(Material.id == plan.material_id).first()
        if mat:
            materials = [mat]

    # Merge variables
    variables_data = dict(plan.variables_data or {})
    if gen_in.variables_data:
        variables_data.update(gen_in.variables_data)

    generator = LessonPlanGenerator()
    generated_content, model_used = await generator.generate_with_ai(
        title=plan.title,
        template=template,
        material=materials[0] if materials else None,
        materials=materials if len(materials) > 1 else None,
        variables_data=variables_data,
        prompt_hint=gen_in.prompt_hint,
    )

    plan.content = generated_content
    plan.ai_generated = True
    plan.ai_model = model_used
    plan.variables_data = variables_data

    db.commit()
    db.refresh(plan)
    return plan
