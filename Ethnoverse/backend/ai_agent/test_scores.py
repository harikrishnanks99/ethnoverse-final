import os
import sys

# Add the backend directory to path so we can import modules
sys.path.append(os.path.abspath("C:/Users/harik/OneDrive/Desktop/Main project code/agent/Ethnoverse/backend/ai_agent"))

from vector_store import semantic_search

def test_search():
    query = "explain about kalaripayattu"
    print(f"Query: {query}")
    print("-" * 40)
    
    results = semantic_search(query, k=5)
    for i, res in enumerate(results):
        print(f"Result {i+1}: Score = {res['score']:.4f}")
        print(f"Content: {res['page_content'][:100]}...")
        print()

if __name__ == "__main__":
    test_search()
