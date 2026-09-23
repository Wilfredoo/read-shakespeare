import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Holds the user-tunable configuration for the online AI "Explain" feature.
///
/// Everything here is adjustable from the Settings screen so the prompt and
/// generation parameters can be tweaked while we dial in great explanations.
/// Each value has a sensible default and can be reset from Settings.
///
/// NOTE: Offline / on-device explanations are a future direction (see the
/// `decameron-models` repo). The app is currently online-only and this class
/// intentionally only configures the online provider.
class AiConfig extends ChangeNotifier {
  static const _apiKeyKey = 'ai_api_key';
  static const _baseUrlKey = 'ai_base_url';
  static const _modelKey = 'ai_model';
  static const _systemPromptKey = 'ai_system_prompt';
  static const _temperatureKey = 'ai_temperature';
  static const _maxTokensKey = 'ai_max_tokens';
  static const _topPKey = 'ai_top_p';

  // ---- Defaults ----------------------------------------------------------
  static const String defaultBaseUrl = 'https://openrouter.ai/api/v1';
  static const String defaultModel = 'meta-llama/llama-3.3-70b-instruct';
  static const String defaultSystemPrompt =
      'You are a reading assistant for classic literature. Explain the '
      'selected passage in plain, modern English so a curious beginner can '
      'understand it. Return only the explanation in 2-3 short sentences. Do '
      'not show reasoning steps, internal thoughts, analysis sections, or '
      'chain-of-thought.';
  static const double defaultTemperature = 0.3;
  static const int defaultMaxTokens = 400;
  static const double defaultTopP = 1.0;

  String _apiKey = '';
  String _baseUrl = defaultBaseUrl;
  String _model = defaultModel;
  String _systemPrompt = defaultSystemPrompt;
  double _temperature = defaultTemperature;
  int _maxTokens = defaultMaxTokens;
  double _topP = defaultTopP;
  bool _isLoaded = false;

  AiConfig() {
    _load();
  }

  bool get isLoaded => _isLoaded;
  String get apiKey => _apiKey;
  String get baseUrl => _baseUrl;
  String get model => _model;
  String get systemPrompt => _systemPrompt;
  double get temperature => _temperature;
  int get maxTokens => _maxTokens;
  double get topP => _topP;

  bool get isConfigured => _apiKey.trim().isNotEmpty;

  /// A short signature of the tuning that affects AI output. Used to bust the
  /// explanation cache whenever the prompt or parameters change, so tweaks in
  /// Settings produce fresh answers instead of stale cached ones.
  String get tuningSignature =>
      '${_model.trim().toLowerCase()}|${_systemPrompt.trim()}|'
      '${_temperature.toStringAsFixed(2)}|$_maxTokens|'
      '${_topP.toStringAsFixed(2)}';

  Future<void> setApiKey(String value) async {
    _apiKey = value.trim();
    await _save();
    notifyListeners();
  }

  Future<void> setBaseUrl(String value) async {
    final trimmed = value.trim();
    _baseUrl = trimmed.isEmpty ? defaultBaseUrl : trimmed;
    await _save();
    notifyListeners();
  }

  Future<void> setModel(String value) async {
    final trimmed = value.trim();
    _model = trimmed.isEmpty ? defaultModel : trimmed;
    await _save();
    notifyListeners();
  }

  Future<void> setSystemPrompt(String value) async {
    final trimmed = value.trim();
    _systemPrompt = trimmed.isEmpty ? defaultSystemPrompt : trimmed;
    await _save();
    notifyListeners();
  }

  Future<void> setTemperature(double value) async {
    _temperature = value.clamp(0.0, 2.0).toDouble();
    await _save();
    notifyListeners();
  }

  Future<void> setMaxTokens(int value) async {
    _maxTokens = value.clamp(16, 4000);
    await _save();
    notifyListeners();
  }

  Future<void> setTopP(double value) async {
    _topP = value.clamp(0.0, 1.0).toDouble();
    await _save();
    notifyListeners();
  }

  /// Clears only the stored API key (kept separate from tuning defaults).
  Future<void> clear() async {
    _apiKey = '';
    await _save();
    notifyListeners();
  }

  /// Restores the prompt and generation parameters to their defaults. Does not
  /// touch the API key or base URL.
  Future<void> resetTuningToDefaults() async {
    _model = defaultModel;
    _systemPrompt = defaultSystemPrompt;
    _temperature = defaultTemperature;
    _maxTokens = defaultMaxTokens;
    _topP = defaultTopP;
    await _save();
    notifyListeners();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _apiKey = prefs.getString(_apiKeyKey) ?? '';
    _baseUrl = prefs.getString(_baseUrlKey) ?? _baseUrl;
    _model = prefs.getString(_modelKey) ?? _model;
    _systemPrompt = prefs.getString(_systemPromptKey) ?? _systemPrompt;
    _temperature = prefs.getDouble(_temperatureKey) ?? _temperature;
    _maxTokens = prefs.getInt(_maxTokensKey) ?? _maxTokens;
    _topP = prefs.getDouble(_topPKey) ?? _topP;
    _isLoaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setString(_apiKeyKey, _apiKey),
      prefs.setString(_baseUrlKey, _baseUrl),
      prefs.setString(_modelKey, _model),
      prefs.setString(_systemPromptKey, _systemPrompt),
      prefs.setDouble(_temperatureKey, _temperature),
      prefs.setInt(_maxTokensKey, _maxTokens),
      prefs.setDouble(_topPKey, _topP),
    ]);
  }
}
