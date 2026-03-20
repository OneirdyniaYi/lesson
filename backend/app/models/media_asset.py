from datetime import datetime
from sqlalchemy import Column, Integer, String, Text, DateTime, ForeignKey, LargeBinary
from sqlalchemy.orm import relationship
from app.database import Base


class MediaAsset(Base):
    __tablename__ = "media_assets"

    id = Column(Integer, primary_key=True, index=True)
    material_id = Column(Integer, ForeignKey("materials.id"), nullable=False)
    site_config_id = Column(Integer, ForeignKey("site_configs.id"), nullable=False)

    url = Column(String(2048), nullable=False)          # 原始 URL
    file_type = Column(String(20), nullable=False)       # image / audio / video / other
    mime_type = Column(String(100), nullable=True)       # e.g. image/jpeg, audio/mpeg
    filename = Column(String(512), nullable=True)        # 从 URL 或 Content-Disposition 提取的文件名

    data = Column(LargeBinary, nullable=True)            # 二进制内容
    file_size = Column(Integer, nullable=True)           # 字节数

    created_at = Column(DateTime(timezone=True), default=datetime.utcnow)

    # Relationships
    material = relationship("Material", back_populates="media_assets")
    site_config = relationship("SiteConfig")
