import 'dart:math';
import 'api_profile.dart';

class ModelPrice {
  final double inputPerMillion;
  final double cachedInputPerMillion;
  final double outputPerMillion;
  final String currency;
  final String label;

  const ModelPrice({
    required this.inputPerMillion,
    required this.cachedInputPerMillion,
    required this.outputPerMillion,
    required this.currency,
    required this.label,
  });

  double calculateCost(
    int promptTokens,
    int completionTokens, {
    int cachedPromptTokens = 0,
  }) {
    final safeCached = cachedPromptTokens.clamp(0, promptTokens);
    final missPrompt = promptTokens - safeCached;
    return (missPrompt / 1000000.0) * inputPerMillion +
        (safeCached / 1000000.0) * cachedInputPerMillion +
        (completionTokens / 1000000.0) * outputPerMillion;
  }

  double calculateCacheSavings(int promptTokens, int cachedPromptTokens) {
    final safeCached = cachedPromptTokens.clamp(0, promptTokens);
    if (safeCached <= 0) return 0.0;
    final diff = inputPerMillion - cachedInputPerMillion;
    if (diff <= 0) return 0.0;
    return (safeCached / 1000000.0) * diff;
  }
}

class ModelPricingCatalog {
  /// 根据当前配置档与模型 ID 解析输入/缓存命中/输出单价（本地模型免费，优先使用用户自定义单价）。
  static ModelPrice resolve(ApiProfile profile) {
    if (profile.isLocal) {
      return const ModelPrice(
        inputPerMillion: 0.0,
        cachedInputPerMillion: 0.0,
        outputPerMillion: 0.0,
        currency: '¥',
        label: '本地离线免费',
      );
    }

    final lowerModel = profile.model.trim().toLowerCase();
    final lowerUrl = profile.baseUrl.trim().toLowerCase();

    final auto = _matchBuiltIn(lowerModel, lowerUrl);
    final customIn = profile.inputPricePerMillion;
    final customCached = profile.cachedInputPricePerMillion;
    final customOut = profile.outputPricePerMillion;
    final customCur = profile.currencySymbol?.trim();

    if (customIn != null || customCached != null || customOut != null) {
      final resolvedIn = customIn ?? auto.inputPerMillion;
      return ModelPrice(
        inputPerMillion: resolvedIn,
        cachedInputPerMillion:
            customCached ?? (customIn != null ? resolvedIn * 0.25 : auto.cachedInputPerMillion),
        outputPerMillion: customOut ?? auto.outputPerMillion,
        currency: (customCur != null && customCur.isNotEmpty)
            ? customCur
            : auto.currency,
        label: '自定义单价',
      );
    }

    if (customCur != null && customCur.isNotEmpty) {
      return ModelPrice(
        inputPerMillion: auto.inputPerMillion,
        cachedInputPerMillion: auto.cachedInputPerMillion,
        outputPerMillion: auto.outputPerMillion,
        currency: customCur,
        label: auto.label,
      );
    }
    return auto;
  }

  static ModelPrice _matchBuiltIn(String model, String baseUrl) {
    final isCnyProvider = baseUrl.contains('deepseek.com') ||
        baseUrl.contains('siliconflow.cn') ||
        baseUrl.contains('dashscope.aliyuncs.com') ||
        baseUrl.contains('bigmodel.cn') ||
        baseUrl.contains('moonshot.cn');

    if (model.contains('deepseek-reasoner') || model.contains('deepseek-r1')) {
      return isCnyProvider
          ? const ModelPrice(
              inputPerMillion: 4.0,
              cachedInputPerMillion: 1.0,
              outputPerMillion: 16.0,
              currency: '¥',
              label: 'DeepSeek R1 参考价',
            )
          : const ModelPrice(
              inputPerMillion: 0.55,
              cachedInputPerMillion: 0.14,
              outputPerMillion: 2.19,
              currency: '\$',
              label: 'DeepSeek R1 参考价',
            );
    }
    if (model.contains('deepseek')) {
      return isCnyProvider
          ? const ModelPrice(
              inputPerMillion: 2.0,
              cachedInputPerMillion: 0.2,
              outputPerMillion: 8.0,
              currency: '¥',
              label: 'DeepSeek V3/Chat 参考价',
            )
          : const ModelPrice(
              inputPerMillion: 0.27,
              cachedInputPerMillion: 0.07,
              outputPerMillion: 1.10,
              currency: '\$',
              label: 'DeepSeek V3/Chat 参考价',
            );
    }
    if (model.contains('gemini-2.5-pro') || model.contains('gemini-1.5-pro')) {
      return const ModelPrice(
        inputPerMillion: 1.25,
        cachedInputPerMillion: 0.3125,
        outputPerMillion: 10.0,
        currency: '\$',
        label: 'Gemini Pro 参考价',
      );
    }
    if (model.contains('gemini-2.5-flash-lite') ||
        model.contains('gemini-2.0-flash-lite')) {
      return const ModelPrice(
        inputPerMillion: 0.10,
        cachedInputPerMillion: 0.025,
        outputPerMillion: 0.40,
        currency: '\$',
        label: 'Gemini Flash Lite 参考价',
      );
    }
    if (model.contains('gemini-2.5-flash')) {
      return const ModelPrice(
        inputPerMillion: 0.30,
        cachedInputPerMillion: 0.075,
        outputPerMillion: 2.50,
        currency: '\$',
        label: 'Gemini 2.5 Flash 参考价',
      );
    }
    if (model.contains('gemini')) {
      return const ModelPrice(
        inputPerMillion: 0.10,
        cachedInputPerMillion: 0.025,
        outputPerMillion: 0.40,
        currency: '\$',
        label: 'Gemini Flash 参考价',
      );
    }
    if (model.contains('gpt-4o-mini') || model.contains('gpt-4.1-mini')) {
      return const ModelPrice(
        inputPerMillion: 0.15,
        cachedInputPerMillion: 0.075,
        outputPerMillion: 0.60,
        currency: '\$',
        label: 'GPT-4o mini 参考价',
      );
    }
    if (model.contains('gpt-4o') || model.contains('gpt-4.1')) {
      return const ModelPrice(
        inputPerMillion: 2.50,
        cachedInputPerMillion: 1.25,
        outputPerMillion: 10.0,
        currency: '\$',
        label: 'GPT-4o 参考价',
      );
    }
    if (model.contains('claude') && model.contains('haiku')) {
      return const ModelPrice(
        inputPerMillion: 0.80,
        cachedInputPerMillion: 0.08,
        outputPerMillion: 4.0,
        currency: '\$',
        label: 'Claude Haiku 参考价',
      );
    }
    if (model.contains('claude') && model.contains('opus')) {
      return const ModelPrice(
        inputPerMillion: 15.0,
        cachedInputPerMillion: 1.50,
        outputPerMillion: 75.0,
        currency: '\$',
        label: 'Claude Opus 参考价',
      );
    }
    if (model.contains('claude')) {
      return const ModelPrice(
        inputPerMillion: 3.0,
        cachedInputPerMillion: 0.30,
        outputPerMillion: 15.0,
        currency: '\$',
        label: 'Claude Sonnet 参考价',
      );
    }

    return isCnyProvider
        ? const ModelPrice(
            inputPerMillion: 2.0,
            cachedInputPerMillion: 0.4,
            outputPerMillion: 8.0,
            currency: '¥',
            label: '默认估算单价',
          )
        : const ModelPrice(
            inputPerMillion: 1.0,
            cachedInputPerMillion: 0.25,
            outputPerMillion: 3.0,
            currency: '\$',
            label: '默认估算单价',
          );
  }

  /// 中英混排本地 Token 估算（当服务端未返回 usage 时兜底）。
  static int estimateTokens(String text) {
    if (text.isEmpty) return 0;
    var cjk = 0;
    var other = 0;
    for (final rune in text.runes) {
      if ((rune >= 0x4E00 && rune <= 0x9FFF) ||
          (rune >= 0x3000 && rune <= 0x303F) ||
          (rune >= 0xFF00 && rune <= 0xFFEF)) {
        cjk++;
      } else {
        other++;
      }
    }
    return max(1, (cjk * 0.72 + other * 0.28).ceil());
  }

  static int estimateMessagesTokens(List<Map<String, String>> messages) {
    var sum = 0;
    for (final m in messages) {
      sum += 4;
      sum += estimateTokens(m['content'] ?? '');
    }
    return sum;
  }

  static String formatTokens(int tokens) {
    if (tokens >= 1000000) {
      return '${(tokens / 1000000).toStringAsFixed(2)}M';
    }
    if (tokens >= 10000) {
      return '${(tokens / 1000).toStringAsFixed(1)}k';
    }
    if (tokens >= 1000) {
      return '${(tokens / 1000).toStringAsFixed(2)}k';
    }
    return '$tokens';
  }

  static String formatMoney(double amount, String currency) {
    final abs = amount.abs();
    final sign = amount < 0 ? '-' : '';
    if (abs == 0) return '${currency}0.00';
    if (abs < 0.0001) return '$sign$currency${abs.toStringAsFixed(6)}';
    if (abs < 0.01) return '$sign$currency${abs.toStringAsFixed(4)}';
    if (abs < 1) return '$sign$currency${abs.toStringAsFixed(3)}';
    return '$sign$currency${abs.toStringAsFixed(2)}';
  }
}

class TokenUsage {
  final int promptTokens;
  final int cachedPromptTokens;
  final int completionTokens;
  final int totalTokens;
  final double cost;
  final double savedCost;
  final String currency;
  final bool isEstimated;
  final double? tokensPerSecond;

  const TokenUsage({
    required this.promptTokens,
    this.cachedPromptTokens = 0,
    required this.completionTokens,
    required this.totalTokens,
    required this.cost,
    this.savedCost = 0.0,
    required this.currency,
    this.isEstimated = false,
    this.tokensPerSecond,
  });

  int get uncachedPromptTokens =>
      max(0, promptTokens - cachedPromptTokens.clamp(0, promptTokens));

  double get cacheHitRate =>
      promptTokens <= 0 ? 0.0 : (cachedPromptTokens / promptTokens).clamp(0.0, 1.0);

  Map<String, dynamic> toJson() => {
        'prompt_tokens': promptTokens,
        if (cachedPromptTokens > 0) 'cached_prompt_tokens': cachedPromptTokens,
        'completion_tokens': completionTokens,
        'total_tokens': totalTokens,
        'cost': cost,
        if (savedCost > 0) 'saved_cost': savedCost,
        'currency': currency,
        'estimated': isEstimated,
        if (tokensPerSecond != null) 'tps': tokensPerSecond,
      };

  factory TokenUsage.fromJson(Map<String, dynamic> json) {
    final prompt = (json['prompt_tokens'] as num?)?.toInt() ?? 0;
    final cached = (json['cached_prompt_tokens'] as num?)?.toInt() ?? 0;
    final completion = (json['completion_tokens'] as num?)?.toInt() ?? 0;
    final total =
        (json['total_tokens'] as num?)?.toInt() ?? (prompt + completion);
    return TokenUsage(
      promptTokens: prompt,
      cachedPromptTokens: cached,
      completionTokens: completion,
      totalTokens: total,
      cost: (json['cost'] as num?)?.toDouble() ?? 0.0,
      savedCost: (json['saved_cost'] as num?)?.toDouble() ?? 0.0,
      currency: (json['currency'] ?? '\$').toString(),
      isEstimated: json['estimated'] == true,
      tokensPerSecond: (json['tps'] as num?)?.toDouble(),
    );
  }
}

class ProfileUsageStats {
  final String profileId;
  final int totalPromptTokens;
  final int totalCachedPromptTokens;
  final int totalCompletionTokens;
  final double totalCost;
  final double totalSavedCost;
  final String currency;
  final int requestCount;
  final int updatedAt;

  const ProfileUsageStats({
    required this.profileId,
    this.totalPromptTokens = 0,
    this.totalCachedPromptTokens = 0,
    this.totalCompletionTokens = 0,
    this.totalCost = 0.0,
    this.totalSavedCost = 0.0,
    this.currency = '\$',
    this.requestCount = 0,
    this.updatedAt = 0,
  });

  int get totalTokens => totalPromptTokens + totalCompletionTokens;

  ProfileUsageStats add(TokenUsage usage) {
    return ProfileUsageStats(
      profileId: profileId,
      totalPromptTokens: totalPromptTokens + usage.promptTokens,
      totalCachedPromptTokens:
          totalCachedPromptTokens + usage.cachedPromptTokens,
      totalCompletionTokens: totalCompletionTokens + usage.completionTokens,
      totalCost: totalCost + usage.cost,
      totalSavedCost: totalSavedCost + usage.savedCost,
      currency: usage.currency,
      requestCount: requestCount + 1,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  Map<String, dynamic> toJson() => {
        'profileId': profileId,
        'totalPromptTokens': totalPromptTokens,
        'totalCachedPromptTokens': totalCachedPromptTokens,
        'totalCompletionTokens': totalCompletionTokens,
        'totalCost': totalCost,
        'totalSavedCost': totalSavedCost,
        'currency': currency,
        'requestCount': requestCount,
        'updatedAt': updatedAt,
      };

  factory ProfileUsageStats.fromJson(Map<String, dynamic> json) {
    return ProfileUsageStats(
      profileId: (json['profileId'] ?? '').toString(),
      totalPromptTokens: (json['totalPromptTokens'] as num?)?.toInt() ?? 0,
      totalCachedPromptTokens:
          (json['totalCachedPromptTokens'] as num?)?.toInt() ?? 0,
      totalCompletionTokens:
          (json['totalCompletionTokens'] as num?)?.toInt() ?? 0,
      totalCost: (json['totalCost'] as num?)?.toDouble() ?? 0.0,
      totalSavedCost: (json['totalSavedCost'] as num?)?.toDouble() ?? 0.0,
      currency: (json['currency'] ?? '\$').toString(),
      requestCount: (json['requestCount'] as num?)?.toInt() ?? 0,
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

class ApiBalanceInfo {
  final double? balance;
  final String currency;
  final String providerLabel;
  final String message;
  final bool supported;
  final bool isManualBudget;
  final int fetchedAt;

  const ApiBalanceInfo({
    this.balance,
    this.currency = '\$',
    required this.providerLabel,
    required this.message,
    this.supported = true,
    this.isManualBudget = false,
    this.fetchedAt = 0,
  });

  String get shortDisplay {
    if (balance == null) return supported ? '未查询' : '手动预算';
    final prefix = isManualBudget ? '预算余 ' : '余 ';
    return '$prefix${ModelPricingCatalog.formatMoney(balance!, currency)}';
  }
}
