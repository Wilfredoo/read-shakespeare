import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/classic_book.dart';
import '../providers/book_provider.dart';
import '../services/classic_catalog.dart';
import 'settings_screen.dart';

class ClassicsCatalogScreen extends StatefulWidget {
  const ClassicsCatalogScreen({super.key});

  @override
  State<ClassicsCatalogScreen> createState() => _ClassicsCatalogScreenState();
}

class _ClassicsCatalogScreenState extends State<ClassicsCatalogScreen> {
  final Set<String> _downloadingBookIds = {};
  static final Uri _privacyPolicyUri = Uri.parse(
    'https://wilfredocasas.com/read-shakespeare-privacy-policy',
  );
  String? _documentsPath;

  @override
  void initState() {
    super.initState();
    _initDocumentsPath();
  }

  Future<void> _initDocumentsPath() async {
    final dir = await getApplicationDocumentsDirectory();
    if (!mounted) {
      return;
    }
    setState(() {
      _documentsPath = dir.path;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_documentsPath == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore Classics'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const SettingsScreen()),
              );
            },
          ),
          IconButton(
            tooltip: 'Privacy Policy',
            icon: const Icon(Icons.privacy_tip_outlined),
            onPressed: () => _openPrivacyPolicy(context),
          ),
        ],
      ),
      body: Consumer<BookProvider>(
        builder: (context, bookProvider, _) {
          return Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Text(
                  'Download public-domain classics into your library.',
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: ClassicCatalog.books.length,
                  itemBuilder: (context, index) {
                    final book = ClassicCatalog.books[index];
                    final targetPath = _targetPathForBook(book);
                    final alreadyInLibrary = bookProvider.bookPaths.contains(
                      targetPath,
                    );
                    final isDownloading = _downloadingBookIds.contains(book.id);

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              book.title,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text('${book.author} • ${book.difficulty}'),
                            const SizedBox(height: 8),
                            Text(book.description),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                FilledButton.icon(
                                  onPressed:
                                      isDownloading
                                          ? null
                                          : () => _downloadBook(context, book),
                                  icon:
                                      isDownloading
                                          ? const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                          : Icon(
                                            alreadyInLibrary
                                                ? Icons.download_done
                                                : Icons.download,
                                          ),
                                  label: Text(
                                    isDownloading
                                        ? 'Downloading...'
                                        : alreadyInLibrary
                                        ? 'Re-download'
                                        : 'Download',
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Source: ${book.sourceUrl}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color:
                                          Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _downloadBook(BuildContext context, ClassicBook book) async {
    final bookProvider = Provider.of<BookProvider>(context, listen: false);
    setState(() => _downloadingBookIds.add(book.id));

    try {
      final targetPath = _targetPathForBook(book);
      final targetFile = File(targetPath);
      await targetFile.parent.create(recursive: true);

      final response = await http
          .get(
            Uri.parse(book.epubUrl),
            headers: {
              'Accept': 'application/epub+zip,application/octet-stream,*/*',
              'User-Agent': 'ReadShakespeareApp/1.0',
            },
          )
          .timeout(const Duration(seconds: 50));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Download failed with status ${response.statusCode}');
      }

      if (!_looksLikeEpub(response.bodyBytes)) {
        throw Exception(
          'Downloaded file is not a valid EPUB. The source may be blocking direct downloads.',
        );
      }

      await targetFile.writeAsBytes(response.bodyBytes, flush: true);
      await bookProvider.addBook(targetPath);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Added "${book.title}" to your library.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Download failed: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _downloadingBookIds.remove(book.id));
      }
    }
  }

  String _targetPathForBook(ClassicBook book) {
    return '$_documentsPath/classics/${book.id}.epub';
  }

  bool _looksLikeEpub(List<int> bytes) {
    if (bytes.length < 4) {
      return false;
    }
    return bytes[0] == 0x50 &&
        bytes[1] == 0x4b &&
        bytes[2] == 0x03 &&
        bytes[3] == 0x04;
  }

  Future<void> _openPrivacyPolicy(BuildContext context) async {
    final opened = await launchUrl(
      _privacyPolicyUri,
      mode: LaunchMode.externalApplication,
    );
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Privacy Policy link.')),
      );
    }
  }
}
