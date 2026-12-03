import '../models/character.dart';
import '../models/chat_message.dart';
import '../models/prompt_preset.dart';
import '../models/regex_rule.dart';
import '../models/world_info.dart';

class BuiltPromptResult {
  final List<Map<String, String>> messages;
  final List<String> triggeredWorldEntryNames;

  const BuiltPromptResult({
    required this.messages,
    required this.triggeredWorldEntryNames,
  });
}

class PromptBuilder {
  static String replaceMacros(
    String input, {
    required String charName,
    required String userName,
  }) {
    if (input.isEmpty) return '';
    return input
        .replaceAll(RegExp(r'\{\{char\}\}', caseSensitive: false), charName)
        .replaceAll(RegExp(r'\{\{user\}\}', caseSensitive: false), userName);
  }

  static bool _matchesKeyword(String corpus, String key, bool caseSensitive) {
    final trimmed = key.trim();
    if (trimmed.isEmpty) return false;

    // 支持 SillyTavern 风格的正则关键词 /pattern/flags
    if (trimmed.startsWith('/') && trimmed.length > 2) {
      final lastSlash = trimmed.lastIndexOf('/');
      if (lastSlash > 0) {
        final pattern = trimmed.substring(1, lastSlash);
        final flags = trimmed.substring(lastSlash + 1);
        try {
          final reg = RegExp(
            pattern,
            caseSensitive: !flags.contains('i'),
            multiLine: flags.contains('m'),
            dotAll: flags.contains('s'),
          );
          return reg.hasMatch(corpus);
        } catch (_) {
          // 正则无效时降级为普通子串匹配
        }
      }
    }

    if (caseSensitive) {
      return corpus.contains(trimmed);
    }
    return corpus.toLowerCase().contains(trimmed.toLowerCase());
  }

  static List<WorldInfoEntry> _scanWorldEntries({
    required List<WorldInfoEntry> allEntries,
    required List<ChatMessage> history,
    required int scanDepth,
  }) {
    if (allEntries.isEmpty) return const [];

    final effectiveDepth = scanDepth <= 0 ? 4 : scanDepth;
    final startIdx =
        history.length > effectiveDepth ? history.length - effectiveDepth : 0;
    final corpusBuffer = StringBuffer();
    for (var i = startIdx; i < history.length; i++) {
      corpusBuffer.writeln(history[i].mes);
    }

    final triggered = <WorldInfoEntry>[];
    final seenContents = <String>{};

    // 支持最多 3 轮世界书递归扫描（A 条目触发后，其内容可继续触发 B 条目）
    for (var round = 0; round < 3; round++) {
      final corpus = corpusBuffer.toString();
      var addedInRound = 0;

      for (final entry in allEntries) {
        if (entry.disable || entry.content.trim().isEmpty) continue;
        final dedupeKey = entry.content.trim();
        if (seenContents.contains(dedupeKey)) continue;

        bool matched = (round == 0 && entry.constant);
        if (!matched && entry.keys.isNotEmpty) {
          final primaryHit = entry.keys
              .any((k) => _matchesKeyword(corpus, k, entry.caseSensitive));
          if (primaryHit) {
            if (entry.selective && entry.secondaryKeys.isNotEmpty) {
              matched = entry.secondaryKeys
                  .any((k) => _matchesKeyword(corpus, k, entry.caseSensitive));
            } else {
              matched = true;
            }
          }
        }

        if (matched) {
          seenContents.add(dedupeKey);
          triggered.add(entry);
          corpusBuffer.writeln(entry.content);
          addedInRound++;
        }
      }

      if (addedInRound == 0) break;
    }

    triggered.sort((a, b) => a.order.compareTo(b.order));
    return triggered;
  }

  static BuiltPromptResult build({
    required StCharacter character,
    required List<ChatMessage> history,
    required List<WorldInfoEntry> worldEntries,
    required String userName,
    required int maxContextTokens,
    int scanDepth = 4,
    PromptPreset? preset,
    List<RegexRule> regexRules = const [],
    String personaDescription = '',
    String authorNote = '',
    int authorNoteDepth = 4,
    bool continueFromLastAssistant = false,
  }) {
    final charName = character.name;
    final mergedEntries = <WorldInfoEntry>[
      ...worldEntries,
      ...character.embeddedEntries,
    ];

    final triggered = _scanWorldEntries(
      allEntries: mergedEntries,
      history: history,
      scanDepth: scanDepth,
    );

    final beforeCharWorld = <String>[];
    final afterCharWorld = <String>[];
    final triggeredNames = <String>[];

    for (final e in triggered) {
      final text = replaceMacros(
        e.content,
        charName: charName,
        userName: userName,
      ).trim();
      if (text.isEmpty) continue;
      triggeredNames.add(
        e.comment.trim().isNotEmpty
            ? e.comment.trim()
            : (e.keys.isNotEmpty ? e.keys.first : '常驻条目 #${e.uid}'),
      );
      if (e.position == 0) {
        beforeCharWorld.add(text);
      } else {
        afterCharWorld.add(text);
      }
    }

    final sysBuf = StringBuffer();
    if (preset != null && preset.systemPrompt.trim().isNotEmpty) {
      sysBuf.writeln(replaceMacros(
        preset.systemPrompt,
        charName: charName,
        userName: userName,
      ));
      sysBuf.writeln();
    }
    if (character.systemPrompt.trim().isNotEmpty) {
      sysBuf.writeln(replaceMacros(
        character.systemPrompt,
        charName: charName,
        userName: userName,
      ));
      sysBuf.writeln();
    } else if (preset == null || preset.systemPrompt.trim().isEmpty) {
      sysBuf.writeln(
        "Write $charName's next reply in a fictional chat between $charName and $userName.",
      );
      sysBuf.writeln();
    }

    if (beforeCharWorld.isNotEmpty) {
      sysBuf.writeln('[World Info]');
      for (final block in beforeCharWorld) {
        sysBuf.writeln(block);
      }
      sysBuf.writeln();
    }

    if (character.description.trim().isNotEmpty) {
      sysBuf.writeln('[$charName Description]');
      sysBuf.writeln(replaceMacros(
        character.description,
        charName: charName,
        userName: userName,
      ));
      sysBuf.writeln();
    }
    if (character.personality.trim().isNotEmpty) {
      sysBuf.writeln('[$charName Personality]');
      sysBuf.writeln(replaceMacros(
        character.personality,
        charName: charName,
        userName: userName,
      ));
      sysBuf.writeln();
    }
    if (character.scenario.trim().isNotEmpty) {
      sysBuf.writeln('[Scenario]');
      sysBuf.writeln(replaceMacros(
        character.scenario,
        charName: charName,
        userName: userName,
      ));
      sysBuf.writeln();
    }
    if (character.mesExample.trim().isNotEmpty) {
      sysBuf.writeln('[Example Dialogue]');
      sysBuf.writeln(replaceMacros(
        character.mesExample,
        charName: charName,
        userName: userName,
      ));
      sysBuf.writeln();
    }

    if (afterCharWorld.isNotEmpty) {
      sysBuf.writeln('[Additional World Info]');
      for (final block in afterCharWorld) {
        sysBuf.writeln(block);
      }
      sysBuf.writeln();
    }

    if (personaDescription.trim().isNotEmpty) {
      sysBuf.writeln('[$userName Persona]');
      sysBuf.writeln(replaceMacros(
        personaDescription,
        charName: charName,
        userName: userName,
      ).trim());
      sysBuf.writeln();
    }

    final messages = <Map<String, String>>[
      {'role': 'system', 'content': sysBuf.toString().trim()},
    ];

    // 粗略按字符预算裁剪过长历史，保留最近对话（1 token ≈ 2.2 字符，留 25% 给回复）
    final approxCharBudget = (maxContextTokens * 1.8).round();
    var usedChars = messages.first['content']!.length;
    final selectedHistory = <Map<String, String>>[];

    for (var i = history.length - 1; i >= 0; i--) {
      final msg = history[i];
      if (msg.isSystem) continue;
      final replaced = replaceMacros(
        msg.mes,
        charName: charName,
        userName: userName,
      );
      final content = RegexProcessor.apply(
        replaced,
        regexRules,
        forDisplay: false,
      ).trim();
      if (content.isEmpty) continue;
      if (selectedHistory.isNotEmpty &&
          usedChars + content.length > approxCharBudget) {
        break;
      }
      usedChars += content.length;
      selectedHistory.add({
        'role': msg.isUser ? 'user' : 'assistant',
        'content': content,
      });
    }

    final orderedHistory = selectedHistory.reversed.toList();

    // 按 SillyTavern 规范在距离末尾指定深度处插入作者注释（Author's Note）
    if (authorNote.trim().isNotEmpty) {
      final resolvedNote = replaceMacros(
        authorNote,
        charName: charName,
        userName: userName,
      ).trim();
      final depth = authorNoteDepth.clamp(0, orderedHistory.length);
      final insertIdx = orderedHistory.length - depth;
      orderedHistory.insert(insertIdx, {
        'role': 'system',
        'content': '[Author\'s Note]\n$resolvedNote',
      });
    }

    messages.addAll(orderedHistory);

    if (character.postHistoryInstructions.trim().isNotEmpty) {
      messages.add({
        'role': 'system',
        'content': replaceMacros(
          character.postHistoryInstructions,
          charName: charName,
          userName: userName,
        ).trim(),
      });
    }

    if (continueFromLastAssistant) {
      messages.add({
        'role': 'user',
        'content':
            '请紧接着你上一条回复的末尾自然续写，不要重复已经写过的内容，直接输出后续正文。',
      });
    }

    return BuiltPromptResult(
      messages: messages,
      triggeredWorldEntryNames: triggeredNames,
    );
  }
}
