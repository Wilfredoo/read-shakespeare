import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:epub_view/epub_view.dart';
import 'package:provider/provider.dart';

import '../providers/book_provider.dart';
import '../services/ai_explainer_service.dart';

class ReadingScreen extends StatefulWidget {
  final String bookPath;
  final String? initialEpubCfi;
  final int? initialParagraphIndex;

  const ReadingScreen({
    super.key,
    required this.bookPath,
    this.initialEpubCfi,
    this.initialParagraphIndex,
  });

  @override
  State<ReadingScreen> createState() => _ReadingScreenState();
}

class _ReadingScreenState extends State<ReadingScreen> {
  late EpubController _epubController;
  final AiExplainerService _aiExplainerService = AiExplainerService();
  Timer? _positionSaveDebounce;
  int? _latestParagraphIndex;
  BookProvider? _bookProvider;
  String _selectedReaderText = '';

  @override
  void initState() {
    super.initState();
    _epubController = EpubController(
      document: EpubDocument.openData(File(widget.bookPath).readAsBytesSync()),
      epubCfi: widget.initialEpubCfi,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bookProvider ??= Provider.of<BookProvider>(context, listen: false);
  }

  @override
  void dispose() {
    _positionSaveDebounce?.cancel();
    _saveCurrentPosition();
    _epubController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reading'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(
            icon: const Icon(Icons.auto_awesome),
            tooltip: 'Explain selected text',
            onPressed: () => _showExplainDialog(context),
          ),
          IconButton(
            icon: const Icon(Icons.list),
            onPressed: () => _showTableOfContents(context),
          ),
        ],
      ),
      body: EpubView(
        controller: _epubController,
        onDocumentLoaded: (_) {
          final index = widget.initialParagraphIndex;
          if (index != null && index > 0) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _epubController.jumpTo(index: index);
            });
          }
        },
        onChapterChanged: (value) {
          _latestParagraphIndex = value?.position.index;
          _schedulePositionSave();
        },
        builders: EpubViewBuilders<DefaultBuilderOptions>(
          chapterBuilder: _buildSelectableChapter,
          options: const DefaultBuilderOptions(
            textStyle: TextStyle(
              fontSize: 18,
              height: 1.6,
              fontFamily: 'Georgia',
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSelectableChapter(
    BuildContext context,
    EpubViewBuilders builders,
    EpubBook _,
    List<EpubChapter> chapters,
    List<dynamic> paragraphs,
    int index,
    int chapterIndex,
    int paragraphIndex,
    ExternalLinkPressed __,
  ) {
    final defaultBuilder = builders as EpubViewBuilders<DefaultBuilderOptions>;
    final options = defaultBuilder.options;
    final paragraphText = _extractParagraphText(paragraphs[index]);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (chapterIndex >= 0 && paragraphIndex == 0)
          Container(
            height: 56,
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(color: Color(0x24000000)),
            alignment: Alignment.centerLeft,
            child: Text(
              chapters[chapterIndex].Title ?? '',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
          ),
        if (paragraphText.isNotEmpty)
          Padding(
            padding: options.paragraphPadding,
            child: SelectableText(
              paragraphText,
              style: options.textStyle,
              onSelectionChanged: (selection, _) {
                if (!selection.isValid || selection.isCollapsed) {
                  return;
                }
                final start = selection.start;
                final end = selection.end;
                if (start < 0 || end > paragraphText.length || start >= end) {
                  return;
                }
                _selectedReaderText =
                    paragraphText.substring(start, end).trim();
              },
            ),
          ),
      ],
    );
  }

  String _extractParagraphText(dynamic paragraph) {
    try {
      final element = paragraph.element;
      if (element == null) {
        return '';
      }
      final text = element.text?.toString() ?? '';
      return text.trim();
    } catch (_) {
      return '';
    }
  }

  void _schedulePositionSave() {
    _positionSaveDebounce?.cancel();
    _positionSaveDebounce = Timer(
      const Duration(milliseconds: 800),
      _saveCurrentPosition,
    );
  }

  Future<void> _saveCurrentPosition() async {
    final cfi = _epubController.generateEpubCfi();
    final paragraphIndex = _latestParagraphIndex;
    if (cfi == null || cfi.isEmpty || paragraphIndex == null) {
      return;
    }

    await _bookProvider?.saveReadingPosition(
      widget.bookPath,
      cfi,
      paragraphIndex,
    );
  }

  void _showTableOfContents(BuildContext context) {
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Table of Contents'),
            content: SizedBox(
              width: double.maxFinite,
              height: 400,
              child: EpubViewTableOfContents(controller: _epubController),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          ),
    );
  }

  Future<void> _showExplainDialog(BuildContext context) async {
    if (!_aiExplainerService.isConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'AI key missing. Launch with --dart-define=OPENAI_API_KEY=your_key',
          ),
        ),
      );
      return;
    }

    final clipboardData =
        _selectedReaderText.isEmpty
            ? await Clipboard.getData(Clipboard.kTextPlain)
            : null;
    final inputController = TextEditingController(
      text:
          _selectedReaderText.isNotEmpty
              ? _selectedReaderText
              : (clipboardData?.text?.trim() ?? ''),
    );
    String explanation = '';
    String error = '';
    bool isLoading = false;

    if (!context.mounted) {
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> runExplain() async {
              final sentence = inputController.text.trim();
              if (sentence.isEmpty) {
                setDialogState(() {
                  error = 'Paste or type a sentence first.';
                  explanation = '';
                });
                return;
              }

              setDialogState(() {
                isLoading = true;
                error = '';
              });

              try {
                final result = await _aiExplainerService.explainSentence(
                  sentence,
                );
                setDialogState(() {
                  explanation = result;
                  error = '';
                });
              } catch (e) {
                setDialogState(() {
                  error = e.toString();
                  explanation = '';
                });
              } finally {
                setDialogState(() {
                  isLoading = false;
                });
              }
            }

            return AlertDialog(
              title: const Text('Explain with AI'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Select and copy a sentence from the book, then tap Explain.',
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: inputController,
                      minLines: 2,
                      maxLines: 6,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        hintText: 'Paste sentence to explain',
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (isLoading) const LinearProgressIndicator(),
                    if (error.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        error,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    if (explanation.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Meaning',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Text(explanation),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Close'),
                ),
                FilledButton(
                  onPressed: isLoading ? null : runExplain,
                  child: const Text('Explain'),
                ),
              ],
            );
          },
        );
      },
    );
    inputController.dispose();
  }
}
