import asyncio
from unittest.mock import MagicMock, patch
import sys
import os

# Add local directory to path so we can import modules
sys.path.append(os.getcwd())

# Mock dependencies BEFORE importing agent
sys.modules["langchain_core"] = MagicMock()
sys.modules["langchain_core.documents"] = MagicMock()
# Define a simple Document class for testing
class Document:
    def __init__(self, page_content, metadata=None):
        self.page_content = page_content
        self.metadata = metadata or {}

# Patch the Document class in agent module after import
# We will do this by patching agent.Document within the test function or global scope if possible

sys.modules["langchain_core.messages"] = MagicMock()
sys.modules["langchain_chroma"] = MagicMock()
sys.modules["langchain_google_genai"] = MagicMock()
sys.modules["langchain_community"] = MagicMock()
sys.modules["langchain_community.embeddings"] = MagicMock()
sys.modules["langchain_openai"] = MagicMock()
sys.modules["neo4j"] = MagicMock()
sys.modules["chromadb"] = MagicMock()
sys.modules["chromadb.config"] = MagicMock()

sys.modules["langgraph"] = MagicMock()
sys.modules["langgraph.graph"] = MagicMock()
sys.modules["langgraph.pregel"] = MagicMock()

# Mock tools package structure
tools_mock = MagicMock()
sys.modules["tools"] = tools_mock
sys.modules["tools.moderation"] = MagicMock()
sys.modules["tools.extraction"] = MagicMock()

# Mock specific functions that agent.py imports
from models import ModerationResult, ExtractionResult

async def mock_moderate_text(text):
    return {"is_approved": True}

async def mock_extract_knowledge(text, content_id):
    return {
        "knowledge_graph": {
            "entities": [{"name": "Saffron", "type": "Spice"}],
            "relationships": []
        }
    }

# Patch tools and stores
with patch("tools.moderation.moderate_text", side_effect=mock_moderate_text), \
     patch("tools.extraction.extract_knowledge", side_effect=mock_extract_knowledge), \
     patch("vector_store.get_vector_store") as mock_get_vs, \
     patch("graph_store.GraphStore") as MockGraphStore:

    # Setup Mocks
    mock_vs = MagicMock()
    mock_get_vs.return_value = mock_vs
    
    mock_gs_instance = MagicMock()
    MockGraphStore.return_value = mock_gs_instance
    
    # Mock workflow.compile() returning an app with ainvoke
    mock_app = MagicMock()
    # ainvoke must be an async method
    mock_app.ainvoke = MagicMock(side_effect=lambda x: asyncio.Future()) 
    # Better: use AsyncMock if available (python 3.8+) or just return a future
    async def async_return(inputs):
        return {
            "moderation_result": {"is_approved": True},
            "extraction_result": {"knowledge_graph": {"entities": []}},
            "final_response": {"status": "ingested"}
        }
    mock_app.ainvoke = async_return
    
    # REVISED STRATEGY: Test ingestion_node directly
    import agent
    # Inject our local Document class
    agent.Document = Document
    from agent import ingestion_node, AgentState
    
    # We need to intercept the workflow compile to return our mock app
    # But since we import agent, it compiles at module level.
    # We can patch agent.app
    agent.app = mock_app
    
    async def run_test():
        print("Starting Node Logic Test...")
        print("--------------------------------")
        
        state = {
            "content": "Saffron is great.",
            "content_id": "content_abc",
            "user_id": "user_123",
            "content_type": "direct_text",
            "community_id": "community_spices",
            "moderation_result": {"is_approved": True},
            "extraction_result": {"knowledge_graph": {"entities": []}},
            "final_response": {}
        }
        
        print("Invoking ingestion_node...")
        result = await ingestion_node(state)
        print(f"Node Result: {result}")
        
        print("\nVerifications:")
        
        # 1. Check Vector Store
        if mock_vs.add_documents.called:
             print("[PASS] Vector Store `add_documents` called.")
             # Inspect the document metadata
             docs = mock_vs.add_documents.call_args[0][0]
             print(f"       Metadata: {docs[0].metadata}")
             if docs[0].metadata.get("source") == "direct_text":
                 print("[PASS] content_type 'direct_text' correctly saved in metadata.")
             else:
                 print(f"[FAIL] Expected 'direct_text' in metadata, got: {docs[0].metadata.get('source')}")
        else:
             print("[FAIL] Vector Store `add_documents` NOT called.")

        # 2. Check Graph Store
        if mock_gs_instance.add_extraction_result.called:
             print("[PASS] Graph Store `add_extraction_result` called.")
        else:
             print("[FAIL] Graph Store `add_extraction_result` NOT called.")

    if __name__ == "__main__":
        asyncio.run(run_test())
