import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BookProvider extends ChangeNotifier {
  static const _bookPathsKey = 'book_paths';
  static const _readingPositionsKey = 'reading_positions';
  static const _readingPositionIndexesKey = 'reading_position_indexes';

  List<String> _bookPaths = [];
  Map<String, String> _readingPositions = {};
  Map<String, int> _readingPositionIndexes = {};
  String? _currentBookPath;
  bool _isLoading = true;

  BookProvider() {
    _loadBooks();
  }

  List<String> get bookPaths => _bookPaths;
  String? get currentBookPath => _currentBookPath;
  bool get isLoading => _isLoading;

  Future<void> addBook(String path) async {
    if (_bookPaths.contains(path)) {
      return;
    }

    _bookPaths.add(path);
    await _saveBooks();
    notifyListeners();
  }

  Future<void> removeBook(String path) async {
    _bookPaths.remove(path);
    _readingPositions.remove(path);
    _readingPositionIndexes.remove(path);
    if (_currentBookPath == path) {
      _currentBookPath = null;
    }
    await Future.wait([_saveBooks(), _saveReadingPositions()]);
    notifyListeners();
  }

  void setCurrentBook(String path) {
    _currentBookPath = path;
    notifyListeners();
  }

  void setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  String? getReadingPosition(String bookPath) => _readingPositions[bookPath];
  int? getReadingPositionIndex(String bookPath) =>
      _readingPositionIndexes[bookPath];

  Future<void> saveReadingPosition(
    String bookPath,
    String epubCfi,
    int paragraphIndex,
  ) async {
    _readingPositions[bookPath] = epubCfi;
    _readingPositionIndexes[bookPath] = paragraphIndex;
    await _saveReadingPositions();
  }

  Future<void> _loadBooks() async {
    _isLoading = true;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    _bookPaths = prefs.getStringList(_bookPathsKey) ?? [];
    _readingPositions = _readSavedPositions(
      prefs.getString(_readingPositionsKey),
    );
    _readingPositionIndexes = _readSavedPositionIndexes(
      prefs.getString(_readingPositionIndexesKey),
    );

    _isLoading = false;
    notifyListeners();
  }

  Future<void> _saveBooks() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_bookPathsKey, _bookPaths);
  }

  Future<void> _saveReadingPositions() async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setString(_readingPositionsKey, jsonEncode(_readingPositions)),
      prefs.setString(
        _readingPositionIndexesKey,
        jsonEncode(_readingPositionIndexes),
      ),
    ]);
  }

  Map<String, String> _readSavedPositions(String? encodedPositions) {
    if (encodedPositions == null || encodedPositions.isEmpty) {
      return {};
    }

    try {
      final decoded = jsonDecode(encodedPositions);
      if (decoded is! Map<String, dynamic>) {
        return {};
      }

      return decoded.map((key, value) => MapEntry(key, value?.toString() ?? ''))
        ..removeWhere((_, value) => value.isEmpty);
    } catch (_) {
      return {};
    }
  }

  Map<String, int> _readSavedPositionIndexes(String? encodedIndexes) {
    if (encodedIndexes == null || encodedIndexes.isEmpty) {
      return {};
    }

    try {
      final decoded = jsonDecode(encodedIndexes);
      if (decoded is! Map<String, dynamic>) {
        return {};
      }

      return decoded.map((key, value) {
        if (value is int) {
          return MapEntry(key, value);
        }
        return MapEntry(key, int.tryParse(value?.toString() ?? '') ?? 0);
      })..removeWhere((_, value) => value < 0);
    } catch (_) {
      return {};
    }
  }
}
