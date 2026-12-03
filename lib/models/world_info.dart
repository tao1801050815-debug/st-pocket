class WorldInfoEntry {
  final int uid;
  final List<String> keys;
  final List<String> secondaryKeys;
  final String comment;
  final String content;
  final bool constant;
  final bool selective;
  final int order;
  final int position;
  final int depth;
  final bool disable;
  final bool caseSensitive;

  const WorldInfoEntry({
    required this.uid,
    this.keys = const [],
    this.secondaryKeys = const [],
    this.comment = '',
    this.content = '',
    this.constant = false,
    this.selective = false,
    this.order = 100,
    this.position = 0,
    this.depth = 4,
    this.disable = false,
    this.caseSensitive = false,
  });

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'key': keys,
        'keysecondary': secondaryKeys,
        'comment': comment,
        'content': content,
        'constant': constant,
        'selective': selective,
        'order': order,
        'position': position,
        'depth': depth,
        'disable': disable,
        'caseSensitive': caseSensitive,
      };

  static List<String> _parseStringList(dynamic raw) {
    if (raw is List) {
      return raw
          .map((e) => e.toString().trim())
          .where((s) => s.isNotEmpty)
          .toList();
    }
    if (raw is String && raw.trim().isNotEmpty) {
      return raw
          .split(',')
          .map((e) => e.trim())
          .where((s) => s.isNotEmpty)
          .toList();
    }
    return const [];
  }

  factory WorldInfoEntry.fromJson(
    Map<String, dynamic> json, {
    int fallbackUid = 0,
  }) {
    return WorldInfoEntry(
      uid: (json['uid'] as num?)?.toInt() ?? fallbackUid,
      keys: _parseStringList(json['key'] ?? json['keys']),
      secondaryKeys:
          _parseStringList(json['keysecondary'] ?? json['secondary_keys']),
      comment: (json['comment'] ?? json['name'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      constant: json['constant'] == true,
      selective: json['selective'] == true,
      order: (json['order'] as num?)?.toInt() ??
          (json['insertion_order'] as num?)?.toInt() ??
          100,
      position: (json['position'] as num?)?.toInt() ?? 0,
      depth: (json['depth'] as num?)?.toInt() ?? 4,
      disable: json['disable'] == true || json['enabled'] == false,
      caseSensitive: json['caseSensitive'] == true ||
          json['case_sensitive'] == true,
    );
  }

  factory WorldInfoEntry.fromCharacterBookJson(
    Map<String, dynamic> json,
    int index,
  ) {
    final posRaw = json['position'];
    int position = 0;
    if (posRaw is num) {
      position = posRaw.toInt();
    } else if (posRaw == 'after_char') {
      position = 1;
    }
    return WorldInfoEntry(
      uid: (json['id'] as num?)?.toInt() ?? index,
      keys: _parseStringList(json['keys']),
      secondaryKeys: _parseStringList(json['secondary_keys']),
      comment: (json['name'] ?? json['comment'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      constant: json['constant'] == true,
      selective: json['selective'] == true,
      order: (json['insertion_order'] as num?)?.toInt() ?? 100,
      position: position,
      depth: (json['extensions']?['depth'] as num?)?.toInt() ?? 4,
      disable: json['enabled'] == false,
      caseSensitive: json['case_sensitive'] == true,
    );
  }
}

class WorldInfoBook {
  final String name;
  final List<WorldInfoEntry> entries;

  const WorldInfoBook({
    required this.name,
    required this.entries,
  });

  factory WorldInfoBook.fromJson(String name, Map<String, dynamic> json) {
    final list = <WorldInfoEntry>[];
    final entriesRaw = json['entries'];
    if (entriesRaw is Map<String, dynamic>) {
      for (final e in entriesRaw.entries) {
        if (e.value is Map<String, dynamic>) {
          list.add(WorldInfoEntry.fromJson(
            e.value as Map<String, dynamic>,
            fallbackUid: int.tryParse(e.key) ?? list.length,
          ));
        }
      }
    } else if (entriesRaw is List) {
      for (var i = 0; i < entriesRaw.length; i++) {
        final item = entriesRaw[i];
        if (item is Map<String, dynamic>) {
          list.add(WorldInfoEntry.fromJson(item, fallbackUid: i));
        }
      }
    }
    list.sort((a, b) => a.order.compareTo(b.order));
    return WorldInfoBook(name: name, entries: list);
  }
}
