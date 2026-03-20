import io
import re
from typing import Optional


# HTML template with print-friendly CSS
HTML_TEMPLATE = """<!DOCTYPE html>
<html lang="zh-CN">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>{title}</title>
    <style>
        * {{ box-sizing: border-box; }}
        body {{
            font-family: "PingFang SC", "Microsoft YaHei", "Noto Sans CJK SC", Arial, sans-serif;
            font-size: 14px;
            line-height: 1.8;
            color: #333;
            max-width: 900px;
            margin: 0 auto;
            padding: 40px 20px;
            background: #fff;
        }}
        h1 {{ font-size: 24px; color: #1a1a2e; border-bottom: 2px solid #4e73df; padding-bottom: 10px; margin-top: 30px; }}
        h2 {{ font-size: 20px; color: #2c3e50; border-left: 4px solid #4e73df; padding-left: 10px; margin-top: 25px; }}
        h3 {{ font-size: 16px; color: #34495e; margin-top: 20px; }}
        h4 {{ font-size: 14px; color: #555; margin-top: 15px; }}
        p {{ margin: 10px 0; }}
        ul, ol {{ padding-left: 25px; margin: 10px 0; }}
        li {{ margin: 5px 0; }}
        table {{ border-collapse: collapse; width: 100%; margin: 15px 0; }}
        th, td {{ border: 1px solid #ddd; padding: 8px 12px; text-align: left; }}
        th {{ background-color: #4e73df; color: white; }}
        tr:nth-child(even) {{ background-color: #f8f9fa; }}
        code {{ background: #f4f4f4; padding: 2px 6px; border-radius: 3px; font-family: Consolas, monospace; font-size: 13px; }}
        pre {{ background: #f4f4f4; padding: 15px; border-radius: 5px; overflow-x: auto; }}
        pre code {{ background: none; padding: 0; }}
        blockquote {{ border-left: 4px solid #4e73df; margin: 15px 0; padding: 10px 15px; background: #f8f9ff; color: #555; }}
        hr {{ border: none; border-top: 1px solid #eee; margin: 20px 0; }}
        .page-title {{ text-align: center; font-size: 28px; margin-bottom: 30px; color: #1a1a2e; }}
        @media print {{
            body {{ padding: 20px; }}
            h1, h2 {{ page-break-after: avoid; }}
            table, pre {{ page-break-inside: avoid; }}
        }}
    </style>
</head>
<body>
    <h1 class="page-title">{title}</h1>
    {content}
</body>
</html>"""


class ExporterService:
    """Handles export of lesson plan content to HTML, PDF, DOCX formats."""

    def to_html(self, markdown_content: str, title: str) -> str:
        """Convert Markdown to styled HTML."""
        import markdown2
        html_body = markdown2.markdown(
            markdown_content,
            extras=["tables", "fenced-code-blocks", "strike", "task_list", "header-ids"],
        )
        return HTML_TEMPLATE.format(title=title, content=html_body)

    def to_pdf(self, markdown_content: str, title: str) -> bytes:
        """Convert Markdown to PDF via weasyprint."""
        from weasyprint import HTML as WeasyHTML
        html_string = self.to_html(markdown_content, title)
        pdf = WeasyHTML(string=html_string).write_pdf()
        return pdf

    def to_docx(self, markdown_content: str, title: str) -> bytes:
        """Convert Markdown to DOCX using python-docx."""
        from docx import Document
        from docx.shared import Pt, RGBColor, Inches
        from docx.enum.text import WD_ALIGN_PARAGRAPH

        doc = Document()

        # Set page margins
        section = doc.sections[0]
        section.top_margin = Inches(1)
        section.bottom_margin = Inches(1)
        section.left_margin = Inches(1.25)
        section.right_margin = Inches(1.25)

        # Add title
        title_para = doc.add_heading(title, level=0)
        title_para.alignment = WD_ALIGN_PARAGRAPH.CENTER

        # Parse markdown line by line
        lines = markdown_content.split("\n")
        i = 0
        while i < len(lines):
            line = lines[i]

            # Headings
            heading_match = re.match(r"^(#{1,6})\s+(.+)$", line)
            if heading_match:
                level = len(heading_match.group(1))
                text = heading_match.group(2)
                doc.add_heading(text, level=min(level, 4))
                i += 1
                continue

            # Horizontal rule
            if re.match(r"^[-*_]{3,}$", line.strip()):
                doc.add_paragraph("─" * 40)
                i += 1
                continue

            # Unordered list
            list_match = re.match(r"^[-*+]\s+(.+)$", line)
            if list_match:
                para = doc.add_paragraph(list_match.group(1), style="List Bullet")
                i += 1
                continue

            # Ordered list
            ol_match = re.match(r"^\d+\.\s+(.+)$", line)
            if ol_match:
                para = doc.add_paragraph(ol_match.group(1), style="List Number")
                i += 1
                continue

            # Blockquote
            if line.startswith("> "):
                para = doc.add_paragraph(line[2:])
                para.style = doc.styles["Quote"] if "Quote" in [s.name for s in doc.styles] else doc.styles["Normal"]
                i += 1
                continue

            # Empty line → paragraph separator
            if not line.strip():
                i += 1
                continue

            # Normal paragraph - handle inline bold/italic
            para = doc.add_paragraph()
            _add_inline_text(para, line)
            i += 1

        buf = io.BytesIO()
        doc.save(buf)
        return buf.getvalue()


def _add_inline_text(para, text: str):
    """Parse inline markdown (bold, italic, code) and add runs to paragraph."""
    from docx.shared import Pt
    # Pattern to split by **bold**, *italic*, `code`
    pattern = re.compile(r"(\*\*[^*]+\*\*|\*[^*]+\*|`[^`]+`)")
    parts = pattern.split(text)
    for part in parts:
        if part.startswith("**") and part.endswith("**"):
            run = para.add_run(part[2:-2])
            run.bold = True
        elif part.startswith("*") and part.endswith("*"):
            run = para.add_run(part[1:-1])
            run.italic = True
        elif part.startswith("`") and part.endswith("`"):
            run = para.add_run(part[1:-1])
            run.font.name = "Courier New"
            run.font.size = Pt(10)
        else:
            para.add_run(part)
