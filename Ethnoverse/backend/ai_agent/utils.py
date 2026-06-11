import os
import asyncio
import logging
from langchain_google_genai import ChatGoogleGenerativeAI
from langchain_community.chat_models import ChatOllama
from langchain_openai import ChatOpenAI
from google.api_core.exceptions import ResourceExhausted, TooManyRequests

logger = logging.getLogger(__name__)

class GeminiKeyManager:
    def __init__(self):
        keys_str = os.getenv("GEMINI_API_KEYS") or os.getenv("GOOGLE_API_KEY") or ""
        self.keys = [k.strip() for k in keys_str.split(",") if k.strip()]
        self.current_index = 0
        self.lock = asyncio.Lock()

    def get_current_key(self):
        if not self.keys:
            raise ValueError("No Gemini API keys found in environment variables (GEMINI_API_KEYS or GOOGLE_API_KEY).")
        return self.keys[self.current_index]

    async def rotate_key(self):
        async with self.lock:
            old_index = self.current_index
            self.current_index = (self.current_index + 1) % len(self.keys)
            if old_index != self.current_index:
                logger.warning(f"Rotated Gemini API key. Using key index {self.current_index} of {len(self.keys)}.")
            return self.keys[self.current_index]

# Global instance
key_manager = GeminiKeyManager()

def get_llm():
    """
    Factory function to return the LLM instance based on environment configuration.
    """
    provider = os.getenv("LLM_PROVIDER", "gemini").lower()
    
    if provider == "gemini":
        api_key = key_manager.get_current_key()
        return ChatGoogleGenerativeAI(model="gemini-2.5-flash", google_api_key=api_key, temperature=0, max_retries=1)
    
    elif provider == "ollama":
        base_url = os.getenv("OLLAMA_BASE_URL", "http://host.docker.internal:11434")
        model = os.getenv("OLLAMA_MODEL", "llama3") # Default to llama3 or user choice
        return ChatOllama(base_url=base_url, model=model, temperature=0)
    
    elif provider == "openai":
        return ChatOpenAI(model="gpt-4-turbo-preview", temperature=0)
        
    else:
        raise ValueError(f"Unsupported LLM_PROVIDER: {provider}")

async def execute_with_llm_retry(operation, max_retries=None):
    """
    Wrapper function to execute an LLM operation with key rotation on quota exhaustion.
    `operation` is an async function that takes an LLM instance.
    """
    if max_retries is None:
        max_retries = len(key_manager.keys) if key_manager.keys else 3
        
    for attempt in range(max_retries):
        llm = get_llm()
        try:
            return await operation(llm)
        except (ResourceExhausted, TooManyRequests) as e:
            if attempt < max_retries - 1:
                logger.warning(f"Rate limit or quota reached on attempt {attempt+1}. Rotating key...")
                await key_manager.rotate_key()
            else:
                logger.error("All retries exhausted for LLM operation.")
                raise e
        except Exception as e:
            # For other exceptions, if it happens to be a rate limit masquerading as another error from Langchain
            if "429" in str(e) or "ResourceExhausted" in str(e) or "quota" in str(e).lower():
                if attempt < max_retries - 1:
                    logger.warning(f"Possible rate limit encountered on attempt {attempt+1}: {e}. Rotating key...")
                    await key_manager.rotate_key()
                    continue
            raise e
