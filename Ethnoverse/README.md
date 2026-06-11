# Ethnoverse

Ethnoverse is a digital platform designed to preserve implicit cultural knowledge by enabling communities to record, protect, and share valuable generational wisdom. It serves as a bridge between traditional oral histories and modern digital archiving, ensuring that intangible heritage—such as folklore, ecological understanding, and traditional practices—remains accessible for future generations.

## 📖 Vision

A vast repository of local knowledge resides with community elders and members, forming the foundation of cultural identity. However, this intangible heritage is often undocumented and at risk of disappearing. Ethnoverse addresses this by providing a cloud-native, AI-integrated platform where fragmented oral and written materials are unified into a structured, searchable, and interactive archive.

## ✨ Key Features

- Multimodal Data Ingestion:
  - Audio Transcription: Automated conversion of spoken audio into searchable text using cloud AI models.
  - Handwriting Recognition: Digitization of handwritten documents (journals, manuscripts, field notes) into machine-readable text via OCR.
- AI Community Administrator:
  - An autonomous AI agent manages platform governance, verifies content quality, and enforces community rules and norms.
  - Solves the "successor problem" by ensuring continuity of community administration and preventing knowledge loss due to dormant administrators.
- Knowledge Graph & Semantic Search (GraphRAG):
  - Entity Extraction: Uses LangChain and Gemini-family models to extract concepts, people, places, and cultural artifacts.
  - Knowledge Graph: Persists structured relationships in Neo4j and supports advanced traversal queries.
  - Hybrid Search: Combines vector search (ChromaDB with embeddings) and GraphRAG orchestration for context-aware retrieval.
- Persistent Archival: Designed for long-term, cloud-native archival and export to durable storage systems.

## 🏗️ Architecture & Tech Stack

The system follows a microservices architecture. High-level components:

- Frontend
  - Framework: React (Vite)
  - Routing: React Router
  - Visualizations: react-force-graph-2d / three for interactive knowledge graph exploration

- Backend Microservices (Python 3.x + FastAPI)
  - `auth_service`: JWT-based authentication (PyJWT)
  - `transcription_service`: Integrates with Google Generative AI and Boto3 for audio transcription workflows
  - `handwriting_service`: Uses Google Cloud Vision API for OCR
  - `ai_agent`: Core AI layer built with LangChain and LangGraph; manages GraphRAG workflows, Neo4j ingestion, and semantic search (ChromaDB)

- Infrastructure & Data Stores
  - Graph DB: Neo4j
  - Vector DB: ChromaDB
  - Cache / Broker: Redis
  - Containerization: Docker & Docker Compose

## 📂 Repository Structure

```
Ethnoverse/
├── frontend-app/           # React Frontend (Vite)
│   ├── src/                # Frontend source code
│   └── package.json
├── backend/                # Backend Microservices
│   ├── auth_service/       # Authentication Service (FastAPI)
│   ├── audio_transcription/# Speech-to-Text Service (FastAPI)
│   ├── handwriting_service/# OCR Service (FastAPI)
│   ├── ai_agent/           # Core AI & GraphRAG Service (FastAPI)
│   ├── docker-compose.yml  # Local development orchestration
│   └── docker-compose.prod.yml # Production orchestration
├── deploy-ec2.sh
├── deploy-aws.ps1
└── README.md
```

## 🚀 Getting Started

### Prerequisites

- Docker and Docker Compose
- Node.js (optional — to run the frontend separately)
- Google Cloud credentials for Gemini LLM and Vision API (place `google-cloud-key.json` or configure via environment variables)

### Running the full stack (recommended)

1. Clone the repository

```bash
git clone <repository-url>
cd Ethnoverse
```

2. Configure environment variables

Create `.env` files inside the relevant backend service folders (e.g., `backend/auth_service`, `backend/ai_agent`, `backend/audio_transcription`, `backend/handwriting_service`) and ensure any required credential files (e.g., `google-cloud-key.json`) are placed according to the `docker-compose.yml` mounts.

3. Build and start with Docker Compose

```bash
cd backend
docker-compose up --build
```

4. Access the running services

- Frontend: http://localhost:5173
- Auth API Docs: http://localhost:8001/docs
- Audio Transcription API Docs: http://localhost:8000/docs
- AI Agent API Docs: http://localhost:8002/docs
- Handwriting Service API Docs: http://localhost:8003/docs
- Neo4j Browser: http://localhost:7474

Notes: Ports above reflect the development `docker-compose.yml` defaults; consult `backend/docker-compose.yml` for exact mappings.

## ✅ Work Completed So Far

- Microservices scaffold: `auth_service`, `audio_transcription`, `handwriting_service`, `ai_agent` exist under `backend/`.
- Frontend scaffold: `frontend-app` (Vite + React) with initial pages and visualization components.
- Docker Compose files for local development and production orchestration.

## 🔭 Roadmap & Next Steps

- Expand multilingual speech transcription and handwriting OCR models.
- Implement end-to-end GraphRAG pipelines connecting ChromaDB vectors with Neo4j reasoning.
- Add user-facing moderation and consent flows for cultural content.
- Integrate long-term archival backends (S3/GS + immutable storage options).

---

If you'd like, I can:

- update the `frontend-app` README to match these changes,
- add example `.env.example` files for each service,
- or scaffold a minimal local dev quickstart script to simplify startup.
 
