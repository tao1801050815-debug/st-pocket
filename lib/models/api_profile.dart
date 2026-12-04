import 'prompt_preset.dart';
import 'regex_rule.dart';

enum ApiEngineType {
  cloud,
  local;

  static ApiEngineType fromString(String? raw) {
    if (raw == 'local') return ApiEngineType.local;
    return ApiEngineType.cloud;
  }
}

enum ChatScrollMode {
  /// 生成中跟随底部，完成后平滑滚回本次回复开头（默认推荐）
  jumpToReplyStart,

  /// 一直跟随到底部
  followBottom,

  /// 静默阅读模式：发完后定位到回复开头，不再自动滚动
  readingMode;

  static ChatScrollMode fromString(String? raw) {
    switch (raw) {
      case 'followBottom':
        return ChatScrollMode.followBottom;
      case 'readingMode':
        return ChatScrollMode.readingMode;
      default:
        return ChatScrollMode.jumpToReplyStart;
    }
  }

  String get label {
    switch (this) {
      case ChatScrollMode.jumpToReplyStart:
        return '生成完跳回回复开头（推荐）';
      case ChatScrollMode.followBottom:
        return '一直跟随到底部';
      case ChatScrollMode.readingMode:
        return '静默阅读模式';
    }
  }

  String get description {
    switch (this) {
      case ChatScrollMode.jumpToReplyStart:
        return '生成中跟随输出，完成后平滑滚回本条回复开头方便阅读';
      case ChatScrollMode.followBottom:
        return '传统打字机模式，手动上滑自动暂停跟随';
      case ChatScrollMode.readingMode:
        return '定位到新回复开头后不自动滚屏，完全手动控制';
    }
  }
}

class UserPersona {
  final String id;
  final String name;
  final String description;

  const UserPersona({
    required this.id,
    required this.name,
    this.description = '',
  });

  UserPersona copyWith({
    String? id,
    String? name,
    String? description,
  }) {
    return UserPersona(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
      };

  factory UserPersona.fromJson(Map<String, dynamic> json) {
    return UserPersona(
      id: (json['id'] ?? 'persona_${DateTime.now().microsecondsSinceEpoch}')
          .toString(),
      name: (json['name'] ?? '玩家').toString(),
      description: (json['description'] ?? '').toString(),
    );
  }
}

class QuickReplyItem {
  final String id;
  final String label;
  final String content;
  final bool autoSend;

  const QuickReplyItem({
    required this.id,
    required this.label,
    required this.content,
    this.autoSend = true,
  });

  QuickReplyItem copyWith({
    String? id,
    String? label,
    String? content,
    bool? autoSend,
  }) {
    return QuickReplyItem(
      id: id ?? this.id,
      label: label ?? this.label,
      content: content ?? this.content,
      autoSend: autoSend ?? this.autoSend,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'content': content,
        'autoSend': autoSend,
      };

  factory QuickReplyItem.fromJson(Map<String, dynamic> json) {
    return QuickReplyItem(
      id: (json['id'] ?? 'qr_${DateTime.now().microsecondsSinceEpoch}')
          .toString(),
      label: (json['label'] ?? '快捷指令').toString(),
      content: (json['content'] ?? '').toString(),
      autoSend: json['autoSend'] as bool? ?? true,
    );
  }
}

class ApiProviderPreset {
  final String label;
  final String baseUrl;
  final String defaultModel;

  const ApiProviderPreset({
    required this.label,
    required this.baseUrl,
    required this.defaultModel,
  });
}

class ApiProfile {
  final String id;
  final String name;
  final ApiEngineType engineType;
  final String baseUrl;
  final String apiKey;
  final String model;
  final String? localModelPath;
  final int localContextSize;
  final int localGpuLayers;
  final double? inputPricePerMillion;
  final double? cachedInputPricePerMillion;
  final double? outputPricePerMillion;
  final String? currencySymbol;
  final double? manualBudget;

  const ApiProfile({
    required this.id,
    required this.name,
    this.engineType = ApiEngineType.cloud,
    required this.baseUrl,
    this.apiKey = '',
    required this.model,
    this.localModelPath,
    this.localContextSize = 4096,
    this.localGpuLayers = -1,
    this.inputPricePerMillion,
    this.cachedInputPricePerMillion,
    this.outputPricePerMillion,
    this.currencySymbol,
    this.manualBudget,
  });

  bool get isLocal => engineType == ApiEngineType.local;

  String get displayModelName {
    if (isLocal) {
      if (model.trim().isNotEmpty) return model.trim();
      final p = localModelPath ?? '';
      if (p.isEmpty) return '未选择本地模型';
      final parts = p.split(RegExp(r'[\\/]'));
      return parts.isEmpty ? p : parts.last;
    }
    return model;
  }

  ApiProfile copyWith({
    String? id,
    String? name,
    ApiEngineType? engineType,
    String? baseUrl,
    String? apiKey,
    String? model,
    String? localModelPath,
    bool clearLocalModelPath = false,
    int? localContextSize,
    int? localGpuLayers,
    double? inputPricePerMillion,
    bool clearInputPrice = false,
    double? cachedInputPricePerMillion,
    bool clearCachedInputPrice = false,
    double? outputPricePerMillion,
    bool clearOutputPrice = false,
    String? currencySymbol,
    bool clearCurrencySymbol = false,
    double? manualBudget,
    bool clearManualBudget = false,
  }) {
    return ApiProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      engineType: engineType ?? this.engineType,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      localModelPath:
          clearLocalModelPath ? null : (localModelPath ?? this.localModelPath),
      localContextSize: localContextSize ?? this.localContextSize,
      localGpuLayers: localGpuLayers ?? this.localGpuLayers,
      inputPricePerMillion: clearInputPrice
          ? null
          : (inputPricePerMillion ?? this.inputPricePerMillion),
      cachedInputPricePerMillion: clearCachedInputPrice
          ? null
          : (cachedInputPricePerMillion ?? this.cachedInputPricePerMillion),
      outputPricePerMillion: clearOutputPrice
          ? null
          : (outputPricePerMillion ?? this.outputPricePerMillion),
      currencySymbol: clearCurrencySymbol
          ? null
          : (currencySymbol ?? this.currencySymbol),
      manualBudget:
          clearManualBudget ? null : (manualBudget ?? this.manualBudget),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'engineType': engineType.name,
        'baseUrl': baseUrl,
        'apiKey': apiKey,
        'model': model,
        if (localModelPath != null && localModelPath!.isNotEmpty)
          'localModelPath': localModelPath,
        'localContextSize': localContextSize,
        'localGpuLayers': localGpuLayers,
        if (inputPricePerMillion != null)
          'inputPricePerMillion': inputPricePerMillion,
        if (cachedInputPricePerMillion != null)
          'cachedInputPricePerMillion': cachedInputPricePerMillion,
        if (outputPricePerMillion != null)
          'outputPricePerMillion': outputPricePerMillion,
        if (currencySymbol != null && currencySymbol!.isNotEmpty)
          'currencySymbol': currencySymbol,
        if (manualBudget != null) 'manualBudget': manualBudget,
      };

  factory ApiProfile.fromJson(Map<String, dynamic> json) {
    return ApiProfile(
      id: (json['id'] ?? 'prof_${DateTime.now().microsecondsSinceEpoch}')
          .toString(),
      name: (json['name'] ?? '默认配置').toString(),
      engineType: ApiEngineType.fromString(json['engineType'] as String?),
      baseUrl: (json['baseUrl'] ?? 'https://api.deepseek.com/v1').toString(),
      apiKey: (json['apiKey'] ?? '').toString(),
      model: (json['model'] ?? 'deepseek-chat').toString(),
      localModelPath: json['localModelPath'] as String?,
      localContextSize: (json['localContextSize'] as num?)?.toInt() ?? 4096,
      localGpuLayers: (json['localGpuLayers'] as num?)?.toInt() ?? -1,
      inputPricePerMillion: (json['inputPricePerMillion'] as num?)?.toDouble(),
      cachedInputPricePerMillion:
          (json['cachedInputPricePerMillion'] as num?)?.toDouble(),
      outputPricePerMillion:
          (json['outputPricePerMillion'] as num?)?.toDouble(),
      currencySymbol: json['currencySymbol'] as String?,
      manualBudget: (json['manualBudget'] as num?)?.toDouble(),
    );
  }
}

class AppSettings {
  static const defaultProfile = ApiProfile(
    id: 'default_deepseek',
    name: 'DeepSeek',
    baseUrl: 'https://api.deepseek.com/v1',
    model: 'deepseek-chat',
  );

  static const defaultPersona = UserPersona(
    id: 'default_persona',
    name: '玩家',
    description: '',
  );

  static const defaultQuickReplies = <QuickReplyItem>[
    QuickReplyItem(
      id: 'qr_continue',
      label: '继续推进',
      content: '请继续推进剧情，不要跳过细节。',
      autoSend: true,
    ),
    QuickReplyItem(
      id: 'qr_status',
      label: '状态面板',
      content: '请输出当前角色与我的最新状态面板。',
      autoSend: true,
    ),
    QuickReplyItem(
      id: 'qr_dice',
      label: '掷骰 1d20',
      content: '【动作检定：投掷 1d20 骰子决定本次行动结果】',
      autoSend: false,
    ),
  ];

  final List<ApiProfile> apiProfiles;
  final String activeProfileId;
  final int maxTokens;
  final int maxContext;
  final double temperature;
  final double topP;
  final String userName;
  final List<UserPersona> personas;
  final String activePersonaId;
  final List<QuickReplyItem> quickReplies;
  final bool showQuickReplies;
  final ChatScrollMode chatScrollMode;
  final bool enableHaptics;
  final bool useHfMirror;
  final bool collapseThinkingByDefault;
  final bool enableStreaming;
  final bool enableLatexPanels;
  final bool showUsageBar;
  final bool enableBackgroundAnimation;
  final bool enableBlurEffects;
  final List<String> globalWorldNames;
  final String themeId;
  final String githubRepo;
  final bool autoCheckUpdate;
  final String ignoredUpdateTag;
  final PromptPreset? activePreset;
  final List<RegexRule> regexRules;

  const AppSettings({
    this.apiProfiles = const [defaultProfile],
    this.activeProfileId = 'default_deepseek',
    this.maxTokens = 4096,
    this.maxContext = 32768,
    this.temperature = 1.0,
    this.topP = 1.0,
    this.userName = '玩家',
    this.personas = const [defaultPersona],
    this.activePersonaId = 'default_persona',
    this.quickReplies = defaultQuickReplies,
    this.showQuickReplies = true,
    this.chatScrollMode = ChatScrollMode.jumpToReplyStart,
    this.enableHaptics = true,
    this.useHfMirror = true,
    this.collapseThinkingByDefault = true,
    this.enableStreaming = true,
    this.enableLatexPanels = true,
    this.showUsageBar = true,
    this.enableBackgroundAnimation = false,
    this.enableBlurEffects = true,
    this.globalWorldNames = const [],
    this.themeId = 'crimson_gold',
    this.githubRepo = 'tao1801050815-debug/st-pocket',
    this.autoCheckUpdate = true,
    this.ignoredUpdateTag = '',
    this.activePreset,
    this.regexRules = const [],
  });

  static const presets = <ApiProviderPreset>[
    ApiProviderPreset(
      label: 'DeepSeek',
      baseUrl: 'https://api.deepseek.com/v1',
      defaultModel: 'deepseek-chat',
    ),
    ApiProviderPreset(
      label: 'OpenAI',
      baseUrl: 'https://api.openai.com/v1',
      defaultModel: 'gpt-4o',
    ),
    ApiProviderPreset(
      label: 'OpenRouter',
      baseUrl: 'https://openrouter.ai/api/v1',
      defaultModel: 'deepseek/deepseek-r1',
    ),
    ApiProviderPreset(
      label: 'Gemini 兼容',
      baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
      defaultModel: 'gemini-2.5-flash',
    ),
    ApiProviderPreset(
      label: '硅基流动',
      baseUrl: 'https://api.siliconflow.cn/v1',
      defaultModel: 'deepseek-ai/DeepSeek-V3',
    ),
  ];

  ApiProfile get activeProfile {
    if (apiProfiles.isEmpty) return defaultProfile;
    for (final p in apiProfiles) {
      if (p.id == activeProfileId) return p;
    }
    return apiProfiles.first;
  }

  UserPersona get activePersona {
    if (personas.isEmpty) {
      return UserPersona(id: 'default_persona', name: userName);
    }
    for (final p in personas) {
      if (p.id == activePersonaId) return p;
    }
    return personas.first;
  }

  String get effectiveUserName =>
      activePersona.name.trim().isEmpty ? userName : activePersona.name.trim();

  String get apiBaseUrl => activeProfile.baseUrl;
  String get apiKey => activeProfile.apiKey;
  String get model => activeProfile.model;

  String get normalizedBaseUrl {
    var url = apiBaseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  bool get isApiReady {
    final p = activeProfile;
    if (p.isLocal) {
      return (p.localModelPath ?? '').trim().isNotEmpty;
    }
    return normalizedBaseUrl.isNotEmpty && model.trim().isNotEmpty;
  }

  AppSettings updateActiveProfile(ApiProfile updated) {
    final list = apiProfiles.isEmpty
        ? [defaultProfile]
        : List<ApiProfile>.from(apiProfiles);
    final idx = list.indexWhere((p) => p.id == activeProfile.id);
    if (idx >= 0) {
      list[idx] = updated;
    } else {
      list.add(updated);
    }
    return copyWith(apiProfiles: list, activeProfileId: updated.id);
  }

  AppSettings copyWith({
    List<ApiProfile>? apiProfiles,
    String? activeProfileId,
    String? apiBaseUrl,
    String? apiKey,
    String? model,
    int? maxTokens,
    int? maxContext,
    double? temperature,
    double? topP,
    String? userName,
    List<UserPersona>? personas,
    String? activePersonaId,
    List<QuickReplyItem>? quickReplies,
    bool? showQuickReplies,
    ChatScrollMode? chatScrollMode,
    bool? enableHaptics,
    bool? useHfMirror,
    bool? collapseThinkingByDefault,
    bool? enableStreaming,
    bool? enableLatexPanels,
    bool? showUsageBar,
    bool? enableBackgroundAnimation,
    bool? enableBlurEffects,
    List<String>? globalWorldNames,
    String? themeId,
    String? githubRepo,
    bool? autoCheckUpdate,
    String? ignoredUpdateTag,
    PromptPreset? activePreset,
    bool clearActivePreset = false,
    List<RegexRule>? regexRules,
  }) {
    var nextProfiles = apiProfiles ?? this.apiProfiles;
    var nextActiveId = activeProfileId ?? this.activeProfileId;

    if (apiBaseUrl != null || apiKey != null || model != null) {
      final list = nextProfiles.isEmpty
          ? [defaultProfile]
          : List<ApiProfile>.from(nextProfiles);
      var idx = list.indexWhere((p) => p.id == nextActiveId);
      if (idx < 0) idx = 0;
      list[idx] = list[idx].copyWith(
        baseUrl: apiBaseUrl,
        apiKey: apiKey,
        model: model,
      );
      nextProfiles = list;
      nextActiveId = list[idx].id;
    }

    var nextPersonas = personas ?? this.personas;
    var nextActivePersonaId = activePersonaId ?? this.activePersonaId;
    if (userName != null && personas == null) {
      final list = nextPersonas.isEmpty
          ? [UserPersona(id: 'default_persona', name: userName)]
          : List<UserPersona>.from(nextPersonas);
      var idx = list.indexWhere((p) => p.id == nextActivePersonaId);
      if (idx < 0) idx = 0;
      list[idx] = list[idx].copyWith(name: userName);
      nextPersonas = list;
      nextActivePersonaId = list[idx].id;
    }

    final resolvedUserName = userName ??
        (nextPersonas.isNotEmpty
            ? nextPersonas
                .firstWhere(
                  (p) => p.id == nextActivePersonaId,
                  orElse: () => nextPersonas.first,
                )
                .name
            : this.userName);

    return AppSettings(
      apiProfiles: nextProfiles,
      activeProfileId: nextActiveId,
      maxTokens: maxTokens ?? this.maxTokens,
      maxContext: maxContext ?? this.maxContext,
      temperature: temperature ?? this.temperature,
      topP: topP ?? this.topP,
      userName: resolvedUserName,
      personas: nextPersonas,
      activePersonaId: nextActivePersonaId,
      quickReplies: quickReplies ?? this.quickReplies,
      showQuickReplies: showQuickReplies ?? this.showQuickReplies,
      chatScrollMode: chatScrollMode ?? this.chatScrollMode,
      enableHaptics: enableHaptics ?? this.enableHaptics,
      useHfMirror: useHfMirror ?? this.useHfMirror,
      collapseThinkingByDefault:
          collapseThinkingByDefault ?? this.collapseThinkingByDefault,
      enableStreaming: enableStreaming ?? this.enableStreaming,
      enableLatexPanels: enableLatexPanels ?? this.enableLatexPanels,
      showUsageBar: showUsageBar ?? this.showUsageBar,
      enableBackgroundAnimation:
          enableBackgroundAnimation ?? this.enableBackgroundAnimation,
      enableBlurEffects: enableBlurEffects ?? this.enableBlurEffects,
      globalWorldNames: globalWorldNames ?? this.globalWorldNames,
      themeId: themeId ?? this.themeId,
      githubRepo: githubRepo ?? this.githubRepo,
      autoCheckUpdate: autoCheckUpdate ?? this.autoCheckUpdate,
      ignoredUpdateTag: ignoredUpdateTag ?? this.ignoredUpdateTag,
      activePreset:
          clearActivePreset ? null : (activePreset ?? this.activePreset),
      regexRules: regexRules ?? this.regexRules,
    );
  }

  Map<String, dynamic> toJson() => {
        'apiProfiles': apiProfiles.map((p) => p.toJson()).toList(),
        'activeProfileId': activeProfileId,
        'maxTokens': maxTokens,
        'maxContext': maxContext,
        'temperature': temperature,
        'topP': topP,
        'userName': effectiveUserName,
        'personas': personas.map((p) => p.toJson()).toList(),
        'activePersonaId': activePersonaId,
        'quickReplies': quickReplies.map((q) => q.toJson()).toList(),
        'showQuickReplies': showQuickReplies,
        'chatScrollMode': chatScrollMode.name,
        'enableHaptics': enableHaptics,
        'useHfMirror': useHfMirror,
        'collapseThinkingByDefault': collapseThinkingByDefault,
        'enableStreaming': enableStreaming,
        'enableLatexPanels': enableLatexPanels,
        'showUsageBar': showUsageBar,
        'enableBackgroundAnimation': enableBackgroundAnimation,
        'enableBlurEffects': enableBlurEffects,
        'globalWorldNames': globalWorldNames,
        'themeId': themeId,
        'githubRepo': githubRepo,
        'autoCheckUpdate': autoCheckUpdate,
        'ignoredUpdateTag': ignoredUpdateTag,
        'activePreset': activePreset?.toJson(),
        'regexRules': regexRules.map((r) => r.toJson()).toList(),
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final globals = json['globalWorldNames'];

    List<ApiProfile> profiles;
    String activeId;
    final rawProfiles = json['apiProfiles'];
    if (rawProfiles is List && rawProfiles.isNotEmpty) {
      profiles = rawProfiles
          .whereType<Map<String, dynamic>>()
          .map(ApiProfile.fromJson)
          .toList();
      activeId = (json['activeProfileId'] ?? profiles.first.id).toString();
    } else {
      final migrated = ApiProfile(
        id: 'default_migrated',
        name: '默认配置',
        baseUrl:
            json['apiBaseUrl'] as String? ?? 'https://api.deepseek.com/v1',
        apiKey: json['apiKey'] as String? ?? '',
        model: json['model'] as String? ?? 'deepseek-chat',
      );
      profiles = [migrated];
      activeId = migrated.id;
    }

    final legacyUserName = (json['userName'] as String?)?.trim();
    List<UserPersona> personas;
    String activePersonaId;
    final rawPersonas = json['personas'];
    if (rawPersonas is List && rawPersonas.isNotEmpty) {
      personas = rawPersonas
          .whereType<Map<String, dynamic>>()
          .map(UserPersona.fromJson)
          .toList();
      activePersonaId =
          (json['activePersonaId'] ?? personas.first.id).toString();
    } else {
      final initial = UserPersona(
        id: 'default_persona',
        name: (legacyUserName == null || legacyUserName.isEmpty)
            ? '玩家'
            : legacyUserName,
      );
      personas = [initial];
      activePersonaId = initial.id;
    }

    List<QuickReplyItem> quickReplies;
    final rawQr = json['quickReplies'];
    if (rawQr is List) {
      quickReplies = rawQr
          .whereType<Map<String, dynamic>>()
          .map(QuickReplyItem.fromJson)
          .toList();
    } else {
      quickReplies = defaultQuickReplies;
    }

    final rawPreset = json['activePreset'];
    final preset = rawPreset is Map<String, dynamic>
        ? PromptPreset.fromLocalJson(rawPreset)
        : null;

    final rawRules = json['regexRules'];
    final rules = rawRules is List
        ? rawRules
            .whereType<Map<String, dynamic>>()
            .map(RegexRule.fromJson)
            .toList()
        : const <RegexRule>[];

    return AppSettings(
      apiProfiles: profiles,
      activeProfileId: activeId,
      maxTokens: (json['maxTokens'] as num?)?.toInt() ?? 4096,
      maxContext: (json['maxContext'] as num?)?.toInt() ?? 32768,
      temperature: (json['temperature'] as num?)?.toDouble() ?? 1.0,
      topP: (json['topP'] as num?)?.toDouble() ?? 1.0,
      userName: legacyUserName ?? personas.first.name,
      personas: personas,
      activePersonaId: activePersonaId,
      quickReplies: quickReplies,
      showQuickReplies: json['showQuickReplies'] as bool? ?? true,
      chatScrollMode:
          ChatScrollMode.fromString(json['chatScrollMode'] as String?),
      enableHaptics: json['enableHaptics'] as bool? ?? true,
      useHfMirror: json['useHfMirror'] as bool? ?? true,
      collapseThinkingByDefault:
          json['collapseThinkingByDefault'] as bool? ?? true,
      enableStreaming: json['enableStreaming'] as bool? ?? true,
      enableLatexPanels: json['enableLatexPanels'] as bool? ?? true,
      showUsageBar: json['showUsageBar'] as bool? ?? true,
      enableBackgroundAnimation:
          json['enableBackgroundAnimation'] as bool? ?? false,
      enableBlurEffects: json['enableBlurEffects'] as bool? ?? true,
      globalWorldNames:
          globals is List ? globals.whereType<String>().toList() : const [],
      themeId: json['themeId'] as String? ?? 'crimson_gold',
      githubRepo:
          json['githubRepo'] as String? ?? 'tao1801050815-debug/st-pocket',
      autoCheckUpdate: json['autoCheckUpdate'] as bool? ?? true,
      ignoredUpdateTag: json['ignoredUpdateTag'] as String? ?? '',
      activePreset: preset,
      regexRules: rules,
    );
  }
}
