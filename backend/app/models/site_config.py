from datetime import datetime
from sqlalchemy import Column, Integer, String, Boolean, JSON, DateTime, ForeignKey
from sqlalchemy.orm import relationship
from sqlalchemy.sql import func
from app.database import Base


class SiteConfig(Base):
    __tablename__ = "site_configs"

    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(255), nullable=False)
    base_url = Column(String(2048), nullable=False)
    description = Column(String(1024), nullable=True)
    # selectors JSON format:
    #
    # ─── 通用 Playwright 模式（默认，_platform 字段不存在时使用）───────────────
    # {
    #   "title": "h1.chapter-title",         # CSS selector，提取标题
    #   "content": "div.content-body",        # CSS selector，提取正文
    #   "sections": "ul.section-list li",     # CSS selector，提取章节列表
    #   "next_page": "a.next-page",           # CSS selector，翻页链接
    #   "_login": {                           # 可选：Playwright 登录配置
    #     "url": "https://xxx/login",
    #     "username_field": "input[name=phone]",
    #     "password_field": "input[type=password]",
    #     "submit": "button[type=submit]",
    #     "username": "xxx",
    #     "password": "xxx",
    #     "wait_after": 3
    #   }
    # }
    #
    # ─── Pointhouse API 模式（_platform == "pointhouse"）──────────────────────
    # {
    #   "_platform": "pointhouse",            # 必填：平台标识，触发 API 爬虫模式
    #   "_api_base": "https://www.pointhouse.cn",  # 可选：API 基础 URL，默认同上
    #   "_login": {                           # 必填：API 登录凭证
    #     "url": "https://www.pointhouse.cn/login",  # 仅作记录，实际不使用
    #     "username": "手机号",               # 登录用手机号（对应 phone 字段）
    #     "password": "密码",
    #     "wait_after": 4                     # 仅 Playwright 模式使用，API 模式忽略
    #   }
    #   # base_url 格式：https://www.pointhouse.cn/courses/{course_id}
    #   # 爬虫会自动从 base_url 提取 course_id，调用课程目录 API
    # }
    selectors = Column(JSON, nullable=False, default=dict)
    is_active = Column(Boolean, default=True, nullable=False)
    created_by = Column(Integer, ForeignKey("users.id"), nullable=False)
    created_at = Column(DateTime(timezone=True), default=datetime.utcnow)

    # Relationships
    creator = relationship("User", back_populates="site_configs")
    materials = relationship("Material", back_populates="site_config")
