from typing import Optional
from app.config import settings


class AIClient:
    """Unified AI client supporting OpenAI, Azure OpenAI, and custom providers."""

    def __init__(self):
        self.provider = settings.AI_PROVIDER
        self.model_name = settings.OPENAI_MODEL

    def _get_openai_client(self):
        from openai import AsyncOpenAI
        return AsyncOpenAI(
            api_key=settings.OPENAI_API_KEY or "placeholder",
            base_url=settings.OPENAI_BASE_URL,
        )

    def _get_azure_client(self):
        from openai import AsyncAzureOpenAI
        return AsyncAzureOpenAI(
            api_key=settings.AZURE_OPENAI_API_KEY or "placeholder",
            azure_endpoint=settings.AZURE_OPENAI_ENDPOINT or "",
            api_version=settings.AZURE_OPENAI_API_VERSION,
        )

    async def chat(self, system_prompt: str, user_message: str) -> str:
        """Send a chat completion request and return the response text."""
        if self.provider == "azure_openai":
            client = self._get_azure_client()
            model = settings.AZURE_OPENAI_DEPLOYMENT or settings.OPENAI_MODEL
            self.model_name = model
        else:
            # openai or custom (custom uses same API format with different base_url)
            client = self._get_openai_client()
            model = settings.OPENAI_MODEL

        try:
            response = await client.chat.completions.create(
                model=model,
                messages=[
                    {"role": "system", "content": system_prompt},
                    {"role": "user", "content": user_message},
                ],
                temperature=0.7,
                max_tokens=4096,
            )
            return response.choices[0].message.content or ""
        except Exception as e:
            raise RuntimeError(f"AI generation failed: {e}") from e

    async def generate_lesson_plan(
        self,
        template: str,
        material: Optional[str],
        variables: dict,
    ) -> str:
        """High-level interface: generate a lesson plan given template, material, variables."""
        system_prompt = (
            "你是一位经验丰富的教育专家，擅长编写高质量的课堂教案。"
            "请根据提供的模板和教材内容，生成一份结构清晰、内容详实的教案，使用Markdown格式输出。"
        )

        parts = ["# 请根据以下信息生成完整教案\n"]
        parts.append("## 模板结构\n")
        parts.append(template)
        parts.append("")

        if material:
            parts.append("## 教材内容参考\n")
            parts.append(material[:3000])
            parts.append("")

        if variables:
            parts.append("## 变量信息\n")
            for k, v in variables.items():
                parts.append(f"- {k}: {v}")
            parts.append("")

        user_message = "\n".join(parts)
        return await self.chat(system_prompt, user_message)
