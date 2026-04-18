import json
from fastapi import APIRouter, Depends, HTTPException
from db.db import get_db
from db.models.video import ProcessingStatus, Video, VisibilityStatus

from sqlalchemy.orm import Session
from sqlalchemy import or_
from db.redis_db import redis_client

from middleware.user_middleware import get_current_user


router = APIRouter()


@router.get("/all")
def get_all_videos(db: Session = Depends(get_db), user=Depends(get_current_user)):
    all_videos = (
        db.query(Video)
        .filter(
            Video.is_processing == ProcessingStatus.COMPLETED,
            Video.visibility == VisibilityStatus.PUBLIC,
        )
        .all()
    )

    return all_videos


@router.get("/")
def get_video_info(
    video_id: str, db: Session = Depends(get_db), user=Depends(get_current_user)
):
    cache_key = f"video:{video_id}"
    cached_data = redis_client.get(cache_key)


    if cached_data:
        data = json.loads(cached_data)
        if data is not None:
            return data

    video = (
        db.query(Video)
        .filter(
            Video.id == video_id,
            Video.is_processing == ProcessingStatus.COMPLETED,
            or_(
                Video.visibility == VisibilityStatus.PUBLIC,
                Video.visibility == VisibilityStatus.UNLISTED,
            ),
        )
        .first()
    )

    if not video:
        raise HTTPException(status_code=404, detail="Video not found")


    redis_client.setex(cache_key,3600, json.dumps(video.to_dict()))

    return video

@router.put("/")
def update_video_by_id(
    video_id: str,
    status: ProcessingStatus = ProcessingStatus.COMPLETED,
    db: Session = Depends(get_db),
):

    video=db.query(Video).filter(Video.id == video_id).first()

    if not video:
        raise HTTPException(404, "Video not found")
    
    video.is_processing = status

    db.commit()
    db.refresh(video)

    return video


