import 'prompt_preset.dart';
import 'regex_rule.dart';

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
  final String baseUrl;
  final String apiKey;
  final String model;
  final double? inputPricePerMillion;
  final double? outputPricePerMillion;
  final String? currencySymbol;
  final double? manualBudget;

  const ApiProfile({
    required this.id,
    required this.name,
    required this.baseUrl,
    this.apiKey = '',
    required this.model,
    this.inputPricePerMillion,
    this.outputPricePerMillion,
    this.currencySymbol,
    this.manualBudget,
  });

  ApiProfile copyWith({
    String? id,
    String? name,
    String? baseUrl,
    String? apiKey,
    String? model,
    double? inputPricePerMillion,
    bool clearInputPrice = false,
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
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      inputPricePerMillion: clearInputPrice
          ? null
          : (inputPricePerMillion ?? this.inputPricePerMillion),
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
        'baseUrl': baseUrl,
        'apiKey': apiKey,
        'model': model,
        if (inputPricePerMillion != null)
          'inputPricePerMillion': inputPricePerMillion,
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
      baseUrl: (json['baseUrl'] ?? 'https://api.deepseek.com/v1').toString(),
      apiKey: (json['apiKey'] ?? '').toString(),
      model: (json['model'] ?? 'deepseek-chat').toString(),
      inputPricePerMillion: (json['inputPricePerMillion'] as num?)?.toDouble(),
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

  final List<ApiProfile> apiProfiles;
  final String activeProfileId;
  final int maxTokens;
  final int maxContext;
  final double temperature;
  final double topP;
  final String userName;
  final bool collapseThinkingByDefault;
  final bool enableStreaming;
  final bool enableLatexPanels;
  final bool showUsageBar;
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
    this.collapseThinkingByDefault = true,
    this.enableStreaming = true,
    this.enableLatexPanels = true,
    this.showUsageBar = true,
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

  bool get isApiReady =>
      normalizedBaseUrl.isNotEmpty && model.trim().isNotEmpty;

  AppSettings updateActiveProfile(ApiProfile updated) {
    final list = apiProfiles.isEmpty ? [defaultProfile] : List<ApiProfile>.from(apiProfiles);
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
    bool? collapseThinkingByDefault,
    bool? enableStreaming,
    bool? enableLatexPanels,
    bool? showUsageBar,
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

    return AppSettings(
      apiProfiles: nextProfiles,
      activeProfileId: nextActiveId,
      maxTokens: maxTokens ?? this.maxTokens,
      maxContext: maxContext ?? this.maxContext,
      temperature: temperature ?? this.temperature,
      topP: topP ?? this.topP,
      userName: userName ?? this.userName,
      collapseThinkingByDefault:
          collapseThinkingByDefault ?? this.collapseThinkingByDefault,
      enableStreaming: enableStreaming ?? this.enableStreaming,
      enableLatexPanels: enableLatexPanels ?? this.enableLatexPanels,
      showUsageBar: showUsageBar ?? this.showUsageBar,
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
        'userName': userName,
        'collapseThinkingByDefault': collapseThinkingByDefault,
        'enableStreaming': enableStreaming,
        'enableLatexPanels': enableLatexPanels,
        'showUsageBar': showUsageBar,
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
      // 平滑迁移 v1.0.0 单组 API 配置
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
      userName: json['userName'] as String? ?? '玩家',
      collapseThinkingByDefault:
          json['collapseThinkingByDefault'] as bool? ?? true,
      enableStreaming: json['enableStreaming'] as bool? ?? true,
      enableLatexPanels: json['enableLatexPanels'] as bool? ?? true,
      showUsageBar: json['showUsageBar'] as bool? ?? true,
      globalWorldNames:
          globals is List ? globals.whereType<String>().toList() : const [],
      themeId: json['themeId'] as String? ?? 'crimson_gold',
      githubRepo: json['githubRepo'] as String? ?? 'tao1801050815-debug/st-pocket',
      autoCheckUpdate: json['autoCheckUpdate'] as bool? ?? true,
      ignoredUpdateTag: json['ignoredUpdateTag'] as String? ?? '',
      activePreset: preset,
      regexRules: rules,
    );
  }
}
