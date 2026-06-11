import os
import boto3
import google.generativeai as genai
from botocore.exceptions import NoCredentialsError, ClientError
import logging
from fastapi import HTTPException
import requests
import asyncio
from google.api_core.exceptions import ResourceExhausted, TooManyRequests

# Configure logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger(__name__)

# Load required environment variables for Gemini and AWS
try:
    S3_BUCKET_NAME = os.environ['S3_BUCKET_NAME']
    AWS_ACCESS_KEY_ID = os.environ['AWS_ACCESS_KEY_ID']
    AWS_SECRET_ACCESS_KEY = os.environ['AWS_SECRET_ACCESS_KEY']
    AWS_REGION = os.environ.get('AWS_REGION', 'us-east-1')
except KeyError as e:
    logger.error(f"FATAL: Environment variable {e} is not set. The application cannot start.")
    raise SystemExit(f"Error: Missing required environment variable: {e}")

from botocore.config import Config

# Configure the clients
class GeminiKeyManager:
    def __init__(self):
        keys_str = os.environ.get("GEMINI_API_KEYS") or os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY") or ""
        self.keys = [k.strip() for k in keys_str.split(",") if k.strip()]
        self.current_index = 0
        self.lock = asyncio.Lock()

    def get_current_key(self):
        if not self.keys:
            raise ValueError("No Gemini API keys found in environment variables.")
        return self.keys[self.current_index]

    async def rotate_key(self):
        async with self.lock:
            old_index = self.current_index
            self.current_index = (self.current_index + 1) % len(self.keys)
            if old_index != self.current_index:
                logger.warning(f"Rotated Gemini API key. Using key index {self.current_index} of {len(self.keys)}.")
            return self.keys[self.current_index]

key_manager = GeminiKeyManager()
try:
    genai.configure(api_key=key_manager.get_current_key())
except ValueError as e:
    logger.error(f"FATAL: {e}")
    raise SystemExit(f"Error: {e}")
s3_client = boto3.client(
    's3',
    aws_access_key_id=AWS_ACCESS_KEY_ID,
    aws_secret_access_key=AWS_SECRET_ACCESS_KEY,
    region_name=AWS_REGION,
    config=Config(s3={'addressing_style': 'path'})
)

async def process_audio_transcription(file, filename: str, content_type: str, user_id: str) -> str:
    """
    1. Uploads audio to S3.
    2. Transcribes audio using Google Gemini.
    3. Saves transcript to S3.
    """
    logger.info(f"Starting transcription process for file: {filename} for user: {user_id}")

    # Define user-specific paths
    s3_audio_key = f"private/{user_id}/audio/{filename}"
    s3_transcript_key = f"private/{user_id}/transcripts/{os.path.splitext(filename)[0]}.txt"

    try:
        file_content = file.read()
    finally:
        file.close()
    
    logger.info(f"Read {len(file_content)} bytes from uploaded file.")

    # Upload original audio to user's private S3 folder
    try:
        s3_client.put_object(Bucket=S3_BUCKET_NAME, Key=s3_audio_key, Body=file_content)
        logger.info(f"Uploaded audio '{s3_audio_key}' to S3 for user '{user_id}'.")
    except Exception as e:
        logger.error(f"S3 upload failed for user '{user_id}'.", exc_info=True)
        raise HTTPException(status_code=500, detail="Failed to upload audio to S3.")

    # Transcribe using Gemini API
    try:
        logger.info("Sending audio data directly to Google for transcription...")

        audio_part = {
            "mime_type": content_type,
            "data": file_content
        }

        prompt = """Transcribe the following audio file accurately and clearly to text
        transalate the audio into english language if not in english"""
        
        max_retries = len(key_manager.keys) if key_manager.keys else 3
        response = None
        
        for attempt in range(max_retries):
            try:
                # We re-configure inside the loop in case it changed
                # It's not strictly thread-safe across concurrent requests in google.generativeai, 
                # but standard practice if we must rotate at the library level
                genai.configure(api_key=key_manager.get_current_key())
                model = genai.GenerativeModel('models/gemini-2.5-flash')
                response = model.generate_content([prompt, audio_part])
                break # Success
            except Exception as e:
                if "429" in str(e) or "quota" in str(e).lower() or isinstance(e, (ResourceExhausted, TooManyRequests)):
                    if attempt < max_retries - 1:
                        logger.warning(f"Rate limit or quota reached on attempt {attempt+1}. Rotating key...")
                        await key_manager.rotate_key()
                        continue
                raise e
        
        transcribed_text = response.text.strip()
        
        if not transcribed_text:
             logger.warning(f"Empty transcription for '{filename}' for user '{user_id}'.")
             raise HTTPException(status_code=500, detail="Transcription failed: Gemini returned an empty response.")
        
        logger.info(f"Successfully transcribed audio for user '{user_id}'.")
        
    except Exception as e:
        logger.error(f"GEMINI API FAILED for user '{user_id}': {e}", exc_info=True)
        raise HTTPException(status_code=500, detail="Error during transcription with the AI service.")

    # Save transcription text to user's private S3 folder
    try:
        s3_client.put_object(
            Bucket=S3_BUCKET_NAME,
            Key=s3_transcript_key,
            Body=transcribed_text.encode('utf-8')
        )
        logger.info(f"Saved transcription to '{s3_transcript_key}' in S3 for user '{user_id}'.")
    except Exception as e:
        logger.warning(f"Could not save transcript to S3 for user '{user_id}'. Error: {e}")

    # Generate Presigned URL for the frontend to play the audio
    try:
        presigned_url = s3_client.generate_presigned_url(
            'get_object',
            Params={'Bucket': S3_BUCKET_NAME, 'Key': s3_audio_key},
            ExpiresIn=604800  # 7 days
        )
        logger.info(f"Generated presigned URL for audio: {s3_audio_key}")
    except Exception as e:
        logger.warning(f"Could not generate presigned URL: {e}")
        presigned_url = None

    return {
        "transcription": transcribed_text,
        "file_url": presigned_url
    }