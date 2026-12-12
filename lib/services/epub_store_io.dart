import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/classic_book.dart';
import 'epub_support.dart';

/// Mobile/desktop EPUB storage: books live as files on disk and the storage
/// "key" is the file path. This preserves the app's original behaviour.

Future<Uint8List> loadEpubBytes(String key) async {
  return File(key).readAsBytes();
}

Future<bool> bookExists(String key) async {
  return File(key).exists();
}

Future<PickedBook?> pickEpub() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['epub'],
  );
  if (result == null || result.files.single.path == null) {
    return null;
  }
  final path = result.files.single.path!;
  final header = await File(path).openRead(0, 4).first;
  if (!looksLikeEpub(header)) {
    throw Exception('Selected file is not a valid EPUB.');
  }
  return PickedBook(key: path, fileName: result.files.single.name);
}

Future<String> downloadClassic(ClassicBook book) async {
  final dir = await getApplicationDocumentsDirectory();
  final targetPath = '${dir.path}/classics/${book.id}.epub';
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
  if (!looksLikeEpub(response.bodyBytes)) {
    throw Exception(
      'Downloaded file is not a valid EPUB. The source may be blocking '
      'direct downloads.',
    );
  }

  await targetFile.writeAsBytes(response.bodyBytes, flush: true);
  return targetPath;
}
