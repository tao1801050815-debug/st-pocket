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
  final int? cachedPromptTokens;
  final int? completionTokens;
  final int? totalTokens;
  final double? tokensPerSecond;

  const StreamChunk({
    this.contentDelta = '',
    this.reasoningDelta = '',
    this.promptTokens,
    this.cachedPromptTokens,
    this.completionTokens,
    this.totalTokens,
    this.tokensPerSecond,
  });

  bool get hasUsage =>
      promptTokens != null ||
      cachedPromptTokens != null ||
      completionTokens != null ||
      totalTokens != null;
}

abstract class LlmEngine {
  Stream<StreamChunk> streamGenerate({
    required List<Map<String, String>> messages,
    required AppSettings settings,
  });

  void cancelActiveGeneration();
}
