import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AiExplainerService {
  static const _explanationCacheKey = 'ai_explanation_cache_v1';
  static const _maxCacheEntries = 200;

  final http.Client _client;
  Map<String, String>? _cachedExplanations;
  final String apiKey;
  final String baseUrl;
  final String model;
  final String systemPrompt;
  final double temperature;
  final int maxTokens;
  final double topP;

  /// A short signature of the prompt/parameters. Included in the cache key so
  /// changing settings yields fresh explanations instead of cached ones.
  final String tuningSignature;

  AiExplainerService({
    required this.apiKey,
    required this.baseUrl,
    required this.model,
    required this.systemPrompt,
    required this.temperature,
    required this.maxTokens,
    required this.topP,
    this.tuningSignature = '',
    http.Client? client,
  }) : _client = client ?? http.Client();

  bool get isConfigured => apiKey.trim().isNotEmpty;

  Future<String> explainSentence(
    String sentence, {
    String? bookTitle,
    String? chapterTitle,
    String? beforeContext,
    String? afterContext,
    List<String>? retrievedContext,
  }) async {
    if (!isConfigured) {
      throw const AiExplainerException(
        'Missing API key. Open Settings to configure AI.',
      );
    }

    final normalizedSentence = sentence.trim();
    if (normalizedSentence.isEmpty) {
      throw const AiExplainerException('Please select a sentence first.');
    }

    final cacheKey = _buildCacheKey(
      sentence: normalizedSentence,
      bookTitle: bookTitle,
      chapterTitle: chapterTitle,
      beforeContext: beforeContext,
      afterContext: afterContext,
      retrievedContext: retrievedContext,
    );
    await _ensureCacheLoaded();
    final cached = _cachedExplanations?[cacheKey];
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }

    const maxAttempts = 3;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        final response = await _client
            .post(
              Uri.parse('$baseUrl/chat/completions'),
              headers: {
                'Authorization': 'Bearer $apiKey',
                'Content-Type': 'application/json',
                // Optional OpenRouter attribution headers (ignored by other
                // OpenAI-compatible providers).
                'HTTP-Referer': 'https://wilfredocasas.com/read-shakespeare',
                'X-Title': 'Read Shakespeare',
              },
              body: jsonEncode({
                'model': model,
                'temperature': temperature,
                'max_tokens': maxTokens,
                'top_p': topP,
                'messages': [
                  {
                    'role': 'system',
                    'content':
                        systemPrompt.trim().isEmpty
                            ? 'You are a reading assistant. Explain the '
                                'selected passage in plain, modern English in '
                                '2-3 short sentences.'
                            : systemPrompt.trim(),
                  },
                  {
                    'role': 'user',
                    'content': _buildUserPrompt(
                      sentence: normalizedSentence,
                      bookTitle: bookTitle,
                      chapterTitle: chapterTitle,
                      beforeContext: beforeContext,
                      afterContext: afterContext,
                      retrievedContext: retrievedContext,
                    ),
                  },
                ],
              }),
            )
            .timeout(const Duration(seconds: 25));

        final shouldRetry = _isRetryableStatus(response.statusCode);
        if (shouldRetry && attempt < maxAttempts) {
          await Future.delayed(Duration(milliseconds: 500 * attempt));
          continue;
        }

        if (response.statusCode >= 400) {
          throw AiExplainerException(
            _extractErrorMessage(
              response.body,
              statusCode: response.statusCode,
            ),
          );
        }

        final body = jsonDecode(response.body);
        final output = _extractOutputText(body);
        if (output == null || output.trim().isEmpty) {
          throw const AiExplainerException('No explanation returned from AI.');
        }

        final cleaned = _sanitizeExplanation(output);
        await _saveToCache(cacheKey, cleaned);
        return cleaned;
      } on TimeoutException {
        if (attempt == maxAttempts) {
          throw const AiExplainerException(
            'The AI request timed out. Please try again.',
          );
        }
        await Future.delayed(Duration(milliseconds: 500 * attempt));
      } on AiExplainerException {
        // A real API/content error (e.g. 4xx, empty output) — do not retry.
        rethrow;
      } catch (_) {
        // Network-level errors differ by platform (SocketException on mobile,
        // ClientException on web). Treat any other error as a transient
        // network failure and retry.
        if (attempt == maxAttempts) {
          throw const AiExplainerException(
            'Network error while contacting AI. Check your connection and try '
            'again.',
          );
        }
        await Future.delayed(Duration(milliseconds: 500 * attempt));
      }
    }

    throw const AiExplainerException('Unable to get explanation right now.');
  }

  bool _isRetryableStatus(int statusCode) {
    return statusCode == 429 || statusCode >= 500;
  }

  String _extractErrorMessage(String raw, {required int statusCode}) {
    try {
      final parsed = jsonDecode(raw);
      final error = parsed['error'];
      if (error is Map<String, dynamic>) {
        final message = error['message'];
        if (message is String && message.isNotEmpty) {
          return _friendlyError(message, statusCode: statusCode);
        }
      }
    } catch (_) {}

    if (statusCode == 429) {
      return 'Rate limit reached. Please wait a minute and try again.';
    }
    if (statusCode == 401 || statusCode == 403) {
      return 'API key rejected. Check your key and provider settings.';
    }
    if (statusCode >= 500) {
      return 'AI provider is temporarily unavailable. Try again shortly.';
    }
    return 'AI request failed.';
  }

  String _friendlyError(String message, {required int statusCode}) {
    final lower = message.toLowerCase();
    if (lower.contains('quota') || lower.contains('insufficient_quota')) {
      return 'Provider quota exceeded. Try a different model/provider or retry later.';
    }
    if (lower.contains('rate limit') || statusCode == 429) {
      return 'Rate limit reached. Please wait a minute and try again.';
    }
    if (statusCode == 401 || statusCode == 403) {
      return 'API key rejected. Check your key and provider settings.';
    }
    if (lower.contains('timeout')) {
      return 'The AI request timed out. Please try again.';
    }
    return message;
  }

  String _buildUserPrompt({
    required String sentence,
    String? bookTitle,
    String? chapterTitle,
    String? beforeContext,
    String? afterContext,
    List<String>? retrievedContext,
  }) {
    final buffer = StringBuffer();

    if (bookTitle != null && bookTitle.trim().isNotEmpty) {
      buffer.writeln('Book title: ${bookTitle.trim()}');
    }
    if (chapterTitle != null && chapterTitle.trim().isNotEmpty) {
      buffer.writeln('Chapter: ${chapterTitle.trim()}');
    }

    final before = _clipContext(beforeContext);
    final after = _clipContext(afterContext);
    if (before.isNotEmpty || after.isNotEmpty) {
      buffer.writeln('Context around the selected sentence:');
      if (before.isNotEmpty) {
        buffer.writeln('Before: $before');
      }
      if (after.isNotEmpty) {
        buffer.writeln('After: $after');
      }
    }

    final supporting = _clipRetrievedContext(retrievedContext);
    if (supporting.isNotEmpty) {
      buffer.writeln('Potentially relevant passages from this same book:');
      for (var i = 0; i < supporting.length; i++) {
        buffer.writeln('Passage ${i + 1}: ${supporting[i]}');
      }
    }

    buffer.writeln('Selected sentence: $sentence');
    buffer.writeln(
      'Use the context when relevant, but explain only the selected sentence.',
    );
    return buffer.toString().trim();
  }

  String _buildCacheKey({
    required String sentence,
    String? bookTitle,
    String? chapterTitle,
    String? beforeContext,
    String? afterContext,
    List<String>? retrievedContext,
  }) {
    final title = (bookTitle ?? '').trim().toLowerCase();
    final chapter = (chapterTitle ?? '').trim().toLowerCase();
    final before = _cacheContextFragment(beforeContext);
    final after = _cacheContextFragment(afterContext);
    final retrieved = _cacheRetrievedContextFragment(retrievedContext);
    return '$tuningSignature|$title|$chapter|$before|$after|$retrieved|${sentence.toLowerCase()}';
  }

  String _clipContext(String? raw) {
    if (raw == null) {
      return '';
    }
    final text = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.length <= 550) {
      return text;
    }
    return text.substring(0, 550).trim();
  }

  String _cacheContextFragment(String? raw) {
    if (raw == null) {
      return '';
    }
    final text = raw.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();
    if (text.length <= 160) {
      return text;
    }
    return text.substring(0, 160);
  }

  List<String> _clipRetrievedContext(List<String>? chunks) {
    if (chunks == null || chunks.isEmpty) {
      return [];
    }

    return chunks
        .map((chunk) => chunk.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((chunk) => chunk.isNotEmpty)
        .take(4)
        .map((chunk) => chunk.length <= 350 ? chunk : chunk.substring(0, 350))
        .toList();
  }

  String _cacheRetrievedContextFragment(List<String>? chunks) {
    final clipped = _clipRetrievedContext(chunks);
    if (clipped.isEmpty) {
      return '';
    }
    return clipped.join('|').toLowerCase();
  }

  Future<void> _ensureCacheLoaded() async {
    if (_cachedExplanations != null) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_explanationCacheKey);
    if (raw == null || raw.isEmpty) {
      _cachedExplanations = {};
      return;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        _cachedExplanations = {};
        return;
      }
      _cachedExplanations = decoded.map(
        (key, value) => MapEntry(key, value?.toString() ?? ''),
      )..removeWhere((_, value) => value.isEmpty);
    } catch (_) {
      _cachedExplanations = {};
    }
  }

  Future<void> _saveToCache(String key, String value) async {
    await _ensureCacheLoaded();
    final cache = _cachedExplanations!;
    cache.remove(key);
    cache[key] = value;

    if (cache.length > _maxCacheEntries) {
      final removeCount = cache.length - _maxCacheEntries;
      final oldestKeys = cache.keys.take(removeCount).toList();
      for (final oldestKey in oldestKeys) {
        cache.remove(oldestKey);
      }
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_explanationCacheKey, jsonEncode(cache));
  }

  String? _extractOutputText(dynamic responseBody) {
    if (responseBody is! Map<String, dynamic>) {
      return null;
    }

    // Chat Completions format (OpenRouter / OpenAI-compatible): the primary
    // path for this app.
    final choices = responseBody['choices'];
    if (choices is List && choices.isNotEmpty) {
      final first = choices.first;
      if (first is Map<String, dynamic>) {
        final message = first['message'];
        if (message is Map<String, dynamic>) {
          final content = message['content'];
          if (content is String && content.trim().isNotEmpty) {
            return content;
          }
          // Some providers return content as a list of parts.
          if (content is List) {
            final buffer = StringBuffer();
            for (final part in content) {
              if (part is Map<String, dynamic>) {
                final text = part['text'];
                if (text is String && text.isNotEmpty) {
                  buffer.write(text);
                }
              }
            }
            if (buffer.isNotEmpty) {
              return buffer.toString();
            }
          }
        }
      }
    }

    // Backward-compatible fallbacks for the Responses API format.
    final outputText = responseBody['output_text'];
    if (outputText is String && outputText.isNotEmpty) {
      return outputText;
    }

    final output = responseBody['output'];
    if (output is! List) {
      return null;
    }

    final buffer = StringBuffer();
    for (final item in output) {
      if (item is! Map<String, dynamic>) {
        continue;
      }
      final content = item['content'];
      if (content is! List) {
        continue;
      }
      for (final part in content) {
        if (part is! Map<String, dynamic>) {
          continue;
        }
        final text = part['text'];
        if (text is String && text.isNotEmpty) {
          if (buffer.isNotEmpty) {
            buffer.writeln();
          }
          buffer.write(text);
        }
      }
    }

    if (buffer.isEmpty) {
      return null;
    }
    return buffer.toString();
  }

  String _sanitizeExplanation(String raw) {
    var text = raw;

    text = text.replaceAll(
      RegExp(r'<think>[\s\S]*?</think>', dotAll: true),
      '',
    );
    text = text.replaceAll(RegExp(r'```[\s\S]*?```', dotAll: true), '');

    final finalAnswerMatch = RegExp(
      r'(?:final answer|answer)\s*:\s*([\s\S]+)$',
      caseSensitive: false,
    ).firstMatch(text);
    if (finalAnswerMatch != null) {
      text = finalAnswerMatch.group(1) ?? text;
    }

    text = text
        .split('\n')
        .where((line) {
          final l = line.trim().toLowerCase();
          return !(l.startsWith('reasoning:') ||
              l.startsWith('analysis:') ||
              l.startsWith('thought process:') ||
              l.startsWith('chain of thought:'));
        })
        .join(' ');

    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();

    final sentences =
        text
            .split(RegExp(r'(?<=[.!?])\s+'))
            .where((s) => s.trim().isNotEmpty)
            .toList();

    if (sentences.isEmpty) {
      return text;
    }

    final brief = sentences.take(3).join(' ').trim();
    if (brief.length <= 420) {
      return brief;
    }
    return '${brief.substring(0, 420).trim()}...';
  }
}

class AiExplainerException implements Exception {
  final String message;

  const AiExplainerException(this.message);

  @override
  String toString() => message;
}
