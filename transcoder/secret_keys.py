from pydantic_settings import BaseSettings
from dotenv import load_dotenv

load_dotenv()


class SecretKeys(BaseSettings):

    REGION_NAME: str =""
    AWS_ACCESS_KEY_ID: str =""
    AWS_SECRET_ACCESS_KEY: str =""
    S3_BUCKET: str =""
    S3_KEY: str =""

    S3_PROCESSED_VIDEOS_BUCKET : str=""
    BACKEND_URL : str=""
    MODERATION_MIN_CONFIDENCE: float = 60.0
    MODERATION_BLOCK_CONFIDENCE: float = 85.0
    MODERATION_REVIEW_CONFIDENCE: float = 70.0
    MODERATION_SAMPLE_EVERY_SECONDS: int = 3
    MODERATION_MAX_FRAMES: int = 30