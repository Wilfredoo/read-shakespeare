import 'package:flutter/foundation.dart';

class BookProvider extends ChangeNotifier {
  List<String> _bookPaths = [];
  String? _currentBookPath;
  bool _isLoading = false;

  List<String> get bookPaths => _bookPaths;
  String? get currentBookPath => _currentBookPath;
  bool get isLoading => _isLoading;

  void addBook(String path) {
    _bookPaths.add(path);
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
}
