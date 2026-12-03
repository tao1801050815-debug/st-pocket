import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/api_profile.dart';
import '../models/character.dart';
import '../models/chat_message.dart';
import '../models/usage_stats.dart';
import '../models/world_info.dart';
import 'png_card_parser.dart';

class LocalRepository {
  static const _settingsKey = 'st_pocket_standalone_settings_v1';
  static const _usageKey = 'st_pocket_usage_stats_v1';

  Directory? _rootDir;

  Future<Directory> _ensureRoot() async {
    if (_rootDir != null) return _rootDir!;
    final docs = await getApplicationDocumentsDirectory();
    final root = Directory('${docs.path}${Platform.pathSeparator}st_pocket');
    for (final sub in ['characters', 'avatars', 'worlds', 'chats']) {
      final dir = Directory('${root.path}${Platform.pathSeparator}$sub');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
    }
    _rootDir = root;
    return root;
  }

  Future<Directory> _subDir(String name) async {
    final root = await _ensureRoot();
    final dir = Directory('${root.path}${Platform.pathSeparator}$name');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _sanitize(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[\\/:*?"<>|\r\n]'), '_').trim();
    return cleaned.isEmpty ? 'unnamed' : cleaned;
  }

  Future<AppSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_settingsKey);
    if (raw == null || raw.isEmpty) {
      return const AppSettings();
    }
    try {
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  Future<Map<String, ProfileUsageStats>> loadUsageStats() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_usageKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final result = <String, ProfileUsageStats>{};
      for (final entry in decoded.entries) {
        if (entry.value is Map<String, dynamic>) {
          result[entry.key.toString()] =
              ProfileUsageStats.fromJson(entry.value as Map<String, dynamic>);
        }
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  Future<void> saveUsageStats(Map<String, ProfileUsageStats> stats) async {
    final prefs = await SharedPreferences.getInstance();
    final map = <String, dynamic>{
      for (final e in stats.entries) e.key: e.value.toJson(),
    };
    await prefs.setString(_usageKey, jsonEncode(map));
  }

  Future<List<StCharacter>> loadCharacters() async {
    final dir = await _subDir('characters');
    final files = await dir
        .list()
        .where((e) => e is File && e.path.endsWith('.json'))
        .cast<File>()
        .toList();

    final list = <StCharacter>[];
    for (final f in files) {
      try {
        final raw = await f.readAsString();
        final map = jsonDecode(raw) as Map<String, dynamic>;
        list.add(StCharacter.fromJson(map));
      } catch (_) {}
    }

    if (list.isEmpty) {
      final starter = StCharacter(
        id: 'starter_assistant',
        name: '灵境向导（示例）',
        description:
            '你是一位友好、博学的向导，帮助{{user}}快速测试 ST Pocket 手机端的大模型连接与对话体验。',
        firstMes:
            '你好，{{user}}！欢迎使用 **ST Pocket**。\n\n'
            '1. 点击底部 **「设置」** 填入你的 API 地址、API Key 和模型名；\n'
            '2. 点击底部 **「角色」** 右上角的 **「导入角色」**，支持导入 `.png` / `.json` / `.txt` 角色卡，或直接粘贴文本创建；\n'
            '3. 点击底部 **「世界书」** 导入 `.json` 世界书并绑定给角色。\n\n'
            '配好 API 后，直接给我发一句话测试连接吧！',
        creatorNotes: '内置示例角色，用于测试 API 是否连通',
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      await saveCharacter(starter);
      list.add(starter);
    }

    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  Future<void> saveCharacter(StCharacter character) async {
    final dir = await _subDir('characters');
    final file =
        File('${dir.path}${Platform.pathSeparator}${_sanitize(character.id)}.json');
    await file.writeAsString(jsonEncode(character.toLocalJson()));
  }

  Future<void> deleteCharacter(StCharacter character) async {
    final dir = await _subDir('characters');
    final file =
        File('${dir.path}${Platform.pathSeparator}${_sanitize(character.id)}.json');
    if (await file.exists()) {
      await file.delete();
    }
    if (character.avatarLocalPath != null) {
      final avatarFile = File(character.avatarLocalPath!);
      if (await avatarFile.exists()) {
        await avatarFile.delete();
      }
    }
    final chatDir = await _subDir('chats${Platform.pathSeparator}${_sanitize(character.id)}');
    if (await chatDir.exists()) {
      await chatDir.delete(recursive: true);
    }
  }

  Future<StCharacter> importCharacterBytes({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final lower = fileName.toLowerCase();
    final id = 'char_${DateTime.now().millisecondsSinceEpoch}';
    Map<String, dynamic> cardJson;
    String? avatarPath;

    if (lower.endsWith('.png') || PngCardParser.isPng(bytes)) {
      cardJson = PngCardParser.parsePngCard(bytes);
      final avatarDir = await _subDir('avatars');
      final file = File('${avatarDir.path}${Platform.pathSeparator}$id.png');
      await file.writeAsBytes(bytes);
      avatarPath = file.path;
    } else if (lower.endsWith('.json')) {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('JSON 角色卡格式无效');
      }
      cardJson = decoded;
    } else if (lower.endsWith('.txt') || lower.endsWith('.md')) {
      final text = utf8.decode(bytes, allowMalformed: true).trim();
      if (text.isEmpty) {
        throw const FormatException('文本文件内容为空');
      }
      final fallbackName = fileName
          .replaceAll(RegExp(r'\.(txt|md)$', caseSensitive: false), '')
          .trim();
      cardJson = parseTextCharacterPayload(
        rawText: text,
        fallbackName: fallbackName.isEmpty ? '文本角色' : fallbackName,
      );
    } else {
      throw const FormatException('仅支持 .png、.json、.txt 或 .md 格式的角色卡');
    }

    final character = StCharacter.fromJson(
      cardJson,
      fallbackId: id,
      avatarLocalPath: avatarPath,
    ).copyWith(updatedAt: DateTime.now().millisecondsSinceEpoch);

    await saveCharacter(character);
    return character;
  }

  /// 解析纯文本（或伪装成 .txt 的 JSON）为标准角色卡结构。
  static Map<String, dynamic> parseTextCharacterPayload({
    required String rawText,
    required String fallbackName,
    String? customFirstMes,
  }) {
    final trimmed = rawText.trim();
    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
      } catch (_) {
        // 不是合法 JSON，按普通纯文本设定处理
      }
    }

    var description = trimmed;
    var firstMes = (customFirstMes ?? '').trim();

    if (firstMes.isEmpty) {
      final greetingMatch = RegExp(
        r'(?:^|\n)\s*(?:开场白|首句|First\s*Message)\s*[:：]\s*([\s\S]+)$',
        caseSensitive: false,
      ).firstMatch(trimmed);
      if (greetingMatch != null) {
        firstMes = (greetingMatch.group(1) ?? '').trim();
        description = trimmed.substring(0, greetingMatch.start).trim();
      }
    }

    return {
      'name': fallbackName.trim().isEmpty ? '未命名角色' : fallbackName.trim(),
      'description': description,
      'first_mes': firstMes,
      'creator_notes': '从文本导入的角色卡',
    };
  }

  Future<StCharacter> createCharacterFromText({
    required String name,
    required String rawText,
    String firstMes = '',
  }) async {
    final id = 'char_${DateTime.now().millisecondsSinceEpoch}';
    final cardJson = parseTextCharacterPayload(
      rawText: rawText,
      fallbackName: name,
      customFirstMes: firstMes,
    );
    final character = StCharacter.fromJson(
      cardJson,
      fallbackId: id,
    ).copyWith(updatedAt: DateTime.now().millisecondsSinceEpoch);
    await saveCharacter(character);
    return character;
  }

  Future<List<WorldInfoBook>> loadWorldBooks() async {
    final dir = await _subDir('worlds');
    final files = await dir
        .list()
        .where((e) => e is File && e.path.endsWith('.json'))
        .cast<File>()
        .toList();

    final books = <WorldInfoBook>[];
    for (final f in files) {
      try {
        final raw = await f.readAsString();
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final baseName = f.uri.pathSegments.last.replaceAll('.json', '');
        books.add(WorldInfoBook.fromJson(baseName, map));
      } catch (_) {}
    }
    books.sort((a, b) => a.name.compareTo(b.name));
    return books;
  }

  Future<WorldInfoBook> importWorldBookBytes({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic> || !decoded.containsKey('entries')) {
      throw const FormatException('无效的世界书 JSON（缺少 entries 字段）');
    }
    final rawName = fileName.replaceAll(RegExp(r'\.json$', caseSensitive: false), '');
    final safeName = _sanitize(rawName);
    final dir = await _subDir('worlds');
    final file = File('${dir.path}${Platform.pathSeparator}$safeName.json');
    await file.writeAsBytes(bytes);
    return WorldInfoBook.fromJson(safeName, decoded);
  }

  Future<void> deleteWorldBook(String name) async {
    final dir = await _subDir('worlds');
    final file = File('${dir.path}${Platform.pathSeparator}${_sanitize(name)}.json');
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<List<ChatFileSummary>> listCharacterChats(String charId) async {
    final dir = await _subDir('chats${Platform.pathSeparator}${_sanitize(charId)}');
    final files = await dir
        .list()
        .where((e) => e is File && e.path.endsWith('.jsonl'))
        .cast<File>()
        .toList();

    final list = <ChatFileSummary>[];
    for (final f in files) {
      try {
        final lines = (await f.readAsLines())
            .where((l) => l.trim().isNotEmpty)
            .toList();
        final fileName = f.uri.pathSegments.last;
        final fileId = fileName.replaceAll('.jsonl', '');
        String preview = '';
        String date = (await f.lastModified()).toIso8601String();
        if (lines.isNotEmpty) {
          final last = jsonDecode(lines.last);
          if (last is Map<String, dynamic>) {
            preview = (last['mes'] ?? '').toString();
            if (last['send_date'] != null) {
              date = last['send_date'].toString();
            }
          }
        }
        list.add(ChatFileSummary(
          fileName: fileName,
          fileId: fileId,
          lastMesPreview: preview,
          lastMesDate: date,
          chatItems: lines.length,
        ));
      } catch (_) {}
    }
    list.sort((a, b) => b.lastMesDate.compareTo(a.lastMesDate));
    return list;
  }

  Future<List<ChatMessage>> loadChatMessages(
    String charId,
    String sessionId,
  ) async {
    final dir = await _subDir('chats${Platform.pathSeparator}${_sanitize(charId)}');
    final file =
        File('${dir.path}${Platform.pathSeparator}${_sanitize(sessionId)}.jsonl');
    if (!await file.exists()) return [];

    final lines = await file.readAsLines();
    final messages = <ChatMessage>[];
    for (final line in lines) {
      if (line.trim().isEmpty) continue;
      try {
        final map = jsonDecode(line);
        if (map is Map<String, dynamic> && map.containsKey('mes')) {
          messages.add(ChatMessage.fromJson(map));
        }
      } catch (_) {}
    }
    return messages;
  }

  Future<void> saveChatMessages(
    String charId,
    String sessionId,
    List<ChatMessage> messages,
  ) async {
    final dir = await _subDir('chats${Platform.pathSeparator}${_sanitize(charId)}');
    final file =
        File('${dir.path}${Platform.pathSeparator}${_sanitize(sessionId)}.jsonl');
    final content = messages.map((m) => jsonEncode(m.toJson())).join('\n');
    await file.writeAsString(content);
  }

  /// 将全部本地设置、角色卡、头像、世界书与聊天记录打包为 ZIP 字节流。
  Future<Uint8List> exportBackupZip(AppSettings settings) async {
    final root = await _ensureRoot();
    final archive = Archive();

    final settingsBytes = utf8.encode(
      const JsonEncoder.withIndent('  ').convert(settings.toJson()),
    );
    archive.addFile(
      ArchiveFile('settings.json', settingsBytes.length, settingsBytes),
    );

    final rootPathLen = root.path.length;
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final rel = entity.path
          .substring(rootPathLen)
          .replaceAll('\\', '/')
          .replaceFirst(RegExp(r'^/+'), '');
      if (rel.isEmpty) continue;
      final bytes = await entity.readAsBytes();
      archive.addFile(ArchiveFile(rel, bytes.length, bytes));
    }

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  /// 从备份 ZIP 恢复设置、角色卡、头像、世界书与聊天记录。
  Future<AppSettings?> importBackupZip(Uint8List zipBytes) async {
    final root = await _ensureRoot();
    final archive = ZipDecoder().decodeBytes(zipBytes);
    AppSettings? restoredSettings;

    for (final entry in archive) {
      if (!entry.isFile) continue;
      final normalized = entry.name.replaceAll('\\', '/');
      if (normalized.contains('..') || normalized.startsWith('/')) {
        continue;
      }
      final data = entry.content as List<int>;

      if (normalized == 'settings.json') {
        try {
          final map =
              jsonDecode(utf8.decode(data)) as Map<String, dynamic>;
          restoredSettings = AppSettings.fromJson(map);
          await saveSettings(restoredSettings);
        } catch (_) {}
        continue;
      }

      final target = File(
        '${root.path}${Platform.pathSeparator}${normalized.replaceAll('/', Platform.pathSeparator)}',
      );
      await target.parent.create(recursive: true);
      await target.writeAsBytes(data);
    }

    // 修复恢复后的本地头像绝对路径（跨设备恢复后文档目录路径不同）
    final avatarsDir = await _subDir('avatars');
    final charsDir = await _subDir('characters');
    await for (final entity in charsDir.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        final map = jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
        final id = map['id']?.toString();
        if (id != null && id.isNotEmpty) {
          final expectedAvatar =
              File('${avatarsDir.path}${Platform.pathSeparator}$id.png');
          if (await expectedAvatar.exists()) {
            map['avatarLocalPath'] = expectedAvatar.path;
            await entity.writeAsString(jsonEncode(map));
          }
        }
      } catch (_) {}
    }

    return restoredSettings;
  }
}
