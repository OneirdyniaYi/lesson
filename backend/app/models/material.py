from datetime import datetime
from sqlalchemy import Column, Integer, String, Text, DateTime, ForeignKey, JSON
from sqlalchemy.orm import relationship
from sqlalchemy.sql import func
from app.database import Base


class Material(Base):
    __tablename__ = "materials"

    id = Column(Integer, primary_key=True, index=True)
    site_config_id = Column(Integer, ForeignKey("site_configs.id"), nullable=False)
    title = Column(String(512), nullable=False)
    subject = Column(String(255), nullable=True)
    grade_level = Column(String(100), nullable=True)
    content = Column(Text, nullable=False)  # Structured Markdown content
    chapter = Column(String(255), nullable=True)
    section = Column(String(255), nullable=True)
    page_url = Column(String(2048), nullable=True)
    crawled_at = Column(DateTime(timezone=True), nullable=True)
    raw_json = Column(JSON, nullable=True)  # Raw API JSON response from crawler
    created_at = Column(DateTime(timezone=True), default=datetime.utcnow)

    # Relationships
    site_config = relationship("SiteConfig", back_populates="materials")
    lesson_plans = relationship("LessonPlan", back_populates="material")
    media_assets = relationship("MediaAsset", back_populates="material", cascade="all, delete-orphan")
