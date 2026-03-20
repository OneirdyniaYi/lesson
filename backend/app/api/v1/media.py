"""
media.py - 媒体文件 API
提供从数据库读取媒体资源的端点，供前端渲染图片和播放音频/视频使用。
不需要鉴权，任何人可访问。
"""
from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import Response
from sqlalchemy.orm import Session

from app.api.deps import get_db
from app.models.media_asset import MediaAsset

router = APIRouter()


@router.get("/{asset_id}", response_class=Response)
async def get_media_asset(
    asset_id: int,
    db: Session = Depends(get_db),
):
    """
    根据 asset_id 从数据库读取媒体文件内容，以正确的 Content-Type 返回二进制响应。
    前端通过 /api/v1/media/{asset_id} 获取图片、音频、视频等媒体资源。
    """
    asset = db.query(MediaAsset).filter(MediaAsset.id == asset_id).first()
    if not asset:
        raise HTTPException(status_code=404, detail="Media asset not found")

    if asset.data is None:
        raise HTTPException(status_code=404, detail="Media asset data is empty")

    # 设置 Content-Type
    content_type = asset.mime_type or "application/octet-stream"

    # 设置合理的 Cache-Control，媒体文件不会变化，可以缓存较长时间
    headers = {
        "Cache-Control": "public, max-age=86400",
    }
    if asset.filename:
        headers["Content-Disposition"] = f'inline; filename="{asset.filename}"'

    return Response(
        content=asset.data,
        media_type=content_type,
        headers=headers,
    )
