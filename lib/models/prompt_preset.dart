class PromptPreset {
  final String name;
  final String systemPrompt;
  final double? temperature;
  final double? topP;
  final int? maxTokens;
  final int? maxContext;
  final int promptCount;

  const PromptPreset({
    required this.name,
    this.systemPrompt = '',
    this.temperature,
    this.topP,
    this.maxTokens,
    this.maxContext,
    this.promptCount = 0,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'systemPrompt': systemPrompt,
        'temperature': temperature,
        'topP': topP,
        'maxTokens': maxTokens,
        'maxContext': maxContext,
        'promptCount': promptCount,
      };

  factory PromptPreset.fromLocalJson(Map<String, dynamic> json) {
    return PromptPreset(
      name: (json['name'] ?? '自定义预设').toString(),
      systemPrompt: (json['systemPrompt'] ?? '').toString(),
      temperature: (json['temperature'] as num?)?.toDouble(),
      topP: (json['topP'] as num?)?.toDouble(),
      maxTokens: (json['maxTokens'] as num?)?.toInt(),
      maxContext: (json['maxContext'] as num?)?.toInt(),
      promptCount: (json['promptCount'] as num?)?.toInt() ?? 0,
    );
  }

  /// 解析 SillyTavern OpenAI / Chat Completion 预设 JSON。
  factory PromptPreset.fromSillyTavernJson(
    String fileName,
    Map<String, dynamic> json,
  ) {
    final cleanName =
        fileName.replaceAll(RegExp(r'\.json$', caseSensitive: false), '').trim();
    final promptsList = json['prompts'];
    final parts = <String>[];
    var count = 0;

    if (promptsList is List) {
      // 如果存在 prompt_order，尽量按默认角色(100001)的顺序与启用状态过滤
      final enabledById = <String, bool>{};
      final orderList = <String>[];
      final promptOrder = json['prompt_order'];
      if (promptOrder is List && promptOrder.isNotEmpty) {
        Map? targetOrder;
        for (final item in promptOrder.whereType<Map>()) {
          if (item['character_id'] == 100001) {
            targetOrder = item;
            break;
          }
        }
        targetOrder ??= promptOrder.first is Map ? promptOrder.first as Map : null;
        final orderEntries = targetOrder?['order'];
        if (orderEntries is List) {
          for (final o in orderEntries.whereType<Map>()) {
            final id = (o['identifier'] ?? '').toString();
            if (id.isNotEmpty) {
              orderList.add(id);
              enabledById[id] = o['enabled'] != false;
            }
          }
        }
      }

      final byId = <String, Map<String, dynamic>>{};
      final orderedMaps = <Map<String, dynamic>>[];

      for (final p in promptsList.whereType<Map<String, dynamic>>()) {
        final id = (p['identifier'] ?? '').toString();
        if (id.isNotEmpty) byId[id] = p;
      }

      if (orderList.isNotEmpty) {
        for (final id in orderList) {
          final p = byId[id];
          if (p != null && enabledById[id] != false) {
            orderedMaps.add(p);
          }
        }
      } else {
        for (final p in promptsList.whereType<Map<String, dynamic>>()) {
          if (p['enabled'] != false) orderedMaps.add(p);
        }
      }

      for (final p in orderedMaps) {
        if (p['marker'] == true) continue;
        final content = (p['content'] ?? '').toString().trim();
        if (content.isNotEmpty) {
          parts.add(content);
          count++;
        }
      }
    } else if (json['system_prompt'] is String) {
      final sp = (json['system_prompt'] as String).trim();
      if (sp.isNotEmpty) {
        parts.add(sp);
        count = 1;
      }
    }

    final rawTemp = json['temperature'] ?? json['temp'];
    final rawTopP = json['top_p'];
    final rawMaxTokens = json['openai_max_tokens'] ?? json['max_tokens'];
    final rawMaxContext = json['openai_max_context'] ?? json['max_context'];

    return PromptPreset(
      name: (json['name']?.toString().trim().isNotEmpty == true)
          ? json['name'].toString().trim()
          : (cleanName.isEmpty ? 'ST 预设' : cleanName),
      systemPrompt: parts.join('\n\n'),
      temperature: (rawTemp as num?)?.toDouble(),
      topP: (rawTopP as num?)?.toDouble(),
      maxTokens: (rawMaxTokens as num?)?.toInt(),
      maxContext: (rawMaxContext as num?)?.toInt(),
      promptCount: count,
    );
  }
}
