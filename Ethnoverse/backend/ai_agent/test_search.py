import asyncio
import json
import httpx

async def test_search():
    async with httpx.AsyncClient() as client:
        # Example semantic query that should trigger entity extraction
        query = {
            "query": "What are the rules regarding the use of saffron in culinary traditions?", 
            "limit": 5,
            "threshold": 1.5
        }
        try:
            response = await client.post("http://localhost:8000/search", json=query)
            print("Status Code:", response.status_code)
            if response.status_code == 200:
                print("Response JSON:")
                print(json.dumps(response.json(), indent=2))
            else:
                print("Error Details:", response.text)
        except Exception as e:
            print("Connection failed. Is the server running?", str(e))

if __name__ == "__main__":
    asyncio.run(test_search())
