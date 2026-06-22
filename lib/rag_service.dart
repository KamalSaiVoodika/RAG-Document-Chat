import 'dart:math';
import 'package:google_generative_ai/google_generative_ai.dart';

/// A single chunk of the source document, along with its embedding vector.
class DocumentChunk {
  final String text;
  final List<double> embedding;

  DocumentChunk({required this.text, required this.embedding});
}

/// Core RAG logic: chunking, embedding, retrieval, and grounded generation.
///
/// This is intentionally an in-memory implementation (no external vector DB)
/// so the full pipeline is visible and explainable end-to-end — ideal for
/// learning and demonstrating real RAG mechanics rather than hiding them
/// behind a managed service.
class RagService {
  final String apiKey;

  late final GenerativeModel _embeddingModel;
  late final GenerativeModel _chatModel;

  final List<DocumentChunk> _chunks = [];

  RagService({required this.apiKey}) {
    _embeddingModel = GenerativeModel(model: 'gemini-embedding-001', apiKey: apiKey);

    _chatModel = GenerativeModel(model: 'gemini-3.5-flash', apiKey: apiKey, generationConfig: GenerationConfig(temperature: 0.3));
  }

  bool get hasDocument => _chunks.isNotEmpty;
  int get chunkCount => _chunks.length;

  void clear() => _chunks.clear();

  /// Splits raw document text into overlapping chunks.
  /// Overlap helps avoid losing context that falls on a chunk boundary.
  List<String> _chunkText(String text, {int chunkSize = 800, int overlap = 150}) {
    final cleaned = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final chunks = <String>[];

    int start = 0;
    while (start < cleaned.length) {
      final end = min(start + chunkSize, cleaned.length);
      chunks.add(cleaned.substring(start, end));
      if (end == cleaned.length) break;
      start += (chunkSize - overlap);
    }

    return chunks;
  }

  /// Processes a full document: chunks it and generates an embedding
  /// for every chunk, storing them in memory for retrieval later.
  Future<void> ingestDocument(String fullText) async {
    clear();
    final rawChunks = _chunkText(fullText);

    for (final chunkText in rawChunks) {
      try {
        final result = await _embeddingModel.embedContent(Content.text(chunkText));

        _chunks.add(DocumentChunk(text: chunkText, embedding: result.embedding.values));
      } catch (e) {
        print('Embedding Error: $e');
        rethrow;
      }
    }
  }

  /// Cosine similarity between two embedding vectors.
  /// Returns a value between -1 and 1; higher means more similar.
  double _cosineSimilarity(List<double> a, List<double> b) {
    double dot = 0, normA = 0, normB = 0;
    for (int i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      normA += a[i] * a[i];
      normB += b[i] * b[i];
    }
    if (normA == 0 || normB == 0) return 0;
    return dot / (sqrt(normA) * sqrt(normB));
  }

  /// Embeds the user's question, then retrieves the top-K most
  /// semantically similar chunks from the ingested document.
  Future<List<DocumentChunk>> _retrieveRelevantChunks(String question, {int topK = 3}) async {
    final questionEmbeddingResult = await _embeddingModel.embedContent(Content.text(question));
    final questionEmbedding = questionEmbeddingResult.embedding.values;

    final scored = _chunks.map((chunk) {
      final score = _cosineSimilarity(questionEmbedding, chunk.embedding);
      return (chunk: chunk, score: score);
    }).toList();

    scored.sort((a, b) => b.score.compareTo(a.score));

    return scored.take(topK).map((e) => e.chunk).toList();
  }

  /// Full RAG query: retrieve relevant chunks, then ask Gemini to answer
  /// the question using ONLY that retrieved context.
  Future<String> answerQuestion(String question) async {
    if (_chunks.isEmpty) {
      return 'No document has been loaded yet. Please upload a document first.';
    }

    final relevantChunks = await _retrieveRelevantChunks(question);

    final contextText = relevantChunks.asMap().entries.map((e) => 'Passage ${e.key + 1}:\n${e.value.text}').join('\n\n');

    final prompt =
        '''
You are answering a question using ONLY the context passages below.
If the answer is not contained in the passages, say you don't have enough information from the document to answer.
Do not use outside knowledge.

CONTEXT:
$contextText

QUESTION:
$question

ANSWER:
''';

    final response = await _chatModel.generateContent([Content.text(prompt)]);
    return response.text ?? 'No response generated.';
  }
}
