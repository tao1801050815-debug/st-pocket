class ChatMessage {
  final String name;
  final bool isUser;
  final bool isSystem;
  final String mes;
  final String sendDate;
  final List<String> swipes;
  final int swipeId;
  final Map<String, dynamic> extra;
  final Map<String, dynamic> rawFields;

  const ChatMessage({
    required this.name,
    required this.isUser,
    this.isSystem = false,
    required this.mes,
    this.sendDate = '',
    this.swipes = const [],
    this.swipeId = 0,
    this.extra = const {},
    this.rawFields = const {},
  });

  String get reasoning {
    final swipeInfo = extra['swipe_info'];
    if (swipeInfo is List &&
        swipeId >= 0 &&
        swipeId < swipeInfo.length &&
        swipeInfo[swipeId] is Map) {
      final r = (swipeInfo[swipeId] as Map)['extra']?['reasoning'];
      if (r is String && r.trim().isNotEmpty) return r;
    }
    final r = extra['reasoning'];
    if (r is String) return r;
    return '';
  }

  int get effectiveSwipeCount => swipes.isEmpty ? 1 : swipes.length;

  ChatMessage copyWith({
    String? name,
    bool? isUser,
    bool? isSystem,
    String? mes,
    String? sendDate,
    List<String>? swipes,
    int? swipeId,
    Map<String, dynamic>? extra,
    String? reasoningText,
  }) {
    final nextExtra = Map<String, dynamic>.from(extra ?? this.extra);
    if (reasoningText != null) {
      nextExtra['reasoning'] = reasoningText;
    }
    return ChatMessage(
      name: name ?? this.name,
      isUser: isUser ?? this.isUser,
      isSystem: isSystem ?? this.isSystem,
      mes: mes ?? this.mes,
      sendDate: sendDate ?? this.sendDate,
      swipes: swipes ?? this.swipes,
      swipeId: swipeId ?? this.swipeId,
      extra: nextExtra,
      rawFields: rawFields,
    );
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final mesText = (json['mes'] ?? '').toString();
    final rawSwipes = json['swipes'];
    final swipes = rawSwipes is List
        ? rawSwipes.map((e) => e.toString()).toList()
        : <String>[mesText];
    final swipeId = (json['swipe_id'] as num?)?.toInt() ?? 0;
    final extra = json['extra'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(json['extra'] as Map<String, dynamic>)
        : <String, dynamic>{};

    return ChatMessage(
      name: (json['name'] ?? '').toString(),
      isUser: json['is_user'] == true,
      isSystem: json['is_system'] == true,
      mes: mesText,
      sendDate: (json['send_date'] ?? '').toString(),
      swipes: swipes,
      swipeId: swipeId.clamp(0, swipes.isEmpty ? 0 : swipes.length - 1),
      extra: extra,
      rawFields: Map<String, dynamic>.from(json),
    );
  }

  Map<String, dynamic> toJson() {
    final map = Map<String, dynamic>.from(rawFields);
    map['name'] = name;
    map['is_user'] = isUser;
    map['is_system'] = isSystem;
    map['mes'] = mes;
    map['send_date'] =
        sendDate.isEmpty ? DateTime.now().toIso8601String() : sendDate;
    if (swipes.isNotEmpty) {
      map['swipes'] = swipes;
      map['swipe_id'] = swipeId;
    }
    map['extra'] = extra;
    return map;
  }
}

class ChatFileSummary {
  final String fileName;
  final String fileId;
  final String lastMesPreview;
  final String lastMesDate;
  final int chatItems;

  const ChatFileSummary({
    required this.fileName,
    required this.fileId,
    this.lastMesPreview = '',
    this.lastMesDate = '',
    this.chatItems = 0,
  });

  factory ChatFileSummary.fromJson(Map<String, dynamic> json) {
    final fileName = (json['file_name'] ?? '').toString();
    final fileId = (json['file_id'] ??
            (fileName.endsWith('.jsonl')
                ? fileName.substring(0, fileName.length - 6)
                : fileName))
        .toString();
    return ChatFileSummary(
      fileName: fileName,
      fileId: fileId,
      lastMesPreview: (json['mes'] ?? '').toString(),
      lastMesDate: (json['last_mes'] ?? '').toString(),
      chatItems: (json['chat_items'] as num?)?.toInt() ?? 0,
    );
  }
}
