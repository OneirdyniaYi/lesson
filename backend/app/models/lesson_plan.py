from datetime import datetime
from sqlalchemy import Column, Integer, String, Text, Boolean, JSON, DateTime, ForeignKey
from sqlalchemy.orm import relationship
from sqlalchemy.sql import func
from app.database import Base


class LessonPlan(Base):
    __tablename__ = "lesson_plans"

    id = Column(Integer, primary_key=True, index=True)
    title = Column(String(512), nullable=False)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    template_id = Column(Integer, ForeignKey("templates.id"), nullable=True)
    material_id = Column(Integer, ForeignKey("materials.id"), nullable=True)
    material_ids = Column(JSON, nullable=True, default=list)  # Multiple material IDs
    content = Column(Text, nullable=False)  # Final Markdown content
    variables_data = Column(JSON, nullable=True, default=dict)  # Filled variable values
    ai_generated = Column(Boolean, default=False, nullable=False)
    ai_model = Column(String(100), nullable=True)
    created_at = Column(DateTime(timezone=True), default=datetime.utcnow)
    updated_at = Column(DateTime(timezone=True), default=datetime.utcnow, onupdate=datetime.utcnow)

    # Relationships
    user = relationship("User", back_populates="lesson_plans")
    template = relationship("Template", back_populates="lesson_plans")
    material = relationship("Material", back_populates="lesson_plans")
