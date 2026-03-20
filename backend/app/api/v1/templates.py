import io
from typing import List, Optional
from fastapi import APIRouter, Depends, Query, UploadFile, File, Form, HTTPException, status
from sqlalchemy.orm import Session

from app.api.deps import get_db, get_current_user
from app.core.exceptions import NotFoundError, ForbiddenError, BadRequestError
from app.models.template import Template
from app.models.user import User, UserRole
from app.schemas.template import (
    TemplateCreate,
    TemplateUpdate,
    TemplateResponse,
    TemplateListResponse,
)

router = APIRouter()


def _parse_uploaded_file(file: UploadFile) -> str:
    """Parse uploaded .md or .docx file to markdown string."""
    filename = file.filename or ""
    content_bytes = file.file.read()

    if filename.endswith(".md"):
        return content_bytes.decode("utf-8")
    elif filename.endswith(".docx"):
        try:
            from docx import Document
            from docx.table import Table as DocxTable
            from docx.text.paragraph import Paragraph as DocxParagraph
            from docx.oxml.ns import qn
            from docx.enum.text import WD_ALIGN_PARAGRAPH
            import io as _io

            doc = Document(_io.BytesIO(content_bytes))
            # The correct parent for constructing Paragraph / Table proxies
            # is doc._body (a BlockItemContainer), NOT doc itself.
            body_parent = doc._body
            lines = []

            def _run_to_md(run) -> str:
                """Convert a single Run to markdown text with inline formatting."""
                text = run.text or ""
                if not text:
                    return ""
                if run.bold and run.italic:
                    return f"***{text}***"
                if run.bold:
                    return f"**{text}**"
                if run.italic:
                    return f"*{text}*"
                return text

            def _get_alignment(para) -> str:
                """Return alignment string: 'center', 'right', or '' (left/default)."""
                try:
                    alignment = para.alignment
                    if alignment == WD_ALIGN_PARAGRAPH.CENTER:
                        return "center"
                    if alignment == WD_ALIGN_PARAGRAPH.RIGHT:
                        return "right"
                except Exception:
                    pass
                return ""

            def _wrap_alignment(text: str, align: str) -> str:
                """Wrap text in HTML div if alignment is center or right."""
                if not align or not text.strip():
                    return text
                return f'<div style="text-align:{align}">\n\n{text}\n\n</div>'

            def _para_to_md(para) -> str:
                """Convert a Paragraph element to a markdown line."""
                # Collect inline-formatted text from all runs
                parts = []
                for run in para.runs:
                    md_text = _run_to_md(run)
                    if md_text:
                        parts.append(md_text)
                text = "".join(parts)

                # Fallback: if runs produced nothing, use para.text directly
                if not text.strip() and para.text and para.text.strip():
                    text = para.text

                style_name = para.style.name if para.style else ""
                align = _get_alignment(para)

                # Handle headings
                if style_name.startswith("Heading"):
                    level_str = style_name.split(" ")[-1]
                    try:
                        level = int(level_str)
                    except ValueError:
                        level = 1
                    level = max(1, min(level, 6))
                    heading = f"{'#' * level} {text}"
                    return _wrap_alignment(heading, align)

                # Handle Title style (e.g. document title)
                if style_name in ("Title",):
                    return _wrap_alignment(f"# {text}", align)

                # Handle Subtitle style
                if style_name in ("Subtitle",):
                    return _wrap_alignment(f"## {text}", align)

                # Handle list styles
                if style_name.startswith("List Bullet") or style_name.startswith("List"):
                    if "Number" in style_name or "number" in style_name:
                        return f"1. {text}"
                    return f"- {text}"

                return _wrap_alignment(text, align)

            def _table_to_md(table) -> str:
                """Convert a Table element to a markdown table."""
                if not table.rows:
                    return ""

                md_rows = []
                for row_idx, row in enumerate(table.rows):
                    cells = []
                    for cell in row.cells:
                        # Collect text from all paragraphs in the cell
                        cell_parts = []
                        for para in cell.paragraphs:
                            p_parts = []
                            for run in para.runs:
                                md_text = _run_to_md(run)
                                if md_text:
                                    p_parts.append(md_text)
                            p_text = "".join(p_parts)
                            if not p_text.strip() and para.text and para.text.strip():
                                p_text = para.text
                            if p_text.strip():
                                cell_parts.append(p_text.strip())
                        # Join multiple paragraphs with <br> for markdown table cells
                        cell_text = "<br>".join(cell_parts) if cell_parts else ""
                        cells.append(cell_text)

                    md_rows.append("| " + " | ".join(cells) + " |")

                    # Add separator after the first row (header)
                    if row_idx == 0:
                        sep = "| " + " | ".join(["---"] * len(cells)) + " |"
                        md_rows.append(sep)

                return "\n".join(md_rows)

            # Iterate through body elements in document order
            # This ensures paragraphs and tables appear in the correct sequence
            for element in doc.element.body:
                tag = element.tag

                if tag == qn("w:p"):
                    # It's a paragraph – use body_parent as the correct parent
                    para = DocxParagraph(element, body_parent)
                    md_line = _para_to_md(para)
                    lines.append(md_line)

                elif tag == qn("w:tbl"):
                    # It's a table – use body_parent as the correct parent
                    table = DocxTable(element, body_parent)
                    md_table = _table_to_md(table)
                    if md_table:
                        lines.append("")  # blank line before table
                        lines.append(md_table)
                        lines.append("")  # blank line after table

            # Join with double newlines, then clean up excessive blank lines
            result = "\n\n".join(lines)
            # Collapse 3+ consecutive newlines into 2
            import re
            result = re.sub(r"\n{3,}", "\n\n", result)
            return result.strip()

        except BadRequestError:
            raise
        except Exception as e:
            raise BadRequestError(f"Failed to parse .docx file: {e}")
    else:
        raise BadRequestError("Only .md and .docx files are supported")


@router.get("", response_model=List[TemplateListResponse])
def list_templates(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """List templates: public ones + user's own private ones."""
    query = db.query(Template).filter(
        (Template.is_public == True) | (Template.created_by == current_user.id)
    )
    templates = (
        query.order_by(Template.created_at.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
        .all()
    )
    return templates


@router.post("", response_model=TemplateResponse, status_code=201)
def create_template(
    template_in: TemplateCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Create a new template."""
    variables = [v.model_dump() for v in template_in.variables]
    template = Template(
        name=template_in.name,
        description=template_in.description,
        content=template_in.content,
        variables=variables,
        created_by=current_user.id,
        is_public=template_in.is_public,
    )
    db.add(template)
    db.commit()
    db.refresh(template)
    return template


@router.post("/upload", response_model=TemplateResponse, status_code=201)
async def upload_template(
    name: str = Form(...),
    file: UploadFile = File(...),
    description: Optional[str] = Form(None),
    is_public: bool = Form(False),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Upload a template file (.md or .docx)."""
    content = _parse_uploaded_file(file)
    template = Template(
        name=name,
        description=description,
        content=content,
        variables=[],
        created_by=current_user.id,
        is_public=is_public,
    )
    db.add(template)
    db.commit()
    db.refresh(template)
    return template


@router.get("/{template_id}", response_model=TemplateResponse)
def get_template(
    template_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Get a specific template."""
    template = db.query(Template).filter(Template.id == template_id).first()
    if not template:
        raise NotFoundError(f"Template {template_id} not found")
    if not template.is_public and template.created_by != current_user.id:
        raise ForbiddenError("Access denied to this template")
    return template


@router.put("/{template_id}", response_model=TemplateResponse)
def update_template(
    template_id: int,
    template_in: TemplateUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Update a template. Owner or admin only."""
    template = db.query(Template).filter(Template.id == template_id).first()
    if not template:
        raise NotFoundError(f"Template {template_id} not found")
    if template.created_by != current_user.id and current_user.role != UserRole.admin:
        raise ForbiddenError("You can only edit your own templates")

    update_data = template_in.model_dump(exclude_unset=True)
    if "variables" in update_data and update_data["variables"] is not None:
        update_data["variables"] = [v.model_dump() if hasattr(v, "model_dump") else v for v in update_data["variables"]]
    for field, value in update_data.items():
        setattr(template, field, value)

    db.commit()
    db.refresh(template)
    return template


@router.delete("/all", status_code=204)
def delete_all_templates(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Delete ALL templates. Admin only."""
    if current_user.role != UserRole.admin:
        raise ForbiddenError("Only admin can delete all templates")
    count = db.query(Template).delete()
    db.commit()
    return None


@router.delete("/{template_id}", status_code=204)
def delete_template(
    template_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """Delete a template. Owner or admin only."""
    template = db.query(Template).filter(Template.id == template_id).first()
    if not template:
        raise NotFoundError(f"Template {template_id} not found")
    if template.created_by != current_user.id and current_user.role != UserRole.admin:
        raise ForbiddenError("You can only delete your own templates")
    db.delete(template)
    db.commit()
    return None
