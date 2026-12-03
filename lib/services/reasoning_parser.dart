class ParsedReasoningContent {
  final String reasoning;
  final String content;
  final bool isThinkingOpen;

  const ParsedReasoningContent({
    required this.reasoning,
    required this.content,
    this.isThinkingOpen = false,
  });
}

class ReasoningParser {
  static final _closedTagRegex = RegExp(
    r'<(think|thought|reasoning)>([\s\S]*?)</\1>',
    caseSensitive: false,
  );
  static final _openTagRegex = RegExp(
    r'<(think|thought|reasoning)>([\s\S]*)$',
    caseSensitive: false,
  );

  /// 将正文内嵌的 `<think>...</think>` 与已有协议层 reasoning 合并拆分为思考段与正文段。
  static ParsedReasoningContent split({
    required String rawContent,
    String externalReasoning = '',
  }) {
    final reasoningParts = <String>[];
    if (externalReasoning.trim().isNotEmpty) {
      reasoningParts.add(externalReasoning.trim());
    }

    var working = rawContent;
    final closedMatches = _closedTagRegex.allMatches(working).toList();
    if (closedMatches.isNotEmpty) {
      for (final m in closedMatches) {
        final inner = (m.group(2) ?? '').trim();
        if (inner.isNotEmpty) {
          reasoningParts.add(inner);
        }
      }
      working = working.replaceAll(_closedTagRegex, '');
    }

    var isThinkingOpen = false;
    final openMatch = _openTagRegex.firstMatch(working);
    if (openMatch != null) {
      isThinkingOpen = true;
      final inner = (openMatch.group(2) ?? '').trim();
      if (inner.isNotEmpty) {
        reasoningParts.add(inner);
      }
      working = working.substring(0, openMatch.start);
    }

    return ParsedReasoningContent(
      reasoning: reasoningParts.join('\n\n'),
      content: working.trimLeft(),
      isThinkingOpen: isThinkingOpen,
    );
  }
}
