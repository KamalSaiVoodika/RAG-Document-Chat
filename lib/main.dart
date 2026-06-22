import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'dart:io';

import 'rag_service.dart';

Future<void> main() async {
  await dotenv.load(fileName: ".env");
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RAG Document Chat',
      theme: ThemeData(primarySwatch: Colors.teal, useMaterial3: true),
      home: const RagChatScreen(),
    );
  }
}

class QAItem {
  final String question;
  String answer;
  bool isLoading;

  QAItem({required this.question, this.answer = '', this.isLoading = true});
}

class RagChatScreen extends StatefulWidget {
  const RagChatScreen({super.key});

  @override
  State<RagChatScreen> createState() => _RagChatScreenState();
}

class _RagChatScreenState extends State<RagChatScreen> {
  late final RagService _ragService;
  final TextEditingController _questionController = TextEditingController();
  final List<QAItem> _history = [];

  String? _loadedFileName;
  bool _isIngesting = false;
  bool _isAsking = false;

  @override
  void initState() {
    super.initState();
    final apiKey = dotenv.env['GEMINI_API_KEY'];
    if (apiKey == null || apiKey.isEmpty) {
      throw Exception('GEMINI_API_KEY not found. Add it to your .env file.');
    }
    _ragService = RagService(apiKey: apiKey);
  }

  Future<void> _pickAndIngestDocument() async {
    final result = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'txt']);

    if (result == null || result.files.single.path == null) return;

    final filePath = result.files.single.path!;
    final fileName = result.files.single.name;

    setState(() {
      _isIngesting = true;
      _loadedFileName = fileName;
      _history.clear();
    });

    try {
      String extractedText;

      if (fileName.toLowerCase().endsWith('.pdf')) {
        extractedText = await _extractPdfText(filePath);
      } else {
        extractedText = await File(filePath).readAsString();
      }

      await _ragService.ingestDocument(extractedText);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Document loaded: ${_ragService.chunkCount} chunks indexed')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to process document: $e')));
      }
    } finally {
      setState(() => _isIngesting = false);
    }
  }

  Future<String> _extractPdfText(String path) async {
    final bytes = await File(path).readAsBytes();
    final document = PdfDocument(inputBytes: bytes);
    final text = PdfTextExtractor(document).extractText();
    document.dispose();
    return text;
  }

  Future<void> _askQuestion() async {
    final question = _questionController.text.trim();
    if (question.isEmpty || _isAsking || !_ragService.hasDocument) return;

    final item = QAItem(question: question);
    setState(() {
      _history.add(item);
      _isAsking = true;
      _questionController.clear();
    });

    try {
      final answer = await _ragService.answerQuestion(question);
      setState(() {
        item.answer = answer;
        item.isLoading = false;
      });
    } catch (e) {
      setState(() {
        item.answer = 'Error generating answer: $e';
        item.isLoading = false;
      });
    } finally {
      setState(() => _isAsking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chat With Your Document (RAG Demo)'), backgroundColor: Colors.teal.shade700, foregroundColor: Colors.white),
      body: Column(
        children: [
          _DocumentBar(fileName: _loadedFileName, isIngesting: _isIngesting, chunkCount: _ragService.chunkCount, onPickDocument: _pickAndIngestDocument),
          Expanded(
            child: _history.isEmpty
                ? Center(
                    child: Text(
                      _ragService.hasDocument ? 'Ask a question about your document' : 'Upload a PDF or text file to get started',
                      style: TextStyle(color: Colors.grey.shade500),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _history.length,
                    itemBuilder: (context, index) {
                      final item = _history[index];
                      return _QACard(item: item);
                    },
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _questionController,
                      enabled: _ragService.hasDocument,
                      decoration: InputDecoration(
                        hintText: _ragService.hasDocument ? 'Ask a question about the document...' : 'Upload a document first',
                        filled: true,
                        fillColor: Colors.grey.shade100,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                      ),
                      onSubmitted: (_) => _askQuestion(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _isAsking ? null : _askQuestion,
                    icon: _isAsking ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DocumentBar extends StatelessWidget {
  final String? fileName;
  final bool isIngesting;
  final int chunkCount;
  final VoidCallback onPickDocument;

  const _DocumentBar({required this.fileName, required this.isIngesting, required this.chunkCount, required this.onPickDocument});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      color: Colors.teal.shade50,
      child: Row(
        children: [
          Expanded(
            child: Text(
              fileName == null
                  ? 'No document loaded'
                  : isIngesting
                  ? 'Processing $fileName...'
                  : '$fileName ($chunkCount chunks indexed)',
              style: const TextStyle(fontWeight: FontWeight.w500),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(onPressed: isIngesting ? null : onPickDocument, icon: const Icon(Icons.upload_file, size: 18), label: const Text('Upload')),
        ],
      ),
    );
  }
}

class _QACard extends StatelessWidget {
  final QAItem item;

  const _QACard({required this.item});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(item.question, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const Divider(height: 16),
            item.isLoading
                ? const Row(
                    children: [
                      SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                      SizedBox(width: 8),
                      Flexible(child: Text('Retrieving relevant passages and generating answer...')),
                    ],
                  )
                : Text(item.answer, style: const TextStyle(fontSize: 14)),
          ],
        ),
      ),
    );
  }
}
