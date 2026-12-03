import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/api_profile.dart';
import '../models/usage_stats.dart';

/// 多平台 API 剩余余额查询服务（支持 DeepSeek、OpenRouter、硅基流动、One-API/New-API 中转，以及本地手动预算回退）
class BalanceService {
  static Map<String, String> _authHeaders(String apiKey) => {
        'Authorization': 'Bearer ${apiKey.trim()}',
        'Accept': 'application/json',
      };

  static String _currencySymbol(String raw) {
    switch (raw.trim().toUpperCase()) {
      case 'CNY':
      case 'RMB':
      case '¥':
        return '¥';
      case 'USD':
      case '\$':
        return '\$';
      case 'EUR':
      case '€':
        return '€';
      default:
        return raw.isEmpty ? '\$' : raw;
    }
  }

  static ApiBalanceInfo buildManualBudgetBalance({
    required ApiProfile profile,
    required ProfileUsageStats stats,
  }) {
    final price = ModelPricingCatalog.resolve(profile);
    final budget = profile.manualBudget!;
    final remaining = budget - stats.totalCost;
    return ApiBalanceInfo(
      balance: remaining,
      currency: price.currency,
      providerLabel: '手动预算',
      message:
          '初始预算 ${ModelPricingCatalog.formatMoney(budget, price.currency)}，已累计扣减 ${ModelPricingCatalog.formatMoney(stats.totalCost, price.currency)}',
      supported: true,
      isManualBudget: true,
      fetchedAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  static Future<ApiBalanceInfo> fetchBalance({
    required ApiProfile profile,
    required ProfileUsageStats stats,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final base = profile.baseUrl.trim();
    final key = profile.apiKey.trim();
    final lower = base.toLowerCase();

    if (base.isEmpty || key.isEmpty) {
      if (profile.manualBudget != null) {
        return buildManualBudgetBalance(profile: profile, stats: stats);
      }
      return ApiBalanceInfo(
        providerLabel: '未配置 Key',
        message: '请先在设置中填写 API 地址与 API Key',
        supported: false,
        fetchedAt: now,
      );
    }

    // 1. DeepSeek 官方
    if (lower.contains('api.deepseek.com')) {
      return _queryDeepSeek(key, now);
    }

    // 2. OpenRouter 官方
    if (lower.contains('openrouter.ai')) {
      return _queryOpenRouter(key, now);
    }

    // 3. 硅基流动 SiliconFlow
    if (lower.contains('siliconflow.cn')) {
      return _querySiliconFlow(key, now);
    }

    // 4. Gemini AI Studio 官方（无 Key 直查余额接口）
    if (lower.contains('generativelanguage.googleapis.com')) {
      if (profile.manualBudget != null) {
        return buildManualBudgetBalance(profile: profile, stats: stats);
      }
      return ApiBalanceInfo(
        currency: '\$',
        providerLabel: 'Gemini 官方',
        message: 'Gemini 官方暂不支持用 Key 直查余额；可点「计费与预算」填入每月 \$10 赠金或预算自动扣减',
        supported: false,
        fetchedAt: now,
      );
    }

    // 5. OpenAI 官方（已废弃 Key 查账单接口）
    if (lower.contains('api.openai.com')) {
      if (profile.manualBudget != null) {
        return buildManualBudgetBalance(profile: profile, stats: stats);
      }
      return ApiBalanceInfo(
        currency: '\$',
        providerLabel: 'OpenAI 官方',
        message: 'OpenAI 官方已关闭 API Key 查余额接口；可点「计费与预算」填入预算自动扣减',
        supported: false,
        fetchedAt: now,
      );
    }

    // 6. 通用 One-API / New-API / 中转站（尝试 OpenAI billing 接口）
    final relayResult = await _queryRelayBilling(base, key, now);
    if (relayResult != null) return relayResult;

    if (profile.manualBudget != null) {
      return buildManualBudgetBalance(profile: profile, stats: stats);
    }
    return ApiBalanceInfo(
      currency: ModelPricingCatalog.resolve(profile).currency,
      providerLabel: '自定义接口',
      message: '该中转接口未开放标准余额查询；可点「计费与预算」填入当前余额自动扣减',
      supported: false,
      fetchedAt: now,
    );
  }

  static Future<ApiBalanceInfo> _queryDeepSeek(String key, int now) async {
    final resp = await http
        .get(
          Uri.parse('https://api.deepseek.com/user/balance'),
          headers: _authHeaders(key),
        )
        .timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) {
      throw Exception('DeepSeek 余额查询失败（HTTP ${resp.statusCode}）');
    }
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final infos = data['balance_infos'];
    if (infos is List && infos.isNotEmpty && infos.first is Map) {
      final first = infos.first as Map;
      final total =
          double.tryParse((first['total_balance'] ?? '0').toString()) ?? 0.0;
      final cur = _currencySymbol((first['currency'] ?? 'CNY').toString());
      final granted = (first['granted_balance'] ?? '').toString();
      final topped = (first['topped_up_balance'] ?? '').toString();
      final detail = granted.isNotEmpty && topped.isNotEmpty
          ? '赠金 $cur$granted · 充值 $cur$topped'
          : 'DeepSeek 官方实时余额';
      return ApiBalanceInfo(
        balance: total,
        currency: cur,
        providerLabel: 'DeepSeek 官方',
        message: detail,
        supported: true,
        fetchedAt: now,
      );
    }
    throw Exception('DeepSeek 返回的余额格式无法解析');
  }

  static Future<ApiBalanceInfo> _queryOpenRouter(String key, int now) async {
    // 优先查账户 credits
    try {
      final resp = await http
          .get(
            Uri.parse('https://openrouter.ai/api/v1/credits'),
            headers: _authHeaders(key),
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        final data = decoded is Map ? (decoded['data'] ?? decoded) : null;
        if (data is Map && data['total_credits'] != null) {
          final total = (data['total_credits'] as num).toDouble();
          final used = (data['total_usage'] as num?)?.toDouble() ?? 0.0;
          final rem = total - used;
          return ApiBalanceInfo(
            balance: rem,
            currency: '\$',
            providerLabel: 'OpenRouter',
            message:
                '总额度 \$${total.toStringAsFixed(2)} · 已用 \$${used.toStringAsFixed(4)}',
            supported: true,
            fetchedAt: now,
          );
        }
      }
    } catch (_) {}

    // 回退查单个 Key 的 limit_remaining
    final resp = await http
        .get(
          Uri.parse('https://openrouter.ai/api/v1/key'),
          headers: _authHeaders(key),
        )
        .timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) {
      throw Exception('OpenRouter 余额查询失败（HTTP ${resp.statusCode}）');
    }
    final decoded = jsonDecode(resp.body);
    final data = decoded is Map ? (decoded['data'] ?? decoded) : null;
    if (data is Map) {
      final rem = (data['limit_remaining'] as num?)?.toDouble();
      final usage = (data['usage'] as num?)?.toDouble() ?? 0.0;
      if (rem != null) {
        return ApiBalanceInfo(
          balance: rem,
          currency: '\$',
          providerLabel: 'OpenRouter Key',
          message: 'Key 已用 \$${usage.toStringAsFixed(4)}',
          supported: true,
          fetchedAt: now,
        );
      }
      return ApiBalanceInfo(
        balance: null,
        currency: '\$',
        providerLabel: 'OpenRouter Key',
        message: 'Key 未设额度上限（已用 \$${usage.toStringAsFixed(4)}）',
        supported: true,
        fetchedAt: now,
      );
    }
    throw Exception('OpenRouter 返回格式无法解析');
  }

  static Future<ApiBalanceInfo> _querySiliconFlow(String key, int now) async {
    final resp = await http
        .get(
          Uri.parse('https://api.siliconflow.cn/v1/user/info'),
          headers: _authHeaders(key),
        )
        .timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) {
      throw Exception('硅基流动余额查询失败（HTTP ${resp.statusCode}）');
    }
    final decoded = jsonDecode(resp.body);
    final data = decoded is Map ? decoded['data'] : null;
    if (data is Map) {
      final totalStr =
          (data['totalBalance'] ?? data['balance'] ?? '0').toString();
      final total = double.tryParse(totalStr) ?? 0.0;
      final charge = (data['chargeBalance'] ?? '').toString();
      final free = (data['balance'] ?? '').toString();
      return ApiBalanceInfo(
        balance: total,
        currency: '¥',
        providerLabel: '硅基流动',
        message: charge.isNotEmpty ? '赠金 ¥$free · 充值 ¥$charge' : '硅基流动实时余额',
        supported: true,
        fetchedAt: now,
      );
    }
    throw Exception('硅基流动返回格式无法解析');
  }

  static Future<ApiBalanceInfo?> _queryRelayBilling(
    String baseUrl,
    String key,
    int now,
  ) async {
    try {
      final uri = Uri.parse(baseUrl);
      final origin = uri.hasPort
          ? '${uri.scheme}://${uri.host}:${uri.port}'
          : '${uri.scheme}://${uri.host}';
      final headers = _authHeaders(key);

      final subResp = await http
          .get(
            Uri.parse('$origin/v1/dashboard/billing/subscription'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 10));
      if (subResp.statusCode != 200) return null;

      final subData = jsonDecode(subResp.body);
      if (subData is! Map) return null;

      final hardLimit = (subData['hard_limit_usd'] as num?)?.toDouble() ??
          (subData['system_hard_limit_usd'] as num?)?.toDouble();
      if (hardLimit == null) return null;

      double usedUsd = 0.0;
      try {
        final nowDt = DateTime.now();
        final start = nowDt.subtract(const Duration(days: 90));
        String fmt(DateTime d) =>
            '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
        final usageResp = await http
            .get(
              Uri.parse(
                '$origin/v1/dashboard/billing/usage?start_date=${fmt(start)}&end_date=${fmt(nowDt.add(const Duration(days: 1)))}',
              ),
              headers: headers,
            )
            .timeout(const Duration(seconds: 10));
        if (usageResp.statusCode == 200) {
          final uData = jsonDecode(usageResp.body);
          if (uData is Map && uData['total_usage'] is num) {
            usedUsd = (uData['total_usage'] as num).toDouble() / 100.0;
          }
        }
      } catch (_) {}

      final remaining = hardLimit - usedUsd;
      return ApiBalanceInfo(
        balance: remaining,
        currency: '\$',
        providerLabel: '中转站余额',
        message:
            '总额度 \$${hardLimit.toStringAsFixed(2)} · 已用 \$${usedUsd.toStringAsFixed(3)}',
        supported: true,
        fetchedAt: now,
      );
    } catch (_) {
      return null;
    }
  }
}
