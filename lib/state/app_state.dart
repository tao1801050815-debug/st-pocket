import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../models/api_profile.dart';
import '../models/character.dart';
import '../models/prompt_preset.dart';
import '../models/regex_rule.dart';
import '../models/usage_stats.dart';
import '../models/world_info.dart';
import '../services/balance_service.dart';
import '../services/direct_llm_client.dart';
import '../services/local_llm_client.dart';
import '../services/local_model_manager.dart';
import '../services/local_repository.dart';
import '../theme/magic_theme.dart';

class AppState extends ChangeNotifier {
  final LocalRepository repo = LocalRepository();
  final DirectLlmClient cloudLlm = DirectLlmClient();
  final LocalLlmClient localLlm = LocalLlmClient();
  final LocalModelManager modelManager = LocalModelManager();

  AppState() {
    localLlm.onLoadingStateChanged = (loading, status) {
      _localModelLoading = loading;
      _localModelStatus = status;
      notifyListeners();
    };
  }

  /// 兼容旧代码引用，同时按当前配置档自动路由到云端 API 或本地 GGUF 引擎。
  LlmEngine get llm =>
      _settings.activeProfile.isLocal ? localLlm : cloudLlm;

  AppSettings _settings = const AppSettings();
  List<StCharacter> _characters = const [];
  List<WorldInfoBook> _worldBooks = const [];
  List<String> _availableModels = const [];
  Map<String, ProfileUsageStats> _usageByProfile = {};
  final Map<String, ApiBalanceInfo> _balanceByProfile = {};
  bool _refreshingBalance = false;
  bool _localModelLoading = false;
  String _localModelStatus = '';
  bool _initialized = false;

  AppSettings get settings => _settings;
  MagicThemeSpec get magicTheme => MagicThemes.byId(_settings.themeId);
  List<StCharacter> get characters => _characters;
  List<WorldInfoBook> get worldBooks => _worldBooks;
  List<String> get availableModels => _availableModels;
  bool get refreshingBalance => _refreshingBalance;
  bool get localModelLoading => _localModelLoading;
  String get localModelStatus => _localModelStatus;
  bool get initialized => _initialized;

  ProfileUsageStats get currentProfileUsage {
    final profile = _settings.activeProfile;
    return _usageByProfile[profile.id] ??
        ProfileUsageStats(
          profileId: profile.id,
          currency: ModelPricingCatalog.resolve(profile).currency,
        );
  }

  ApiBalanceInfo? get currentProfileBalance {
    final profile = _settings.activeProfile;
    final cached = _balanceByProfile[profile.id];
    if (cached != null) return cached;
    if (profile.manualBudget != null) {
      return BalanceService.buildManualBudgetBalance(
        profile: profile,
        stats: currentProfileUsage,
      );
    }
    return null;
  }

  Future<void> init() async {
    _settings = await repo.loadSettings();
    _characters = await repo.loadCharacters();
    _worldBooks = await repo.loadWorldBooks();
    _usageByProfile = await repo.loadUsageStats();
    _initialized = true;
    notifyListeners();
  }

  Future<void> updateSettings(AppSettings next) async {
    final prevProfile = _settings.activeProfile;
    _settings = next;
    final curProfile = _settings.activeProfile;
    if (prevProfile.id == curProfile.id &&
        prevProfile.manualBudget != curProfile.manualBudget &&
        curProfile.manualBudget != null) {
      _balanceByProfile[curProfile.id] = BalanceService.buildManualBudgetBalance(
        profile: curProfile,
        stats: currentProfileUsage,
      );
    } else if (prevProfile.id == curProfile.id &&
        prevProfile.manualBudget != null &&
        curProfile.manualBudget == null) {
      _balanceByProfile.remove(curProfile.id);
    }
    await repo.saveSettings(next);
    notifyListeners();
  }

  Future<void> recordUsage(TokenUsage usage) async {
    final profile = _settings.activeProfile;
    final current = currentProfileUsage;
    final updated = current.add(usage);
    _usageByProfile = Map<String, ProfileUsageStats>.from(_usageByProfile)
      ..[profile.id] = updated;
    if (profile.manualBudget != null) {
      _balanceByProfile[profile.id] = BalanceService.buildManualBudgetBalance(
        profile: profile,
        stats: updated,
      );
    }
    await repo.saveUsageStats(_usageByProfile);
    notifyListeners();
  }

  Future<void> resetCurrentProfileUsage() async {
    final profile = _settings.activeProfile;
    final cleared = ProfileUsageStats(
      profileId: profile.id,
      currency: ModelPricingCatalog.resolve(profile).currency,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _usageByProfile = Map<String, ProfileUsageStats>.from(_usageByProfile)
      ..[profile.id] = cleared;
    if (profile.manualBudget != null) {
      _balanceByProfile[profile.id] = BalanceService.buildManualBudgetBalance(
        profile: profile,
        stats: cleared,
      );
    }
    await repo.saveUsageStats(_usageByProfile);
    notifyListeners();
  }

  Future<List<String>> refreshModels() async {
    final list = await cloudLlm.fetchModels(_settings);
    _availableModels = list;
    notifyListeners();
    return list;
  }

  Future<ApiBalanceInfo> refreshCurrentBalance() async {
    final profile = _settings.activeProfile;
    if (profile.isLocal) {
      final localInfo = ApiBalanceInfo(
        balance: 0,
        currency: '¥',
        providerLabel: '本地离线引擎',
        message: '使用本机 GGUF 离线推理，完全免费、不消耗云端余额',
        supported: true,
        fetchedAt: DateTime.now().millisecondsSinceEpoch,
      );
      _balanceByProfile[profile.id] = localInfo;
      notifyListeners();
      return localInfo;
    }
    _refreshingBalance = true;
    notifyListeners();
    try {
      final info = await BalanceService.fetchBalance(
        profile: profile,
        stats: currentProfileUsage,
      );
      _balanceByProfile[profile.id] = info;
      return info;
    } finally {
      _refreshingBalance = false;
      notifyListeners();
    }
  }

  Future<void> toggleGlobalWorld(String worldName) async {
    final set = _settings.globalWorldNames.toSet();
    if (set.contains(worldName)) {
      set.remove(worldName);
    } else {
      set.add(worldName);
    }
    await updateSettings(_settings.copyWith(globalWorldNames: set.toList()));
  }

  Future<StCharacter> importCharacter({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final imported =
        await repo.importCharacterBytes(bytes: bytes, fileName: fileName);
    _characters = await repo.loadCharacters();
    notifyListeners();
    return imported;
  }

  Future<StCharacter> createCharacterFromText({
    required String name,
    required String rawText,
    String firstMes = '',
  }) async {
    final created = await repo.createCharacterFromText(
      name: name,
      rawText: rawText,
      firstMes: firstMes,
    );
    _characters = await repo.loadCharacters();
    notifyListeners();
    return created;
  }

  Future<void> deleteCharacter(StCharacter character) async {
    await repo.deleteCharacter(character);
    _characters = await repo.loadCharacters();
    notifyListeners();
  }

  Future<void> bindWorldToCharacter(
    StCharacter character,
    String? worldName,
  ) async {
    final updated = character.copyWith(
      boundWorldName: worldName,
      clearBoundWorld: worldName == null || worldName.isEmpty,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await repo.saveCharacter(updated);
    _characters = await repo.loadCharacters();
    notifyListeners();
  }

  Future<WorldInfoBook> importWorldBook({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final book =
        await repo.importWorldBookBytes(bytes: bytes, fileName: fileName);
    _worldBooks = await repo.loadWorldBooks();
    notifyListeners();
    return book;
  }

  Future<void> deleteWorldBook(String name) async {
    await repo.deleteWorldBook(name);
    if (_settings.globalWorldNames.contains(name)) {
      await toggleGlobalWorld(name);
    }
    _worldBooks = await repo.loadWorldBooks();
    notifyListeners();
  }

  Future<PromptPreset> importSillyTavernPreset({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('预设 JSON 格式无效');
    }
    final preset = PromptPreset.fromSillyTavernJson(fileName, decoded);
    var next = _settings.copyWith(activePreset: preset);
    if (preset.temperature != null) {
      next = next.copyWith(temperature: preset.temperature);
    }
    if (preset.topP != null) {
      next = next.copyWith(topP: preset.topP);
    }
    if (preset.maxTokens != null && preset.maxTokens! >= 512) {
      next = next.copyWith(maxTokens: preset.maxTokens);
    }
    if (preset.maxContext != null && preset.maxContext! >= 4096) {
      next = next.copyWith(maxContext: preset.maxContext);
    }
    await updateSettings(next);
    return preset;
  }

  Future<int> importRegexRulesJson(Uint8List bytes) async {
    final decoded = jsonDecode(utf8.decode(bytes));
    final imported = <RegexRule>[];
    if (decoded is List) {
      for (final item in decoded.whereType<Map<String, dynamic>>()) {
        imported.add(RegexRule.fromJson(item));
      }
    } else if (decoded is Map<String, dynamic>) {
      imported.add(RegexRule.fromJson(decoded));
    } else {
      throw const FormatException('正则 JSON 格式无效');
    }
    if (imported.isEmpty) {
      throw const FormatException('未在文件中找到有效正则规则');
    }
    final merged = [..._settings.regexRules, ...imported];
    await updateSettings(_settings.copyWith(regexRules: merged));
    return imported.length;
  }

  Future<Uint8List> exportBackupZip() {
    return repo.exportBackupZip(_settings);
  }

  Future<void> restoreBackupZip(Uint8List zipBytes) async {
    final restored = await repo.importBackupZip(zipBytes);
    if (restored != null) {
      _settings = restored;
    } else {
      _settings = await repo.loadSettings();
    }
    _characters = await repo.loadCharacters();
    _worldBooks = await repo.loadWorldBooks();
    notifyListeners();
  }

  List<WorldInfoEntry> collectWorldEntriesForCharacter(StCharacter character) {
    final targetNames = <String>{
      ..._settings.globalWorldNames,
      if (character.boundWorldName != null) character.boundWorldName!,
    };
    final result = <WorldInfoEntry>[];
    for (final book in _worldBooks) {
      if (targetNames.contains(book.name)) {
        result.addAll(book.entries);
      }
    }
    return result;
  }
}
