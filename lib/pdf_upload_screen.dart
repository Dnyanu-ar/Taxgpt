import 'package:flutter/material.dart';
import 'pdf_service.dart';
import 'tax_knowledge_base.dart';

class PdfUploadScreen extends StatefulWidget {
  const PdfUploadScreen({super.key});

  @override
  State<PdfUploadScreen> createState() => _PdfUploadScreenState();
}

class _PdfUploadScreenState extends State<PdfUploadScreen> {
  final PdfService _pdfService = PdfService();
  bool _isProcessing = false;

  Future<void> _handleUpload() async {
    setState(() => _isProcessing = true);
    try {
      final createdChunks = await _pdfService.pickAndProcessPdf(
        scope: TaxChunkScope.personal,
      );
      if (mounted) {
        final message = createdChunks > 0
            ? 'Added $createdChunks personal PDF chunk${createdChunks == 1 ? '' : 's'} to your knowledge base.'
            : 'No text chunks could be extracted from that PDF. Try a text-based PDF or OCR source.';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error processing PDF: $e')));
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _handleBulkAssetImport() async {
    setState(() => _isProcessing = true);
    try {
      final result = await _pdfService.processAllLocalPdfsInFolder(
        'assests/Knowlegde',
        scope: TaxChunkScope.global,
      );
      if (!mounted) return;

      final message =
          'Imported GLOBAL chunks: processed ${result.filesProcessed} file(s), '
          'created ${result.chunksCreated} chunk(s), '
          'skipped ${result.filesSkipped} file(s).';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Bulk import failed: $e')));
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final chunks = TaxKnowledgeBase.chunks
        .where((c) => c.id.startsWith('pdf_'))
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Knowledge Base')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Train Gemini',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Upload your tax documents (PDF) to help Gemini provide better answers personalized to you.',
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 6),
            const Text(
              'Single upload = Personal chunks (only for your account). Bulk import = Global chunks (for all users).',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _isProcessing ? null : _handleUpload,
              icon: _isProcessing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.upload_file),
              label: Text(
                _isProcessing ? 'Processing...' : 'Upload PDF Document',
              ),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _isProcessing ? null : _handleBulkAssetImport,
              icon: const Icon(Icons.cloud_upload_outlined),
              label: const Text('Import All PDFs From assests/Knowlegde'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            const SizedBox(height: 32),
            const Text(
              'Your Documents',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: chunks.isEmpty
                  ? const Center(child: Text('No custom documents added yet.'))
                  : ListView.builder(
                      itemCount: chunks.length,
                      itemBuilder: (context, index) {
                        final chunk = chunks[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: const Icon(
                              Icons.description,
                              color: Colors.red,
                            ),
                            title: Text(chunk.title),
                            subtitle: Text(
                              chunk.content,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
