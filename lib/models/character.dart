import 'world_info.dart';

class StCharacter {
  final String id;
  final String name;
  final String avatar;
  final String? avatarLocalPath;
  final String description;
  final String personality;
  final String scenario;
  final String firstMes;
  final String mesExample;
  final String systemPrompt;
  final String postHistoryInstructions;
  final String creatorNotes;
  final List<String> tags;
  final List<String> alternateGreetings;
  final String? boundWorldName;
  final List<WorldInfoEntry> embeddedEntries;
  final int updatedAt;

  const StCharacter({
    required this.id,
    required this.name,
    this.avatar = '',
    this.avatarLocalPath,
    this.description = '',
    this.personality = '',
    this.scenario = '',
    this.firstMes = '',
    this.mesExample = '',
    this.systemPrompt = '',
    this.postHistoryInstructions = '',
    this.creatorNotes = '',
    this.tags = const [],
    this.alternateGreetings = const [],
    this.boundWorldName,
    this.embeddedEntries = const [],
    this.updatedAt = 0,
  });

  StCharacter copyWith({
    String? id,
    String? name,
    String? avatar,
    String? avatarLocalPath,
    String? description,
    String? personality,
    String? scenario,
    String? firstMes,
    String? mesExample,
    String? systemPrompt,
    String? postHistoryInstructions,
    String? creatorNotes,
    List<String>? tags,
    List<String>? alternateGreetings,
    String? boundWorldName,
    bool clearBoundWorld = false,
    List<WorldInfoEntry>? embeddedEntries,
    int? updatedAt,
  }) {
    return StCharacter(
      id: id ?? this.id,
      name: name ?? this.name,
      avatar: avatar ?? this.avatar,
      avatarLocalPath: avatarLocalPath ?? this.avatarLocalPath,
      description: description ?? this.description,
      personality: personality ?? this.personality,
      scenario: scenario ?? this.scenario,
      firstMes: firstMes ?? this.firstMes,
      mesExample: mesExample ?? this.mesExample,
      systemPrompt: systemPrompt ?? this.systemPrompt,
      postHistoryInstructions:
          postHistoryInstructions ?? this.postHistoryInstructions,
      creatorNotes: creatorNotes ?? this.creatorNotes,
      tags: tags ?? this.tags,
      alternateGreetings: alternateGreetings ?? this.alternateGreetings,
      boundWorldName:
          clearBoundWorld ? null : (boundWorldName ?? this.boundWorldName),
      embeddedEntries: embeddedEntries ?? this.embeddedEntries,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toLocalJson() => {
        'id': id,
        'name': name,
        'avatar': avatar,
        'avatarLocalPath': avatarLocalPath,
        'description': description,
        'personality': personality,
        'scenario': scenario,
        'first_mes': firstMes,
        'mes_example': mesExample,
        'system_prompt': systemPrompt,
        'post_history_instructions': postHistoryInstructions,
        'creator_notes': creatorNotes,
        'tags': tags,
        'alternate_greetings': alternateGreetings,
        'boundWorldName': boundWorldName,
        'updatedAt': updatedAt,
        'embeddedEntries': embeddedEntries.map((e) => e.toJson()).toList(),
      };

  factory StCharacter.fromJson(
    Map<String, dynamic> json, {
    String? fallbackId,
    String? avatarLocalPath,
  }) {
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final extensions = data['extensions'] is Map<String, dynamic>
        ? data['extensions'] as Map<String, dynamic>
        : const <String, dynamic>{};

    final worldRaw = json['boundWorldName'] ?? extensions['world'];
    final boundWorld = (worldRaw is String && worldRaw.trim().isNotEmpty)
        ? worldRaw.trim()
        : null;

    final rawGreetings =
        json['alternate_greetings'] ?? data['alternate_greetings'];
    final greetings = rawGreetings is List
        ? rawGreetings.whereType<String>().where((s) => s.isNotEmpty).toList()
        : <String>[];

    final rawTags = json['tags'] ?? data['tags'];
    final tags =
        rawTags is List ? rawTags.whereType<String>().toList() : <String>[];

    final embedded = <WorldInfoEntry>[];
    final localEmbedded = json['embeddedEntries'];
    if (localEmbedded is List) {
      for (var i = 0; i < localEmbedded.length; i++) {
        final item = localEmbedded[i];
        if (item is Map<String, dynamic>) {
          embedded.add(WorldInfoEntry.fromJson(item, fallbackUid: i));
        }
      }
    } else {
      final charBook = data['character_book'];
      if (charBook is Map<String, dynamic>) {
        final entriesRaw = charBook['entries'];
        if (entriesRaw is List) {
          for (var i = 0; i < entriesRaw.length; i++) {
            final item = entriesRaw[i];
            if (item is Map<String, dynamic>) {
              embedded.add(WorldInfoEntry.fromCharacterBookJson(item, i));
            }
          }
        } else if (entriesRaw is Map<String, dynamic>) {
          for (final entry in entriesRaw.entries) {
            if (entry.value is Map<String, dynamic>) {
              embedded.add(WorldInfoEntry.fromJson(
                entry.value as Map<String, dynamic>,
                fallbackUid: int.tryParse(entry.key) ?? embedded.length,
              ));
            }
          }
        }
      }
    }

    final resolvedName = (json['name'] ?? data['name'] ?? '未命名角色').toString();
    final resolvedId = (json['id'] ??
            fallbackId ??
            'char_${DateTime.now().millisecondsSinceEpoch}')
        .toString();

    return StCharacter(
      id: resolvedId,
      name: resolvedName,
      avatar: (json['avatar'] ?? '').toString(),
      avatarLocalPath:
          avatarLocalPath ?? json['avatarLocalPath']?.toString(),
      description:
          (data['description'] ?? json['description'] ?? '').toString(),
      personality:
          (data['personality'] ?? json['personality'] ?? '').toString(),
      scenario: (data['scenario'] ?? json['scenario'] ?? '').toString(),
      firstMes: (data['first_mes'] ?? json['first_mes'] ?? '').toString(),
      mesExample:
          (data['mes_example'] ?? json['mes_example'] ?? '').toString(),
      systemPrompt:
          (data['system_prompt'] ?? json['system_prompt'] ?? '').toString(),
      postHistoryInstructions: (data['post_history_instructions'] ??
              json['post_history_instructions'] ??
              '')
          .toString(),
      creatorNotes: (data['creator_notes'] ??
              json['creator_notes'] ??
              json['creatorcomment'] ??
              '')
          .toString(),
      tags: tags,
      alternateGreetings: greetings,
      boundWorldName: boundWorld,
      embeddedEntries: embedded,
      updatedAt: (json['updatedAt'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }
}
