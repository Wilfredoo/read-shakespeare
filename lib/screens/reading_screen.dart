import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:epub_view/epub_view.dart';
import 'package:provider/provider.dart';

import '../providers/ai_config.dart';
import '../providers/book_provider.dart';
import '../services/ai_explainer_service.dart';
import '../services/epub_store.dart';
import 'settings_screen.dart';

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
  final int _pageCharLimit = 1700;

  PageController? _pageController;
  Timer? _pageSaveDebounce;
  BookProvider? _bookProvider;
  List<_ReaderPage> _pages = [];
  bool _isBookLoading = true;
  String? _bookLoadError;
  int _currentPageIndex = 0;
  String _selectedReaderText = '';

  @override
  void initState() {
    super.initState();
    _currentPageIndex = widget.initialParagraphIndex ?? 0;
    _pageController = PageController(initialPage: _currentPageIndex);
    _loadBookPages();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bookProvider ??= Provider.of<BookProvider>(context, listen: false);
  }

  @override
  void dispose() {
    _pageSaveDebounce?.cancel();
    _saveCurrentPosition();
    _pageController?.dispose();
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
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const SettingsScreen()),
              );
            },
          ),
        ],
      ),
      body: _buildPagedReader(),
    );
  }

  Widget _buildPagedReader() {
    if (_isBookLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_bookLoadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            _bookLoadError!,
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      );
    }

    if (_pages.isEmpty) {
      return const Center(
        child: Text('No readable content found in this EPUB.'),
      );
    }

    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            controller: _pageController,
            itemCount: _pages.length,
            onPageChanged: (index) {
              _currentPageIndex = index;
              _schedulePositionSave();
            },
            itemBuilder: (context, index) {
              final page = _pages[index];
              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      page.chapterTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.brown,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: SingleChildScrollView(
                        child: SelectableText(
                          page.text,
                          style: const TextStyle(
                            fontSize: 18,
                            height: 1.6,
                            fontFamily: 'Georgia',
                          ),
                          onSelectionChanged: (selection, _) {
                            if (!selection.isValid || selection.isCollapsed) {
                              return;
                            }
                            final start = selection.start;
                            final end = selection.end;
                            if (start < 0 ||
                                end > page.text.length ||
                                start >= end) {
                              return;
                            }
                            _selectedReaderText =
                                page.text.substring(start, end).trim();
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Text(
                'Page ${_currentPageIndex + 1} / ${_pages.length}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              IconButton(
                onPressed:
                    _currentPageIndex > 0
                        ? () => _goToPage(_currentPageIndex - 1)
                        : null,
                icon: const Icon(Icons.chevron_left),
              ),
              IconButton(
                onPressed:
                    _currentPageIndex < _pages.length - 1
                        ? () => _goToPage(_currentPageIndex + 1)
                        : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _goToPage(int index) {
    _pageController?.animateToPage(
      index,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _loadBookPages() async {
    try {
      final bytes = await loadEpubBytes(widget.bookPath);
      final book = await EpubReader.readBook(bytes);
      final pages = _buildPagesFromBook(book);
      if (!mounted) {
        return;
      }

      setState(() {
        _pages = pages;
        _isBookLoading = false;
        _bookLoadError = null;
      });

      if (_pages.isEmpty) {
        return;
      }

      final safeIndex = _currentPageIndex.clamp(0, _pages.length - 1);
      _currentPageIndex = safeIndex;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _pageController?.jumpToPage(safeIndex);
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isBookLoading = false;
        _bookLoadError = 'Failed to open EPUB: $e';
      });
    }
  }

  List<_ReaderPage> _buildPagesFromBook(EpubBook book) {
    final pages = <_ReaderPage>[];
    final chapters = book.Chapters ?? [];
    for (final chapter in chapters) {
      _collectChapterPages(chapter, pages);
    }
    return pages;
  }

  void _collectChapterPages(EpubChapter chapter, List<_ReaderPage> output) {
    final chapterTitle = (chapter.Title ?? 'Untitled').trim();
    final plainText = _htmlToPlainText(chapter.HtmlContent ?? '');
    if (plainText.isNotEmpty) {
      final chunks = _splitTextIntoPages(plainText, _pageCharLimit);
      for (final chunk in chunks) {
        output.add(_ReaderPage(chapterTitle: chapterTitle, text: chunk));
      }
    }

    final subChapters = chapter.SubChapters ?? [];
    for (final sub in subChapters) {
      _collectChapterPages(sub, output);
    }
  }

  List<String> _splitTextIntoPages(String text, int targetChars) {
    final paragraphs =
        text
            .split(RegExp(r'\n+'))
            .map((p) => p.trim())
            .where((p) => p.isNotEmpty)
            .toList();

    if (paragraphs.isEmpty) {
      return [];
    }

    final pages = <String>[];
    final buffer = StringBuffer();

    for (final paragraph in paragraphs) {
      if (paragraph.length > targetChars) {
        if (buffer.isNotEmpty) {
          pages.add(buffer.toString().trim());
          buffer.clear();
        }
        pages.addAll(_splitLongParagraph(paragraph, targetChars));
        continue;
      }

      final projectedLength =
          buffer.isEmpty
              ? paragraph.length
              : buffer.length + 2 + paragraph.length;

      if (projectedLength > targetChars && buffer.isNotEmpty) {
        pages.add(buffer.toString().trim());
        buffer.clear();
      }

      if (buffer.isNotEmpty) {
        buffer.writeln();
        buffer.writeln();
      }
      buffer.write(paragraph);
    }

    if (buffer.isNotEmpty) {
      pages.add(buffer.toString().trim());
    }

    return pages;
  }

  List<String> _splitLongParagraph(String paragraph, int targetChars) {
    final chunks = <String>[];
    final sentences =
        paragraph
            .split(RegExp(r'(?<=[.!?])\s+'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();

    if (sentences.isEmpty) {
      return _splitHard(paragraph, targetChars);
    }

    final buffer = StringBuffer();
    for (final sentence in sentences) {
      final projected =
          buffer.isEmpty
              ? sentence.length
              : buffer.length + 1 + sentence.length;
      if (projected > targetChars && buffer.isNotEmpty) {
        chunks.add(buffer.toString().trim());
        buffer.clear();
      }
      if (sentence.length > targetChars) {
        if (buffer.isNotEmpty) {
          chunks.add(buffer.toString().trim());
          buffer.clear();
        }
        chunks.addAll(_splitHard(sentence, targetChars));
        continue;
      }
      if (buffer.isNotEmpty) {
        buffer.write(' ');
      }
      buffer.write(sentence);
    }
    if (buffer.isNotEmpty) {
      chunks.add(buffer.toString().trim());
    }
    return chunks;
  }

  List<String> _splitHard(String text, int targetChars) {
    final chunks = <String>[];
    var start = 0;
    while (start < text.length) {
      final end = (start + targetChars).clamp(0, text.length);
      chunks.add(text.substring(start, end).trim());
      start = end;
    }
    return chunks.where((c) => c.isNotEmpty).toList();
  }

  String _htmlToPlainText(String html) {
    if (html.isEmpty) {
      return '';
    }

    var text = html;
    text = text.replaceAll(
      RegExp(r'<(script|style)[^>]*>[\s\S]*?</\1>', caseSensitive: false),
      ' ',
    );
    text = text.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
    text = text.replaceAll(
      RegExp(r'</(p|div|h1|h2|h3|h4|h5|h6|li)>', caseSensitive: false),
      '\n\n',
    );
    text = text.replaceAll(RegExp(r'<[^>]+>'), ' ');
    text = text
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');

    // Many EPUBs include hard-wrapped newlines inside paragraphs. Normalize:
    // - treat single newlines as spaces
    // - preserve paragraph breaks as blank lines
    text = text.replaceAll('\r', '');
    text = text.replaceAll(RegExp(r'[ \t]+\n'), '\n');
    text = text.replaceAll(RegExp(r'\n[ \t]+'), '\n');
    text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');

    final paragraphs =
        text
            .split(RegExp(r'\n{2,}'))
            .map((p) => p.replaceAll('\n', ' ').trim())
            .where((p) => p.isNotEmpty)
            .map((p) => p.replaceAll(RegExp(r'\s+'), ' ').trim())
            .toList();

    return paragraphs.join('\n\n').trim();
  }

  void _schedulePositionSave() {
    _pageSaveDebounce?.cancel();
    _pageSaveDebounce = Timer(
      const Duration(milliseconds: 800),
      _saveCurrentPosition,
    );
  }

  Future<void> _saveCurrentPosition() async {
    await _bookProvider?.saveReadingPosition(
      widget.bookPath,
      'page:$_currentPageIndex',
      _currentPageIndex,
    );
  }

  Future<void> _showExplainDialog(BuildContext context) async {
    final aiConfig = Provider.of<AiConfig>(context, listen: false);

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
              if (sentence.length > 900) {
                setDialogState(() {
                  error =
                      'Selected text is too long. Please select one sentence (max ~900 chars).';
                  explanation = '';
                });
                return;
              }

              setDialogState(() {
                isLoading = true;
                error = '';
              });

              try {
                if (!aiConfig.isConfigured) {
                  throw const AiExplainerException(
                    'AI key missing. Open Settings to configure it.',
                  );
                }

                final contextWindow = _contextWindowForPage(_currentPageIndex);
                final retrievedContext = _retrieveRelevantPassages(
                  sentence,
                  currentIndex: _currentPageIndex,
                );
                final aiService = AiExplainerService(
                  apiKey: aiConfig.apiKey,
                  baseUrl: aiConfig.baseUrl,
                  model: aiConfig.model,
                  systemPrompt: aiConfig.systemPrompt,
                  temperature: aiConfig.temperature,
                  maxTokens: aiConfig.maxTokens,
                  topP: aiConfig.topP,
                  tuningSignature: aiConfig.tuningSignature,
                );
                final result = await aiService.explainSentence(
                  sentence,
                  bookTitle: _bookTitleFromPath(widget.bookPath),
                  chapterTitle: contextWindow.chapterTitle,
                  beforeContext: contextWindow.before,
                  afterContext: contextWindow.after,
                  retrievedContext: retrievedContext,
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
                    const Text('Select text in the reader, then tap Explain.'),
                    const SizedBox(height: 8),
                    Text(
                      'Only selected text and nearby book context are sent to AI.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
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
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const SettingsScreen(),
                      ),
                    );
                  },
                  child: const Text('Settings'),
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

  String _bookTitleFromPath(String path) {
    final fileName = path.split('/').last;
    return fileName.replaceAll('.epub', '').trim();
  }

  _ContextWindow _contextWindowForPage(int pageIndex) {
    if (_pages.isEmpty || pageIndex < 0 || pageIndex >= _pages.length) {
      return const _ContextWindow(chapterTitle: '', before: '', after: '');
    }

    final current = _pages[pageIndex];
    final before = pageIndex > 0 ? _pages[pageIndex - 1].text : '';
    final after =
        pageIndex < _pages.length - 1 ? _pages[pageIndex + 1].text : '';

    return _ContextWindow(
      chapterTitle: current.chapterTitle,
      before: before,
      after: after,
    );
  }

  List<String> _retrieveRelevantPassages(
    String query, {
    required int currentIndex,
  }) {
    final queryTokens = _tokenize(query);
    if (queryTokens.isEmpty || _pages.isEmpty) {
      return const [];
    }

    final scored = <_ScoredPassage>[];
    for (var i = 0; i < _pages.length; i++) {
      if ((i - currentIndex).abs() <= 1) {
        continue;
      }

      final pageText = _pages[i].text;
      final score = _relevanceScore(queryTokens, pageText);
      if (score <= 0) {
        continue;
      }
      scored.add(
        _ScoredPassage(
          text: pageText,
          chapterTitle: _pages[i].chapterTitle,
          score: score,
        ),
      );
    }

    scored.sort((a, b) => b.score.compareTo(a.score));

    final top =
        scored.take(3).map((item) {
          final compact = item.text.replaceAll(RegExp(r'\s+'), ' ').trim();
          final clipped =
              compact.length <= 380 ? compact : compact.substring(0, 380);
          return '[${item.chapterTitle}] $clipped';
        }).toList();

    return top;
  }

  Set<String> _tokenize(String text) {
    return text
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((token) => token.length >= 3)
        .toSet();
  }

  int _relevanceScore(Set<String> queryTokens, String candidateText) {
    final candidateLower = candidateText.toLowerCase();
    var score = 0;
    for (final token in queryTokens) {
      if (candidateLower.contains(token)) {
        score += 1;
      }
    }
    return score;
  }
}

class _ReaderPage {
  final String chapterTitle;
  final String text;

  const _ReaderPage({required this.chapterTitle, required this.text});
}

class _ContextWindow {
  final String chapterTitle;
  final String before;
  final String after;

  const _ContextWindow({
    required this.chapterTitle,
    required this.before,
    required this.after,
  });
}

class _ScoredPassage {
  final String text;
  final String chapterTitle;
  final int score;

  const _ScoredPassage({
    required this.text,
    required this.chapterTitle,
    required this.score,
  });
}
