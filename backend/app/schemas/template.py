from pydantic import BaseModel
from typing import Optional, List, Dict, Any
from datetime import datetime


class TemplateVariable(BaseModel):
    name: str
    label: str
    type: str = "string"  # string, text, number, select
    required: bool = True
    default: Optional[str] = None
    options: Optional[List[str]] = None  # For select type


class TemplateCreate(BaseModel):
    name: str
    description: Optional[str] = None
    content: str
    variables: List[TemplateVariable] = []
    is_public: bool = False


class TemplateUpdate(BaseModel):
    name: Optional[str] = None
    description: Optional[str] = None
    content: Optional[str] = None
    variables: Optional[List[TemplateVariable]] = None
    is_public: Optional[bool] = None


class TemplateResponse(BaseModel):
    id: int
    name: str
    description: Optional[str]
    content: str
    variables: List[Dict[str, Any]]
    created_by: int
    is_public: bool
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True


class TemplateListResponse(BaseModel):
    id: int
    name: str
    description: Optional[str]
    variables: List[Dict[str, Any]]
    created_by: int
    is_public: bool
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True
