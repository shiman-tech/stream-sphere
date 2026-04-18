import os
from pathlib import Path
import boto3
import requests
from secret_keys import SecretKeys
import subprocess
from urllib.parse import quote

secret_keys = SecretKeys()


class VideoTranscoder:

    def __init__(self):
        self.s3_client = boto3.client(
            "s3",
            region_name=secret_keys.REGION_NAME,
            aws_access_key_id=secret_keys.AWS_ACCESS_KEY_ID,
            aws_secret_access_key=secret_keys.AWS_SECRET_ACCESS_KEY,
        )
        self.rekognition_client = boto3.client(
            "rekognition",
            region_name=secret_keys.REGION_NAME,
            aws_access_key_id=secret_keys.AWS_ACCESS_KEY_ID,
            aws_secret_access_key=secret_keys.AWS_SECRET_ACCESS_KEY,
        )

    def _get_content_type(self, file_path: str):
        if file_path.endswith(".m3u8"):
            return "application/vnd.apple.mpegurl"

        elif file_path.endswith(".ts"):
            return "video/MP2T"
        elif file_path.endswith(".mpd"):
            return "application/dash+xml"
        elif file_path.endswith(".m4s"):
            return "video/mp4"

    def download_video(self, local_path):

        self.s3_client.download_file(
            secret_keys.S3_BUCKET, secret_keys.S3_KEY, local_path
        )

    def moderate_video(self, input_path: str, workspace_dir: Path):
        frame_dir = workspace_dir / "moderation_frames"
        frame_dir.mkdir(exist_ok=True)

        sample_seconds = max(1, int(secret_keys.MODERATION_SAMPLE_EVERY_SECONDS))
        max_frames = max(1, int(secret_keys.MODERATION_MAX_FRAMES))

        extract_cmd = [
            "ffmpeg",
            "-hide_banner",
            "-loglevel",
            "error",
            "-i",
            input_path,
            "-vf",
            f"fps=1/{sample_seconds}",
            "-frames:v",
            str(max_frames),
            str(frame_dir / "frame_%03d.jpg"),
        ]
        extract_result = subprocess.run(extract_cmd, capture_output=True, text=True)
        if extract_result.returncode != 0:
            raise Exception(
                f"Failed to extract moderation frames: {extract_result.stderr}"
            )

        block_keywords = (
            "explicit nudity",
            "nudity",
            "sexual activity",
            "sex acts",
            "graphic violence",
            "violence",
        )
        review_keywords = (
            "suggestive",
            "revealing clothes",
            "physical violence",
            "weapons violence",
        )
        block_threshold = float(secret_keys.MODERATION_BLOCK_CONFIDENCE)
        review_threshold = float(secret_keys.MODERATION_REVIEW_CONFIDENCE)
        min_confidence = float(secret_keys.MODERATION_MIN_CONFIDENCE)

        block_matches = []
        review_matches = []

        frame_paths = sorted(frame_dir.glob("*.jpg"))
        if not frame_paths:
            raise Exception("No frames extracted for moderation.")

        for frame_path in frame_paths:
            with open(frame_path, "rb") as frame_file:
                image_bytes = frame_file.read()

            moderation = self.rekognition_client.detect_moderation_labels(
                Image={"Bytes": image_bytes},
                MinConfidence=min_confidence,
            )

            for label in moderation.get("ModerationLabels", []):
                confidence = float(label.get("Confidence", 0.0))
                names = [label.get("Name", ""), label.get("ParentName", "")]
                names_text = " ".join(names).lower().strip()

                if any(keyword in names_text for keyword in block_keywords):
                    block_matches.append((label.get("Name", "unknown"), confidence))
                elif any(keyword in names_text for keyword in review_keywords):
                    review_matches.append((label.get("Name", "unknown"), confidence))

        if block_matches:
            strongest_label, strongest_confidence = max(
                block_matches, key=lambda item: item[1]
            )
            if strongest_confidence >= block_threshold:
                return {
                    "decision": "BLOCK",
                    "reason": f"High confidence unsafe content: {strongest_label} ({strongest_confidence:.2f})",
                }

        if review_matches:
            strongest_label, strongest_confidence = max(
                review_matches, key=lambda item: item[1]
            )
            if strongest_confidence >= review_threshold:
                return {
                    "decision": "REVIEW",
                    "reason": f"Needs manual review: {strongest_label} ({strongest_confidence:.2f})",
                }

        return {
            "decision": "ALLOW",
            "reason": "No sexual or violent content detected above thresholds.",
        }

    def transcode_video(self, input_path, output_dir):

        # FFMPEG DASH COMMAND
        cmd = [
            "ffmpeg",
            "-y",
            "-threads",
            "0",
            "-i",
            input_path,
            "-filter_complex",
            "[0:v]split=2[v1][v2];"
            "[v1]scale=640:360:flags=fast_bilinear[360p];"
            "[v2]scale=1280:720:flags=fast_bilinear[720p]",
            # 360p
            "-map",
            "[360p]",
            "-c:v:0",
            "libx264",
            "-b:v:0",
            "600k",
            "-preset",
            "veryfast",
            "-crf",
            "28",
            "-g",
            "48",
            # 720p
            "-map",
            "[720p]",
            "-c:v:1",
            "libx264",
            "-b:v:1",
            "2500k",
            "-preset",
            "veryfast",
            "-crf",
            "28",
            "-g",
            "48",
            # Audio
            "-map",
            "0:a?",
            "-c:a",
            "aac",
            "-b:a",
            "96k",
            # DASH
            "-use_timeline",
            "1",
            "-use_template",
            "1",
            "-adaptation_sets",
            "id=0,streams=v id=1,streams=a",
            "-f",
            "dash",
            f"{output_dir}/manifest.mpd",
        ]

        # FFMPEG HLS COMMAND
        """cmd= [
            "ffmpeg",
            "-i",
            input_path,
            "-filter_complex",
            "[0:v]split=3[v1][v2][v3];"
            "[v1]scale=640:360:flags=fast_bilinear[360p];"
            "[v2]scale=1280:720:flags=fast_bilinear[720p];"
            "[v3]scale=1920:1080:flags=fast_bilinear[1080p]",
            "-map",
            "[360p]",
            "-map",
            "[720p]",
            "-map",
            "[1080p]",
            "-c:v",
            "libx264",
            "-preset",
            "veryfast",
            "-profile:v",
            "high",
            "-level:v",
            "4.1",
            "-g",
            "48",
            "-keyint_min",
            "48",
            "-sc_threshold",
            "0",
            "-b:v:0",
            "1000k",
            "-b:v:1",
            "4000k",
            "-b:v:2",
            "8000k",
            "-f",
            "hls",
            "-hls_time",
            "6",
            "-hls_playlist_type",
            "vod",
            "-hls_flags",
            "independent_segments",
            "-hls_segment_type",
            "mpegts",
            "-hls_list_size",
            "0",
            "-master_pl_name",
            "master.m3u8",
            "-var_stream_map",
            "v:0 v:1 v:2",
            "-streaming", "0",
            "-hls_segment_filename",
            f"{output_dir}/%v/segment_%03d.ts",
            f"{output_dir}/%v/playlist.m3u8",
        ]"""

        process = subprocess.run(cmd)

        if process.returncode != 0:
            print(process.stderr)
            raise Exception("Transcoding failed!")

    def upload_files(self, prefix: str, local_dir):
        for root, dirs, files in os.walk(local_dir):
            for file in files:
                local_path = os.path.join(root, file)
                s3_key = f"{prefix}/{os.path.relpath(local_path,local_dir)}"
                self.s3_client.upload_file(
                    local_path,
                    secret_keys.S3_PROCESSED_VIDEOS_BUCKET,
                    s3_key,
                    ExtraArgs={
                        "ACL": "public-read",
                        "ContentType": self._get_content_type(local_path),
                    },
                )

    def delete_raw_video(self):
        self.s3_client.delete_object(
            Bucket=secret_keys.S3_BUCKET, Key=secret_keys.S3_KEY
        )

    def process_video(self):
        work_dir = Path("/tmp/workspace")
        work_dir.mkdir(exist_ok=True)
        input_path = work_dir / "input.mp4"
        output_path = work_dir / "output"
        output_path.mkdir(exist_ok=True)
        try:
            self.download_video(input_path)
            try:
                moderation_result = self.moderate_video(str(input_path), work_dir)
            except Exception as moderation_error:
                print(f"Moderation failed; moving to manual review: {moderation_error}")
                self.update_video("IN_PROGRESS")
                return

            print(
                f"Moderation decision: {moderation_result['decision']} - {moderation_result['reason']}"
            )

            if moderation_result["decision"] == "BLOCK":
                self.delete_raw_video()
                self.update_video("FAILED")
                return

            if moderation_result["decision"] == "REVIEW":
                self.update_video("IN_PROGRESS")
                return

            self.transcode_video(str(input_path), str(output_path))
            self.upload_files(secret_keys.S3_KEY, str(output_path))
            self.update_video("COMPLETED")
        except Exception as processing_error:
            print(f"Processing failed: {processing_error}")
            self.update_video("FAILED")
            raise
        finally:
            if input_path.exists():
                input_path.unlink()
            if output_path.exists():
                import shutil

                shutil.rmtree(str(output_path))

    def update_video(self, status: str):
        try:
            encoded_video_id = secret_keys.S3_KEY
            response = requests.put(
                f"{secret_keys.BACKEND_URL}/videos?video_id={encoded_video_id}&status={status}"
            )
            print(response.json())
            return response.json()
        except Exception as e:
            print(e)


VideoTranscoder().process_video()
