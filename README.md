## Stream Sphere – YouTube‑Style Video Streaming Platform

Stream Sphere is a full‑stack YouTube‑style video platform.  
Users can sign up, upload videos and thumbnails, and stream processed multi‑resolution video content through a Flutter client backed by a FastAPI microservice architecture and an AWS‑based processing pipeline with **Rekognition content moderation** before publish.

---

## High‑Level Architecture

- **flutter_client** (Flutter app)
  - Mobile / desktop / web client built with Flutter and `flutter_bloc`.
  - Handles authentication, video browsing, and video upload.
- **Backend** (FastAPI service)
  - REST API for auth, video upload, metadata, and playback.
  - Persists users and videos in PostgreSQL and caches video metadata in Redis.
  - Issues pre‑signed S3 URLs for direct uploads from the client.
- **Consumer** (SQS → ECS trigger)
  - Long‑running worker that polls an AWS SQS queue for S3 upload events.
  - Starts an ECS Fargate task for transcoding whenever a new raw video is uploaded.
- **transcoder** (FFmpeg + moderation worker)
  - Containerized Python service that downloads raw videos from S3, runs **AWS Rekognition** content moderation on sampled frames, and only then transcodes allowed videos into multiple resolutions (DASH). Blocked uploads are rejected and removed from raw storage; borderline uploads are held for review.

Data flow (simplified):
1. User uploads video/thumbnail from the Flutter client via S3 pre‑signed URLs (from Backend).
2. S3 upload event is sent to SQS.
3. Consumer polls SQS and launches a transcoder ECS task.
4. Transcoder downloads raw video from S3 and runs **`moderate_video()`** (FFmpeg frame sampling → Rekognition `DetectModerationLabels`).
5. Based on moderation outcome:
   - **ALLOW** → FFmpeg transcode → upload processed outputs to S3 → Backend `PUT /videos?video_id=...&status=COMPLETED`
   - **BLOCK** → delete raw video from S3 → Backend `status=FAILED`
   - **REVIEW** → hold upload → Backend `status=IN_PROGRESS` (manual review)
6. Clients fetch public **completed** video metadata and play via a CDN/CloudFront URL.

---

## Technologies Used

- **Backend**
  - **Language / Framework**: Python, **FastAPI**, Uvicorn
  - **Auth & User Management**: AWS **Cognito** via `boto3`
  - **Database**: **PostgreSQL** (SQLAlchemy ORM)
  - **Cache**: **Redis** (for video metadata caching)
  - **Object Storage**: AWS **S3** (raw videos, thumbnails, processed videos)
  - **Messaging / Events**: AWS **SQS** (video processing queue)
  - **Other Python libs**:
    - `pydantic-settings`, `python-dotenv`
    - `psycopg2-binary` (PostgreSQL driver)
    - `redis`
- **Consumer / Transcoder Services**
  - Python, `boto3`, `pydantic_settings`, `python-dotenv`, `requests`
  - AWS **ECS Fargate** (tasks launched by Consumer)
  - **FFmpeg** (installed in the transcoder Docker image) for frame extraction and multi‑resolution DASH transcoding
  - AWS **Rekognition** (`DetectModerationLabels`) for sexual/violent content detection before publish
- **Flutter Client**
  - **Flutter** (Dart SDK ^3.9.2)
  - State management: **flutter_bloc**
  - Secure client storage: **flutter_secure_storage**, `shared_preferences`
  - Networking & JSON: `http`, `convert`
  - Video playback: **better_player** (from a git fork)
  - Media selection & UI: `image_picker`, `dotted_border`, `path`
- **Containerization / Orchestration**
  - **Docker** images for Backend and Transcoder
  - `docker-compose.yml` for local Backend + PostgreSQL + Redis
  - AWS ECS Fargate for scalable transcoder tasks

---

## Backend Service (`Backend`)

### Overview

The Backend is a FastAPI app exposing REST endpoints for:
- **Auth** (`/auth`): signup, confirm signup, login, refresh token, current user.
- **Upload** (`/upload/video`): creating pre‑signed S3 URLs and persisting upload metadata.
- **Videos** (`/videos`): listing all public videos, fetching single video details, and updating processing status.

Key files:
- `main.py` – FastAPI app setup, CORS, router registration, and DB initialization.
- `routes/auth.py` – User registration, login, token refresh, and profile retrieval, backed by AWS Cognito.
- `routes/upload.py` – Pre‑signed S3 URL generation for videos and thumbnails, and upload metadata storage.
- `routes/video.py` – Video listing, details, and processing status updates, with Redis caching for metadata.
- `db/models/user.py`, `db/models/video.py` – SQLAlchemy models.
- `db/db.py` – SQLAlchemy engine + session factory (uses `SecretKeys.POSTGRES_DB_URL`).
- `db/redis_db.py` – Redis client (used for per‑video metadata caching).
- `helper/auth_helper.py` – Cognito secret hash generation helper.
- `middleware/user_middleware.py` – Extracts and validates the current user from Cognito via the `access_token` cookie.

### Data Model

- **User**
  - `id` (int, PK)
  - `name`, `email`
  - `cognito_sub` (Cognito user identifier, unique)
- **Video**
  - `id` (text, PK – S3 key such as `videos/{user_sub}/{uuid}.mp4`)
  - `title`, `description`
  - `user_id` (FK → `users.cognito_sub`)
  - `video_s3_key` (original uploaded video key)
  - `visibility` (`PRIVATE`, `PUBLIC`, `UNLISTED`)
  - `is_processing` (`IN_PROGRESS`, `COMPLETED`, `FAILED`)

### Important Endpoints

- **Auth routes (`/auth`)**
  - `POST /auth/signup` – Creates Cognito user and stores a local user record.
  - `POST /auth/confirm-signup` – Confirms user via OTP from Cognito.
  - `POST /auth/login` – Authenticates against Cognito, sets `access_token` and `refresh_token` **HTTP‑only cookies**.
  - `POST /auth/refresh` – Uses refresh token to issue a new access token cookie.
  - `GET /auth/me` – Returns current authenticated user (via Cognito).

- **Upload routes (`/upload/video`)**
  - `GET /upload/video/url` – Returns a pre‑signed S3 PUT URL and `video_id` for raw video upload.
  - `GET /upload/video/url/thumbnail` – Returns a pre‑signed S3 PUT URL for the thumbnail image.
  - `POST /upload/video/metadata` – Accepts `UploadMetadata` (title, description, `video_id`, `video_s3_key`, visibility) and inserts a `Video` row with `is_processing=IN_PROGRESS`.

- **Video routes (`/videos`)**
  - `GET /videos/all` – Lists all **public** videos that have `is_processing=COMPLETED`.
  - `GET /videos?video_id=...` – Returns a single video, using Redis cache when available; supports `PUBLIC` and `UNLISTED` visibility.
  - `PUT /videos?video_id=...&status=...` – Updates processing status (used by the transcoder callback). Accepts `COMPLETED`, `FAILED`, or `IN_PROGRESS` (defaults to `COMPLETED` if omitted).

### Local Backend Setup

1. **Environment / secrets**
   - Implement `secret_keys.py` (already referenced) or set environment variables for:
     - `POSTGRES_DB_URL`
     - AWS credentials / region
     - Cognito client ID / secret
     - S3 bucket names and SQS queue URLs
2. **Install dependencies**:
   ```bash
   cd Backend
   pip install -r requirements.txt
   ```
3. **Run via Docker Compose** (Back‑end + DB + Redis):
   ```bash
   docker-compose up --build
   ```
   This exposes FastAPI on port **8000**, PostgreSQL on **5432**, and Redis on **6379**.

---

## Consumer Service (`Consumer`)

### Overview

The Consumer is a simple Python worker that:
- Polls an AWS **SQS** queue for new S3 event messages.
- For each video upload event, starts a **Fargate** task using ECS.

Key points:
- Uses `boto3` with region and queue URL from `SecretKeys`.
- In `main.py`, an infinite `poll_sqs()` loop calls:
  - `sqs.receive_message()` to fetch messages.
  - Extracts `bucket_name` and `s3_key` from S3 event records.
  - Calls `ecs.run_task()` with overrides:
    - Container name: `video-transcoder`
    - Environment variables: `S3_BUCKET`, `S3_KEY` (used by the transcoder).
  - Deletes the message from SQS once task is started.

### Dependencies

From `requirements.txt`:
- `boto3`, `pydantic_settings`, `python-dotenv`

---

## Transcoder Service (`transcoder`)

### Overview

The transcoder service runs as an ECS Fargate task:
- Downloads the raw video from S3 (`S3_BUCKET` / `S3_KEY`).
- Runs **content moderation** on sampled frames before any transcoding compute is spent.
- Transcodes allowed videos into multiple resolutions using **FFmpeg** and DASH.
- Uploads processed segments and manifests to a processed‑videos S3 bucket with public‑read ACL.
- Calls back to the Backend with an explicit processing status.

### Content Moderation Pipeline

Moderation runs **inside the transcoder** immediately after download and **before** `transcode_video()`:

```
Download raw video (S3)
        ↓
moderate_video()
  • FFmpeg extracts JPEG frames (sampled every N seconds, capped at M frames)
  • Rekognition DetectModerationLabels on each frame
  • Decision: ALLOW | BLOCK | REVIEW
        ↓
ALLOW  → transcode → upload processed → status COMPLETED
BLOCK  → delete raw S3 object      → status FAILED
REVIEW → hold for admin             → status IN_PROGRESS
```

**Decision logic** (configurable via environment / `secret_keys.py`):
- **BLOCK** – high‑confidence sexual or violent labels (e.g. explicit nudity, graphic violence) above `MODERATION_BLOCK_CONFIDENCE` (default 85%).
- **REVIEW** – softer or ambiguous labels (e.g. suggestive, weapons violence) above `MODERATION_REVIEW_CONFIDENCE` (default 70%).
- **ALLOW** – no labels above thresholds; pipeline continues to FFmpeg.

If moderation itself fails (e.g. frame extraction or Rekognition error), the worker **fails closed** to manual review (`IN_PROGRESS`) rather than auto‑publishing.

**Moderation environment variables** (transcoder task):

| Variable | Default | Purpose |
|----------|---------|---------|
| `MODERATION_MIN_CONFIDENCE` | `60.0` | Minimum Rekognition label confidence to consider |
| `MODERATION_BLOCK_CONFIDENCE` | `85.0` | Threshold for auto‑block |
| `MODERATION_REVIEW_CONFIDENCE` | `70.0` | Threshold for manual review |
| `MODERATION_SAMPLE_EVERY_SECONDS` | `3` | Extract ~1 frame every N seconds |
| `MODERATION_MAX_FRAMES` | `30` | Cap Rekognition API calls per video |

Key components:
- `Dockerfile`
  - Based on `python:3.11-slim`.
  - Installs **FFmpeg** via `apt-get` (used for both moderation frame extraction and DASH transcoding).
  - Installs Python dependencies from `requirements.txt` and runs `python main.py`.
- `main.py`
  - Defines `VideoTranscoder` class encapsulating:
    - S3 and **Rekognition** clients with region and credentials from `SecretKeys`.
    - `download_video()` – pulls the raw video into a local workspace.
    - `moderate_video()` – samples frames with FFmpeg, calls Rekognition, returns `ALLOW` / `BLOCK` / `REVIEW`.
    - `delete_raw_video()` – removes blocked content from the raw videos bucket.
    - `transcode_video()` – executes an FFmpeg command to generate multi‑resolution DASH (`manifest.mpd`).
    - `upload_files()` – recursively uploads the resulting files to the processed‑videos bucket, inferring correct `ContentType` and setting `ACL: public-read`.
    - `update_video(status)` – `PUT` to `BACKEND_URL/videos?video_id=S3_KEY&status=...`.
  - Orchestrates the full workflow in `process_video()` and cleans up temporary files.

### Dependencies

From `requirements.txt`:
- `boto3`, `pydantic_settings`, `python-dotenv`, `requests`

**IAM note:** the transcoder task role needs `rekognition:DetectModerationLabels` in addition to S3 read/write/delete on raw and processed buckets.

---

## Flutter Client (`flutter_client`)

### Overview

The Flutter application is the primary user interface for Stream Sphere:
- Handles **signup**, **login**, and **confirm signup** flows.
- Displays the home feed of processed videos.
- Allows users to upload a video + thumbnail and set video visibility.
- Plays back videos via `better_player` using a CloudFront/DASH or HLS URL.

Key features:
- **State management**: `flutter_bloc` (`AuthCubit`, `UploadVideoCubit`).
- **Networking**: `http` package, with authentication cookies handled manually using `flutter_secure_storage`.
- **Media selection**: `image_picker` for thumbnails and videos.
- **Storage**: secure token storage via `flutter_secure_storage` and `shared_preferences`.
- **Video playback**: `better_player` from a git fork to support advanced streaming features.

### Important Files

- `lib/main.dart`
  - Sets up `MultiBlocProvider` with `AuthCubit` and `UploadVideoCubit`.
  - On startup, calls `AuthCubit.isAuthenticated()` to decide which screen to show.
  - Routes:
    - Shows `SignupPage` by default.
    - Navigates to `HomePage` on successful login.
    - Shows `LoginPage` on auth errors.
- `lib/pages/auth/login_page.dart` / `signup_page.dart`
  - Login/Signup forms with validation.
  - Dispatch BLoC events (`loginUser`, `signUpUser`) and respond to success/error with snackbars and navigation.
- `lib/pages/home_page.dart`
  - Fetches all public videos via `VideoService.getVideos()`.
  - Renders a scrollable list of video thumbnails and titles.
  - On tap, navigates to `VideoPlayerPage` (in `pages/upload_video/video_player_page.dart`) for playback.
- `lib/pages/upload_page.dart`
  - UI for selecting thumbnail & video files, entering title/description, and selecting visibility (`PRIVATE`, `PUBLIC`, `UNLISTED`).
  - Uses `UploadVideoCubit.uploadVideo()` to orchestrate pre‑signed URL retrieval, file uploads, and metadata submission.
- `lib/services/video_service.dart`
  - Uses `http` to call Backend (`/videos/all`) and attaches `access_token` as a cookie header read from `flutter_secure_storage`.

### Flutter Dependencies (from `pubspec.yaml`)

- Core:
  - `flutter`, `cupertino_icons`
- Networking & JSON:
  - `http`, `convert`
- State & storage:
  - `flutter_bloc`, `flutter_secure_storage`, `shared_preferences`
- Media & UI helpers:
  - `dotted_border`, `image_picker`, `path`
- Video playback:
  - `better_player` from git (`https://github.com/Lo4D/better-player-ultra.git`)

### Running the Flutter App

1. Install Flutter (with SDK ≥ 3.9.2).
2. Fetch dependencies:
   ```bash
   cd flutter_client
   flutter pub get
   ```
3. Make sure the Backend URL in services (e.g. `VideoService.backendUrl`) and any auth/upload services point to your running backend (adjust IP/port as needed).
4. Run on your desired platform:
   ```bash
   flutter run
   ```

---

## Local Development & Deployment Notes

- **Local development**
  - Run Backend via `docker-compose` or directly with Uvicorn.
  - Point Flutter client’s backend URLs to `http://localhost:8000` or your LAN IP.
  - You can mock AWS resources (S3, SQS, Cognito) or point to real AWS resources via proper credentials and `SecretKeys` configuration.
- **Production / cloud deployment**
  - Backend and Transcoder images are Dockerized and can be deployed to ECS, EKS, or other container platforms.
  - Consumer can run as a service (e.g., ECS service, EC2, or container) with appropriate IAM permissions.
  - Use CloudFront or another CDN in front of the processed‑videos S3 bucket for efficient global streaming.

---

## Project Structure (Summary)

- `Backend/` – FastAPI app, SQLAlchemy models, Dockerfile, and docker‑compose for API + DB + Redis.
- `Consumer/` – SQS polling worker that launches ECS Fargate transcoder tasks.
- `transcoder/` – Rekognition moderation + FFmpeg transcoding worker container.
- `flutter_client/` – Flutter/BLoC client application for auth, upload, and playback.

This README is generated based on the current codebase; update it as you evolve Stream Sphere’s features and infrastructure.


