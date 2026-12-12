import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import '../models/classic_book.dart';
import 'epub_support.dart';

/// Web EPUB storage: the browser has no filesystem, so EPUB bytes are held in
/// memory for the current session. The storage "key" is an in-memory handle.
///
/// This is the "quick first" web version: the library does not persist across
/// page refreshes yet. Persistence (IndexedDB) can be added later.
final Map<String, Uint8List> _memoryBooks = {};
int _counter = 0;

Future<Uint8List> loadEpubBytes(String key) async {
  final bytes = _memoryBooks[key];
  if (bytes == null) {
    throw Exception(
      'This book is not loaded in the current session. Please open it again.',
    );
  }
  return bytes;
}

Future<bool> bookExists(String key) async {
  return _memoryBooks.containsKey(key);
}

Future<PickedBook?> pickEpub() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['epub'],
    withData: true, // required on web to get the bytes (no file path)
  );
  if (result == null) {
    return null;
  }
  final file = result.files.single;
  final bytes = file.bytes;
  if (bytes == null) {
    return null;
  }
  if (!looksLikeEpub(bytes)) {
    throw Exception('Selected file is not a valid EPUB.');
  }
  final key = 'mem:${_counter++}:${file.name}';
  _memoryBooks[key] = bytes;
  return PickedBook(key: key, fileName: file.name);
}

Future<String> downloadClassic(ClassicBook book) async {
  // NOTE: On web this fetch is subject to the source's CORS policy. Some
  // public-domain hosts do not send permissive CORS headers, so downloads may
  // fail in the browser even though they work on mobile. Opening a local EPUB
  // with the picker is the reliable path on web for now.
  final response = await http
      .get(
        Uri.parse(book.epubUrl),
        headers: {'Accept': 'application/epub+zip,application/octet-stream,*/*'},
      )
      .timeout(const Duration(seconds: 50));

  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw Exception('Download failed with status ${response.statusCode}');
  }
  final bytes = response.bodyBytes;
  if (!looksLikeEpub(bytes)) {
    throw Exception(
      'Downloaded file is not a valid EPUB. The source may be blocking '
      'direct downloads (or blocking browser requests via CORS).',
    );
  }

  final key = 'mem:classic:${book.id}';
  _memoryBooks[key] = bytes;
  return key;
}
