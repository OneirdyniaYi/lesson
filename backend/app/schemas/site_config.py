from pydantic import BaseModel, HttpUrl, model_validator
from typing import Optional, Dict, Any
from datetime import datetime


class SiteConfigCreate(BaseModel):
    name: str
    base_url: str
    description: Optional[str] = None
    selectors: Dict[str, Any] = {}
    is_active: bool = True

    @model_validator(mode="before")
    @classmethod
    def accept_css_selectors_alias(cls, data):
        """Accept 'css_selectors' as alias for 'selectors' (frontend compatibility)."""
        if isinstance(data, dict):
            if "css_selectors" in data and "selectors" not in data:
                data["selectors"] = data.pop("css_selectors")
            elif "css_selectors" in data:
                data.pop("css_selectors")
            # Also accept 'target_url' as alias for 'base_url'
            if "target_url" in data and "base_url" not in data:
                data["base_url"] = data.pop("target_url")
            elif "target_url" in data:
                data.pop("target_url")
        return data


class SiteConfigUpdate(BaseModel):
    name: Optional[str] = None
    base_url: Optional[str] = None
    description: Optional[str] = None
    selectors: Optional[Dict[str, Any]] = None
    is_active: Optional[bool] = None

    @model_validator(mode="before")
    @classmethod
    def accept_css_selectors_alias(cls, data):
        """Accept 'css_selectors' as alias for 'selectors' (frontend compatibility)."""
        if isinstance(data, dict):
            if "css_selectors" in data and "selectors" not in data:
                data["selectors"] = data.pop("css_selectors")
            elif "css_selectors" in data:
                data.pop("css_selectors")
            # Also accept 'target_url' as alias for 'base_url'
            if "target_url" in data and "base_url" not in data:
                data["base_url"] = data.pop("target_url")
            elif "target_url" in data:
                data.pop("target_url")
        return data


class SiteConfigResponse(BaseModel):
    id: int
    name: str
    base_url: str
    description: Optional[str]
    selectors: Dict[str, Any]
    is_active: bool
    created_by: int
    created_at: datetime

    # Aliases for frontend compatibility
    @property
    def css_selectors(self) -> Dict[str, Any]:
        return self.selectors

    @property
    def target_url(self) -> str:
        return self.base_url

    class Config:
        from_attributes = True

    def model_dump(self, **kwargs):
        """Override to include frontend-compatible field names."""
        data = super().model_dump(**kwargs)
        data["css_selectors"] = data["selectors"]
        data["target_url"] = data["base_url"]
        return data


class SiteConfigTestResult(BaseModel):
    success: bool
    url: str
    title: Optional[str] = None
    content_preview: Optional[str] = None
    sections_count: int = 0
    has_next_page: bool = False
    error: Optional[str] = None

