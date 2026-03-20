from fastapi import APIRouter, Depends
from fastapi.responses import HTMLResponse, Response
from sqlalchemy.orm import Session

from app.api.deps import get_db, get_current_user
from app.core.exceptions import NotFoundError, ForbiddenError
from app.models.lesson_plan import LessonPlan
from app.models.user import User, UserRole
from app.services.exporter import ExporterService

router = APIRouter()


def _get_accessible_plan(plan_id: int, db: Session, current_user: User) -> LessonPlan:
    plan = db.query(LessonPlan).filter(LessonPlan.id == plan_id).first()
    if not plan:
        raise NotFoundError(f"Lesson plan {plan_id} not found")
    if plan.user_id != current_user.id and current_user.role != UserRole.admin:
        raise ForbiddenError("Access denied to this lesson plan")
    return plan


@router.get("/{plan_id}/html", response_class=HTMLResponse)
def export_html(
    plan_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Export lesson plan as HTML."""
    plan = _get_accessible_plan(plan_id, db, current_user)
    exporter = ExporterService()
    html_content = exporter.to_html(plan.content, plan.title)
    return HTMLResponse(content=html_content)


@router.get("/{plan_id}/pdf")
def export_pdf(
    plan_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Export lesson plan as PDF."""
    plan = _get_accessible_plan(plan_id, db, current_user)
    exporter = ExporterService()
    pdf_bytes = exporter.to_pdf(plan.content, plan.title)
    filename = f"lesson_plan_{plan_id}.pdf"
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )


@router.get("/{plan_id}/docx")
def export_docx(
    plan_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Export lesson plan as DOCX."""
    plan = _get_accessible_plan(plan_id, db, current_user)
    exporter = ExporterService()
    docx_bytes = exporter.to_docx(plan.content, plan.title)
    filename = f"lesson_plan_{plan_id}.docx"
    return Response(
        content=docx_bytes,
        media_type="application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )
