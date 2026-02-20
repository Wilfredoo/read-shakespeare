import 'dart:convert';

import 'package:http/http.dart' as http;

class AiExplainerService {
  static const _apiKey = String.fromEnvironment('OPENAI_API_KEY');
  static const _model = String.fromEnvironment(
    'OPENAI_MODEL',
    defaultValue: 'gpt-4o-mini',
  );
  static const _baseUrl = String.fromEnvironment(
    'OPENAI_BASE_URL',
    defaultValue: 'https://api.openai.com/v1',
  );

  final http.Client _client;

  AiExplainerService({http.Client? client}) : _client = client ?? http.Client();

  bool get isConfigured => _apiKey.isNotEmpty;

  Future<String> explainSentence(String sentence) async {
    if (!isConfigured) {
      throw const AiExplainerException(
        'Missing OPENAI_API_KEY. Start app with --dart-define=OPENAI_API_KEY=...',
      );
    }

    final response = await _client
        .post(
          Uri.parse('$_baseUrl/responses'),
          headers: {
            'Authorization': 'Bearer $_apiKey',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'model': _model,
            'input': [
              {
                'role': 'system',
                'content': [
                  {
                    'type': 'input_text',
                    'text':
                        'You explain Shakespeare in plain modern English. Return only the final explanation in 2-3 short sentences. Do not show reasoning steps, internal thoughts, analysis sections, or chain-of-thought.',
                  },
                ],
              },
              {
                'role': 'user',
                'content': [
                  {
                    'type': 'input_text',
                    'text': 'Explain this sentence:\n$sentence',
                  },
                ],
              },
            ],
          }),
        )
        .timeout(const Duration(seconds: 25));

    if (response.statusCode >= 400) {
      throw AiExplainerException(_extractErrorMessage(response.body));
    }

    final body = jsonDecode(response.body);
    final output = _extractOutputText(body);
    if (output == null || output.trim().isEmpty) {
      throw const AiExplainerException('No explanation returned from AI.');
    }

    return _sanitizeExplanation(output);
  }

  String _extractErrorMessage(String raw) {
    try {
      final parsed = jsonDecode(raw);
      final error = parsed['error'];
      if (error is Map<String, dynamic>) {
        final message = error['message'];
        if (message is String && message.isNotEmpty) {
          return message;
        }
      }
    } catch (_) {
      return 'AI request failed.';
    }
    return 'AI request failed.';
  }

  String? _extractOutputText(dynamic responseBody) {
    if (responseBody is! Map<String, dynamic>) {
      return null;
    }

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
