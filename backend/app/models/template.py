from datetime import datetime
from sqlalchemy import Column, Integer, String, Text, Boolean, JSON, DateTime, ForeignKey
from sqlalchemy.orm import relationship
from sqlalchemy.sql import func
from app.database import Base


class Template(Base):
    __tablename__ = "templates"

    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(255), nullable=False)
    description = Column(String(1024), nullable=True)
    # Markdown template content with {{variable}} placeholders
    content = Column(Text, nullable=False)
    # variables JSON format:
    # [
    #   {"name": "subject", "label": "学科", "type": "string", "required": true},
    #   {"name": "grade", "label": "年级", "type": "string", "required": true}
    # ]
    variables = Column(JSON, nullable=False, default=list)
    created_by = Column(Integer, ForeignKey("users.id"), nullable=False)
    is_public = Column(Boolean, default=False, nullable=False)
    created_at = Column(DateTime(timezone=True), default=datetime.utcnow)
    updated_at = Column(DateTime(timezone=True), default=datetime.utcnow, onupdate=datetime.utcnow)

    # Relationships
    creator = relationship("User", back_populates="templates")
    lesson_plans = relationship("LessonPlan", back_populates="template")
