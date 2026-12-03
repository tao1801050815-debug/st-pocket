class RegexRule {
  final String id;
  final String name;
  final String pattern;
  final String replacement;
  final bool enabled;
  final bool applyToDisplay;
  final bool applyToPrompt;
  final bool caseSensitive;

  const RegexRule({
    required this.id,
    required this.name,
    required this.pattern,
    required this.replacement,
    this.enabled = true,
    this.applyToDisplay = true,
    this.applyToPrompt = false,
    this.caseSensitive = false,
  });

  RegexRule copyWith({
    String? id,
    String? name,
    String? pattern,
    String? replacement,
    bool? enabled,
    bool? applyToDisplay,
    bool? applyToPrompt,
    bool? caseSensitive,
  }) {
    return RegexRule(
      id: id ?? this.id,
      name: name ?? this.name,
      pattern: pattern ?? this.pattern,
      replacement: replacement ?? this.replacement,
      enabled: enabled ?? this.enabled,
      applyToDisplay: applyToDisplay ?? this.applyToDisplay,
      applyToPrompt: applyToPrompt ?? this.applyToPrompt,
      caseSensitive: caseSensitive ?? this.caseSensitive,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'pattern': pattern,
        'replacement': replacement,
        'enabled': enabled,
        'applyToDisplay': applyToDisplay,
        'applyToPrompt': applyToPrompt,
        'caseSensitive': caseSensitive,
      };

  factory RegexRule.fromJson(Map<String, dynamic> json) {
    // 同时兼容 ST 原生正则导出格式（scriptName / findRegex / replaceString / disabled）
    final pattern =
        (json['pattern'] ?? json['findRegex'] ?? '').toString();
    final replacement =
        (json['replacement'] ?? json['replaceString'] ?? '').toString();
    final name =
        (json['name'] ?? json['scriptName'] ?? '未命名正则').toString();
    final enabled = json.containsKey('enabled')
        ? json['enabled'] == true
        : json['disabled'] != true;

    final markdownOnly = json['markdownOnly'] == true;
    final promptOnly = json['promptOnly'] == true;

    return RegexRule(
      id: (json['id'] ?? 'rx_${DateTime.now().microsecondsSinceEpoch}')
          .toString(),
      name: name,
      pattern: pattern,
      replacement: replacement,
      enabled: enabled,
      applyToDisplay: json['applyToDisplay'] as bool? ?? !promptOnly,
      applyToPrompt: json['applyToPrompt'] as bool? ?? (!markdownOnly && promptOnly),
      caseSensitive: json['caseSensitive'] as bool? ?? false,
    );
  }
}

class RegexProcessor {
  static RegExp? _compile(String rawPattern, {required bool caseSensitive}) {
    final trimmed = rawPattern.trim();
    if (trimmed.isEmpty) return null;

    var pattern = trimmed;
    var cs = caseSensitive;
    var multiLine = true;
    var dotAll = false;

    // 兼容 JS/ST 风格 /pattern/flags
    if (trimmed.startsWith('/') && trimmed.length > 2) {
      final lastSlash = trimmed.lastIndexOf('/');
      if (lastSlash > 0) {
        pattern = trimmed.substring(1, lastSlash);
        final flags = trimmed.substring(lastSlash + 1);
        cs = !flags.contains('i');
        multiLine = flags.contains('m') || !flags.contains('s');
        dotAll = flags.contains('s');
      }
    }

    try {
      return RegExp(
        pattern,
        caseSensitive: cs,
        multiLine: multiLine,
        dotAll: dotAll,
      );
    } catch (_) {
      return null;
    }
  }

  static String apply(
    String input,
    List<RegexRule> rules, {
    required bool forDisplay,
  }) {
    if (input.isEmpty || rules.isEmpty) return input;
    var output = input;
    for (final rule in rules) {
      if (!rule.enabled) continue;
      if (forDisplay && !rule.applyToDisplay) continue;
      if (!forDisplay && !rule.applyToPrompt) continue;

      final regex = _compile(rule.pattern, caseSensitive: rule.caseSensitive);
      if (regex == null) continue;

      output = output.replaceAllMapped(regex, (match) {
        var rep = rule.replacement;
        // 支持 $1, $2 ... 捕获组替换
        rep = rep.replaceAllMapped(RegExp(r'\$(\d+)'), (gMatch) {
          final groupIdx = int.tryParse(gMatch.group(1) ?? '');
          if (groupIdx != null && groupIdx <= match.groupCount) {
            return match.group(groupIdx) ?? '';
          }
          return gMatch.group(0) ?? '';
        });
        return rep;
      });
    }
    return output;
  }
}
