import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/api_profile.dart';

class LlmApiException implements Exception {
  final String message;
  final int? statusCode;

  LlmApiException(this.message, {this.statusCode});

  @override
  String toString() =>
      statusCode != null ? '[$statusCode] $message' : message;
}

class StreamChunk {
  final String contentDelta;
  final String reasoningDelta;
  final int? promptTokens;
  final int? completionTokens;
  final int? totalTokens;

  const StreamChunk({
    this.contentDelta = '',
    this.reasoningDelta = '',
    this.promptTokens,
    this.completionTokens,
    this.totalTokens,
  });

  bool get hasUsage =>
      promptTokens != null || completionTokens != null || totalTokens != null;
}

/// 手机端直连 OpenAI 兼容大模型 API（无需电脑中转）
class DirectLlmClient {
  http.Client? _activeStreamClient;

  void cancelActiveGeneration() {
    _activeStreamClient?.close();
    _activeStreamClient = null;
  }

  Map<String, String> _buildHeaders(AppSettings settings) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'text/event-stream, application/json',
    };
    if (settings.apiKey.trim().isNotEmpty) {
      headers['Authorization'] = 'Bearer ${settings.apiKey.trim()}';
    }
    return headers;
  }

  Future<List<String>> fetchModels(AppSettings settings) async {
    final base = settings.normalizedBaseUrl;
    if (base.isEmpty) {
      throw LlmApiException('请先填写 API 地址');
    }
    final uri = Uri.parse('$base/models');
    final resp = await http
        .get(uri, headers: _buildHeaders(settings))
        .timeout(const Duration(seconds: 15));

    if (resp.statusCode != 200) {
      throw LlmApiException('获取模型列表失败', statusCode: resp.statusCode);
    }
    final decoded = jsonDecode(resp.body);
    if (decoded is Map && decoded['data'] is List) {
      final models = (decoded['data'] as List)
          .whereType<Map>()
          .map((e) => (e['id'] ?? '').toString())
          .where((s) => s.isNotEmpty)
          .toList();
      models.sort();
      return models;
    }
    return const [];
  }

  Stream<StreamChunk> streamGenerate({
    required List<Map<String, String>> messages,
    required AppSettings settings,
  }) async* {
    final base = settings.normalizedBaseUrl;
    if (base.isEmpty) {
      throw LlmApiException('请先到「设置」页填写 API 地址与 API Key');
    }
    if (settings.model.trim().isEmpty) {
      throw LlmApiException('请先到「设置」页填写或选择模型名称');
    }

    cancelActiveGeneration();
    final client = http.Client();
    _activeStreamClient = client;

    try {
      final endpoint = base.endsWith('/chat/completions')
          ? base
          : '$base/chat/completions';

      Future<http.StreamedResponse> sendWithOptions(bool includeUsage) {
        final body = <String, dynamic>{
          'model': settings.model.trim(),
          'messages': messages,
          'max_tokens': settings.maxTokens,
          'temperature': settings.temperature,
          'top_p': settings.topP,
          'stream': settings.enableStreaming,
        };
        if (settings.enableStreaming && includeUsage) {
          body['stream_options'] = const {'include_usage': true};
        }
        final request = http.Request('POST', Uri.parse(endpoint));
        request.headers.addAll(_buildHeaders(settings));
        request.body = jsonEncode(body);
        return client.send(request).timeout(const Duration(seconds: 60));
      }

      var response = await sendWithOptions(true);

      if (response.statusCode == 400 && settings.enableStreaming) {
        final errPreview = await response.stream.bytesToString();
        if (errPreview.toLowerCase().contains('stream_options')) {
          response = await sendWithOptions(false);
        } else {
          throw LlmApiException(
            _extractErrorMessage(errPreview, response.statusCode),
            statusCode: response.statusCode,
          );
        }
      }

      if (response.statusCode != 200) {
        final errText = await response.stream.bytesToString();
        throw LlmApiException(
          _extractErrorMessage(errText, response.statusCode),
          statusCode: response.statusCode,
        );
      }

      final contentType = (response.headers['content-type'] ?? '').toLowerCase();
      if (!settings.enableStreaming ||
          contentType.contains('application/json')) {
        final full = await response.stream.bytesToString();
        final chunk = _extractChunk(full);
        if (chunk != null) yield chunk;
        return;
      }

      final lines = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter());

      await for (final rawLine in lines) {
        final line = rawLine.trim();
        if (line.isEmpty || line.startsWith(':')) continue;
        if (!line.startsWith('data:')) continue;
        final payload = line.substring(5).trim();
        if (payload == '[DONE]') break;

        final chunk = _extractChunk(payload);
        if (chunk != null &&
            (chunk.contentDelta.isNotEmpty ||
                chunk.reasoningDelta.isNotEmpty ||
                chunk.hasUsage)) {
          yield chunk;
        }
      }
    } finally {
      if (identical(_activeStreamClient, client)) {
        _activeStreamClient = null;
      }
      client.close();
    }
  }

  String _extractErrorMessage(String errText, int statusCode) {
    String msg = '请求失败（HTTP $statusCode）';
    try {
      final parsed = jsonDecode(errText);
      if (parsed is Map) {
        final err = parsed['error'];
        if (err is Map && err['message'] != null) {
          msg = err['message'].toString();
        } else if (err != null) {
          msg = err.toString();
        }
      }
    } catch (_) {
      if (errText.trim().isNotEmpty) {
        final t = errText.trim();
        msg = t.length > 220 ? t.substring(0, 220) : t;
      }
    }
    return msg;
  }

  StreamChunk? _extractChunk(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return null;

      String content = '';
      String reasoning = '';
      final choices = decoded['choices'];
      if (choices is List && choices.isNotEmpty && choices.first is Map) {
        final first = choices.first as Map;
        final delta = first['delta'] ?? first['message'];
        if (delta is Map) {
          content = (delta['content'] ?? '').toString();
          reasoning = (delta['reasoning_content'] ??
                  delta['reasoning'] ??
                  delta['thinking'] ??
                  '')
              .toString();
        }
      }

      int? promptTokens;
      int? completionTokens;
      int? totalTokens;
      final usage = decoded['usage'];
      if (usage is Map) {
        promptTokens =
            (usage['prompt_tokens'] as num?)?.toInt() ??
            (usage['input_tokens'] as num?)?.toInt();
        completionTokens =
            (usage['completion_tokens'] as num?)?.toInt() ??
            (usage['output_tokens'] as num?)?.toInt();
        totalTokens = (usage['total_tokens'] as num?)?.toInt();
      }

      if (content.isEmpty &&
          reasoning.isEmpty &&
          promptTokens == null &&
          completionTokens == null &&
          totalTokens == null) {
        return null;
      }

      return StreamChunk(
        contentDelta: content,
        reasoningDelta: reasoning,
        promptTokens: promptTokens,
        completionTokens: completionTokens,
        totalTokens: totalTokens,
      );
    } catch (_) {}
    return null;
  }
}
