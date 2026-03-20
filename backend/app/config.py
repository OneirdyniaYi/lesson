from pydantic_settings import BaseSettings
from typing import Optional


class Settings(BaseSettings):
    # Database
    DATABASE_URL: str = "sqlite:////data/workspace/lesson-plan/db/lessonplan.db"

    # Redis (optional)
    REDIS_URL: str = "redis://redis:6379/0"

    # JWT
    SECRET_KEY: str = "your-secret-key-here-change-in-production"
    ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 30
    REFRESH_TOKEN_EXPIRE_DAYS: int = 7

    # AI Provider
    AI_PROVIDER: str = "openai"
    OPENAI_API_KEY: Optional[str] = None
    OPENAI_BASE_URL: str = "https://api.openai.com/v1"
    OPENAI_MODEL: str = "gpt-4o"
    AZURE_OPENAI_ENDPOINT: Optional[str] = None
    AZURE_OPENAI_API_KEY: Optional[str] = None
    AZURE_OPENAI_API_VERSION: str = "2024-02-15-preview"
    AZURE_OPENAI_DEPLOYMENT: Optional[str] = None

    # CORS — 用 str 接收，避免 pydantic-settings 强制 JSON 解析
    CORS_ORIGINS_STR: str = "*"

    @property
    def CORS_ORIGINS(self) -> list[str]:
        v = self.CORS_ORIGINS_STR.strip()
        if v == "*":
            return ["*"]
        import json
        try:
            return json.loads(v)
        except Exception:
            return [s.strip() for s in v.split(",") if s.strip()]

    # App
    APP_NAME: str = "教案管理平台"
    APP_VERSION: str = "1.0.0"
    DEBUG: bool = False

    # Default admin account (auto-created on first startup if not exists)
    DEFAULT_ADMIN_EMAIL: str = "admin@lessonplan.com"
    DEFAULT_ADMIN_USERNAME: str = "admin"
    DEFAULT_ADMIN_PASSWORD: str = "admin123456"

    model_config = {"env_file": ".env", "extra": "ignore"}


settings = Settings()
