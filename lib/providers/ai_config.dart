import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AiConfig extends ChangeNotifier {
  static const _apiKeyKey = 'ai_api_key';
  static const _baseUrlKey = 'ai_base_url';
  static const _modelKey = 'ai_model';

  String _apiKey = '';
  String _baseUrl = 'https://openrouter.ai/api/v1';
  String _model = 'meta-llama/llama-3.3-70b-instruct';
  bool _isLoaded = false;

  AiConfig() {
    _load();
  }

  bool get isLoaded => _isLoaded;
  String get apiKey => _apiKey;
  String get baseUrl => _baseUrl;
  String get model => _model;

  bool get isConfigured => _apiKey.trim().isNotEmpty;

  Future<void> setApiKey(String value) async {
    _apiKey = value.trim();
    await _save();
    notifyListeners();
  }

  Future<void> setBaseUrl(String value) async {
    final trimmed = value.trim();
    _baseUrl = trimmed.isEmpty ? _baseUrl : trimmed;
    await _save();
    notifyListeners();
  }

  Future<void> setModel(String value) async {
    final trimmed = value.trim();
    _model = trimmed.isEmpty ? _model : trimmed;
    await _save();
    notifyListeners();
  }

  Future<void> clear() async {
    _apiKey = '';
    await _save();
    notifyListeners();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _apiKey = prefs.getString(_apiKeyKey) ?? '';
    _baseUrl = prefs.getString(_baseUrlKey) ?? _baseUrl;
    _model = prefs.getString(_modelKey) ?? _model;
    _isLoaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setString(_apiKeyKey, _apiKey),
      prefs.setString(_baseUrlKey, _baseUrl),
      prefs.setString(_modelKey, _model),
    ]);
  }
}
