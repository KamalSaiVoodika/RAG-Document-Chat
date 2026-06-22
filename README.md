# RAG Document Chat Demo (Flutter)

A Flutter application implementing **Retrieval-Augmented Generation (RAG)** from scratch — upload a PDF or text document, then ask questions and get answers grounded specifically in that document's content, using Google Gemini for embeddings and generation.

## Features

- **Document ingestion** — upload a PDF or text file directly from the device
- **Text chunking** — document is split into overlapping passages to preserve context across boundaries
- **Embedding generation** — each chunk is converted into a vector embedding using Gemini's embedding model
- **In-memory vector search** — user questions are embedded and compared against all document chunks using cosine similarity to retrieve the most relevant passages
- **Grounded generation** — retrieved passages are injected into the prompt, instructing the model to answer using only that context (reducing hallucination)
- **Multi-turn Q&A history** — ask multiple questions against the same loaded document

## Tech Stack

- **Flutter** & **Dart**
- **google_generative_ai** — Gemini embeddings (`text-embedding-004`) and generation (`gemini-1.5-flash`)
- **file_picker** — document upload from device storage
- **syncfusion_flutter_pdf** — PDF text extraction

## How RAG Works In This App

1. **Chunking** — The uploaded document's raw text is split into ~800-character chunks with 150-character overlap, so context isn't lost at chunk boundaries
2. **Embedding** — Every chunk is sent to Gemini's embedding model, returning a high-dimensional vector representing its semantic meaning
3. **Storage** — Chunks and their embeddings are kept in an in-memory list (deliberately simple — no external vector database — to keep the full pipeline visible and explainable)
4. **Retrieval** — When a question is asked, it is embedded the same way, then compared against every stored chunk using **cosine similarity**; the top 3 most similar chunks are selected
5. **Augmented Generation** — The retrieved chunks are inserted into a prompt template along with the question, explicitly instructing Gemini to answer only from the provided context
6. **Answer** — The model's grounded response is displayed to the user

## Setup

1. Get a free Gemini API key from [aistudio.google.com/apikey](https://aistudio.google.com/apikey)
2. Create a `.env` file in the project root:
   ```
   GEMINI_API_KEY=your_actual_api_key_here
   ```
3. Add `.env` to `.gitignore`
4. Run:
   ```bash
   flutter pub get
   flutter run
   ```

## Why This Project

Built to gain genuine, hands-on understanding of how RAG pipelines work end-to-end — chunking strategy, embeddings, similarity search, and grounded prompt construction — rather than relying on a managed/black-box RAG service. This mirrors the kind of "AI-powered mobile feature" implementation increasingly expected in modern fintech and SaaS mobile engineering roles.

## Known Limitations (Honest Notes)

- In-memory vector store does not persist between app restarts — re-upload required each session
- Cosine similarity search is O(n) over all chunks — fine for small/medium documents, would need a proper vector database (e.g. Pinecone, Weaviate, Supabase pgvector) for large-scale production use
- No chat memory across questions yet — each question is answered independently using retrieved context, not full conversation history

## Possible Extensions

- Persist embeddings locally (Hive/SQLite) so documents don't need re-uploading
- Add conversational memory so follow-up questions can reference previous answers
- Swap in-memory search for a real vector database for production scale
- Support multiple documents simultaneously with source attribution in answers