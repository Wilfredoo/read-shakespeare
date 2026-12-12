import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/classic_book.dart';
import '../providers/book_provider.dart';
import '../services/classic_catalog.dart';
import '../services/epub_store.dart';
import 'settings_screen.dart';

class ClassicsCatalogScreen extends StatefulWidget {
  const ClassicsCatalogScreen({super.key});

  @override
  State<ClassicsCatalogScreen> createState() => _ClassicsCatalogScreenState();
}

class _ClassicsCatalogScreenState extends State<ClassicsCatalogScreen> {
  final Set<String> _downloadingBookIds = {};
  final Set<String> _addedBookIds = {};
  static final Uri _privacyPolicyUri = Uri.parse(
    'https://wilfredocasas.com/read-shakespeare-privacy-policy',
  );

  @override
  Widget build(BuildContext context) {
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
      body: Column(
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
                final isDownloading = _downloadingBookIds.contains(book.id);
                final isAdded = _addedBookIds.contains(book.id);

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
                                        isAdded
                                            ? Icons.download_done
                                            : Icons.download,
                                      ),
                              label: Text(
                                isDownloading
                                    ? 'Downloading...'
                                    : isAdded
                                    ? 'Added — re-download'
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
      ),
    );
  }

  Future<void> _downloadBook(BuildContext context, ClassicBook book) async {
    final bookProvider = Provider.of<BookProvider>(context, listen: false);
    setState(() => _downloadingBookIds.add(book.id));

    try {
      final key = await downloadClassic(book);
      await bookProvider.addBook(key);

      if (mounted) {
        setState(() => _addedBookIds.add(book.id));
      }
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
