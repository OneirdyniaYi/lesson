import re
from typing import Optional, Dict, Any, List
from app.models.template import Template
from app.models.material import Material


class LessonPlanGenerator:
    """Handles template filling and AI-assisted lesson plan generation."""

    def _build_material_text(self, mat: Material) -> str:
        """Build material text block for a single material."""
        text = f"**标题：** {mat.title}\n\n"
        if mat.subject:
            text += f"**学科：** {mat.subject}\n\n"
        if mat.grade_level:
            text += f"**年级：** {mat.grade_level}\n\n"
        if mat.chapter:
            text += f"**章节：** {mat.chapter}\n\n"
        text += f"{mat.content}"
        return text

    def fill_template(
        self,
        template_content: str,
        variables_data: Dict[str, Any],
        material: Optional[Material] = None,
        materials: Optional[List[Material]] = None,
    ) -> str:
        """Fill a Markdown template with variable values.

        Template uses {{variable_name}} placeholders.
        If materials are provided, injects their content into {{material_content}} placeholder.
        """
        content = template_content

        # Collect all materials
        all_materials = []
        if materials:
            all_materials = materials
        elif material:
            all_materials = [material]

        # Inject material content if available
        if all_materials:
            material_text = "## 教材内容参考\n\n"
            for i, mat in enumerate(all_materials):
                if len(all_materials) > 1:
                    material_text += f"### 教材 {i + 1}\n\n"
                material_text += self._build_material_text(mat) + "\n\n"
            variables_data = {**variables_data, "material_content": material_text}

        # Replace {{variable}} placeholders
        def replace_var(match: re.Match) -> str:
            var_name = match.group(1).strip()
            return str(variables_data.get(var_name, match.group(0)))

        content = re.sub(r"\{\{(.+?)\}\}", replace_var, content)
        return content

    async def generate_with_ai(
        self,
        title: str,
        template: Optional[Template],
        material: Optional[Material] = None,
        materials: Optional[List[Material]] = None,
        variables_data: Dict[str, Any] = None,
        prompt_hint: Optional[str] = None,
    ) -> tuple[str, str]:
        """Generate lesson plan content using AI.

        Returns (generated_content, model_name).
        """
        from app.services.ai_client import AIClient

        variables_data = variables_data or {}
        client = AIClient()

        # Build prompt
        system_prompt = (
            "你是一位经验丰富的教育专家，擅长编写高质量的课堂教案。"
            "请根据提供的信息生成一份结构清晰、内容详实的教案，使用Markdown格式输出。"
        )

        user_parts = [f"# 教案标题：{title}\n"]

        if variables_data:
            user_parts.append("## 基本信息")
            for k, v in variables_data.items():
                if k != "material_content":
                    user_parts.append(f"- **{k}**: {v}")
            user_parts.append("")

        if template:
            user_parts.append("## 教案模板结构")
            user_parts.append(template.content)
            user_parts.append("")

        # Collect all materials
        all_materials = []
        if materials:
            all_materials = materials
        elif material:
            all_materials = [material]

        if all_materials:
            user_parts.append("## 教材内容参考")
            for i, mat in enumerate(all_materials):
                if len(all_materials) > 1:
                    user_parts.append(f"### 教材 {i + 1}")
                user_parts.append(f"**标题：** {mat.title}")
                if mat.chapter:
                    user_parts.append(f"**章节：** {mat.chapter}")
                user_parts.append("")
                # Limit material content to avoid token overflow
                max_len = 3000 // len(all_materials) if len(all_materials) > 1 else 3000
                excerpt = mat.content[:max_len] if len(mat.content) > max_len else mat.content
                user_parts.append(excerpt)
                user_parts.append("")

        if prompt_hint:
            user_parts.append(f"## 额外要求\n{prompt_hint}")

        user_parts.append(
            "\n请生成完整的教案，包括：教学目标、教学重难点、教学过程（导入、新课、练习、小结）、作业布置等环节。"
        )

        user_message = "\n".join(user_parts)
        generated = await client.chat(system_prompt, user_message)
        return generated, client.model_name
