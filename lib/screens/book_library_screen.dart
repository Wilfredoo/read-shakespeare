import 'package:flutter/material.dart';
import 'dart:io';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/book_provider.dart';
import 'reading_screen.dart';
import 'settings_screen.dart';

class BookLibraryScreen extends StatelessWidget {
  const BookLibraryScreen({super.key});

  static final Uri _privacyPolicyUri = Uri.parse(
    'https://wilfredocasas.com/read-shakespeare-privacy-policy',
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Read Shakespeare'),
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
        builder: (context, bookProvider, child) {
          if (bookProvider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          if (bookProvider.bookPaths.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.book, size: 80, color: Colors.grey[400]),
                  const SizedBox(height: 16),
                  Text(
                    'No books yet',
                    style: TextStyle(fontSize: 20, color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Tap the + button to add your first EPUB book',
                    style: TextStyle(fontSize: 16, color: Colors.grey[500]),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: bookProvider.bookPaths.length,
            itemBuilder: (context, index) {
              final bookPath = bookProvider.bookPaths[index];
              final fileName = bookPath.split('/').last;

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const Icon(Icons.book, color: Colors.brown),
                  title: Text(
                    fileName.replaceAll('.epub', ''),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(fileName),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Remove from library',
                    onPressed: () => bookProvider.removeBook(bookPath),
                  ),
                  onTap: () async {
                    final exists = await File(bookPath).exists();
                    if (!exists) {
                      if (!context.mounted) {
                        return;
                      }
                      final remove = await showDialog<bool>(
                        context: context,
                        builder:
                            (context) => AlertDialog(
                              title: const Text('Book file not found'),
                              content: Text(
                                'This file no longer exists:\n$fileName\n\nRemove it from library?',
                              ),
                              actions: [
                                TextButton(
                                  onPressed:
                                      () => Navigator.pop(context, false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: const Text('Remove'),
                                ),
                              ],
                            ),
                      );
                      if (remove == true) {
                        await bookProvider.removeBook(bookPath);
                      }
                      return;
                    }

                    final isValidEpub = await _isValidEpubFile(bookPath);
                    if (!isValidEpub) {
                      if (!context.mounted) {
                        return;
                      }
                      final remove = await showDialog<bool>(
                        context: context,
                        builder:
                            (context) => AlertDialog(
                              title: const Text('Invalid EPUB file'),
                              content: Text(
                                'This file appears corrupted or not an EPUB:\n$fileName\n\nRemove it from library and re-download?',
                              ),
                              actions: [
                                TextButton(
                                  onPressed:
                                      () => Navigator.pop(context, false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: const Text('Remove'),
                                ),
                              ],
                            ),
                      );
                      if (remove == true) {
                        await bookProvider.removeBook(bookPath);
                      }
                      return;
                    }

                    bookProvider.setCurrentBook(bookPath);
                    final initialEpubCfi = bookProvider.getReadingPosition(
                      bookPath,
                    );
                    final initialParagraphIndex = bookProvider
                        .getReadingPositionIndex(bookPath);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder:
                            (context) => ReadingScreen(
                              bookPath: bookPath,
                              initialEpubCfi: initialEpubCfi,
                              initialParagraphIndex: initialParagraphIndex,
                            ),
                      ),
                    );
                  },
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _pickBook(context),
        child: const Icon(Icons.add),
      ),
    );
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

  Future<void> _pickBook(BuildContext context) async {
    final bookProvider = Provider.of<BookProvider>(context, listen: false);

    try {
      bookProvider.setLoading(true);

      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['epub'],
      );

      if (result != null && result.files.single.path != null) {
        final selectedPath = result.files.single.path!;
        final isValid = await _isValidEpubFile(selectedPath);
        if (!isValid) {
          throw Exception('Selected file is not a valid EPUB.');
        }
        await bookProvider.addBook(selectedPath);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error picking book: $e')));
      }
    } finally {
      bookProvider.setLoading(false);
    }
  }

  Future<bool> _isValidEpubFile(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) {
        return false;
      }
      final bytes = await file.openRead(0, 4).first;
      if (bytes.length < 4) {
        return false;
      }
      return bytes[0] == 0x50 &&
          bytes[1] == 0x4b &&
          bytes[2] == 0x03 &&
          bytes[3] == 0x04;
    } catch (_) {
      return false;
    }
  }
}
