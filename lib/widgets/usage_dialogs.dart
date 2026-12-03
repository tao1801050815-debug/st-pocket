import 'package:material_ui/material_ui.dart';
import '../models/usage_stats.dart';
import '../state/app_state.dart';
import 'liquid_glass.dart';

/// 配置当前 API 配置档的自定义单价、货币符号与手动预算（适用于无官方查余额接口的服务商，如 Gemini 赠金）。
Future<void> showPricingBudgetDialog(
  BuildContext context,
  AppState appState,
) async {
  final profile = appState.settings.activeProfile;
  final autoPrice = ModelPricingCatalog.resolve(
    profile.copyWith(
      clearInputPrice: true,
      clearOutputPrice: true,
      clearCurrencySymbol: true,
    ),
  );

  final inCtrl = TextEditingController(
    text: profile.inputPricePerMillion?.toString() ?? '',
  );
  final outCtrl = TextEditingController(
    text: profile.outputPricePerMillion?.toString() ?? '',
  );
  final budgetCtrl = TextEditingController(
    text: profile.manualBudget?.toString() ?? '',
  );
  var selectedCurrency = profile.currencySymbol ?? '';

  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: Text('计费与预算 · ${profile.name}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '当前模型默认参考价（${autoPrice.label}）：\n'
                '输入 ${autoPrice.currency}${autoPrice.inputPerMillion}/1M · 输出 ${autoPrice.currency}${autoPrice.outputPerMillion}/1M',
                style: const TextStyle(fontSize: 12, height: 1.45),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: inCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: '输入单价 (/1M)',
                        hintText: '留空自动',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: outCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: '输出单价 (/1M)',
                        hintText: '留空自动',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('货币：', style: TextStyle(fontSize: 12.5)),
                  ChoiceChip(
                    label: Text('自动 (${autoPrice.currency})'),
                    selected: selectedCurrency.isEmpty,
                    onSelected: (_) => setLocal(() => selectedCurrency = ''),
                  ),
                  ChoiceChip(
                    label: const Text('¥ 人民币'),
                    selected: selectedCurrency == '¥',
                    onSelected: (_) => setLocal(() => selectedCurrency = '¥'),
                  ),
                  ChoiceChip(
                    label: const Text('\$ 美元'),
                    selected: selectedCurrency == '\$',
                    onSelected: (_) => setLocal(() => selectedCurrency = '\$'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: budgetCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: '手动余额 / 赠金预算（可选）',
                  hintText: '例如填入 10 表示 \$10 赠金，每轮自动扣减',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '提示：Gemini AI Studio / OpenAI 官方不支持用 Key 直查余额，填入预算后即可自动按消耗扣减剩余额度。',
                style: TextStyle(fontSize: 11.5, height: 1.4),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('保存'),
          ),
        ],
      ),
    ),
  );

  if (saved == true) {
    final parsedIn = double.tryParse(inCtrl.text.trim());
    final parsedOut = double.tryParse(outCtrl.text.trim());
    final parsedBudget = double.tryParse(budgetCtrl.text.trim());

    final updatedProfile = profile.copyWith(
      inputPricePerMillion: parsedIn,
      clearInputPrice: parsedIn == null,
      outputPricePerMillion: parsedOut,
      clearOutputPrice: parsedOut == null,
      currencySymbol: selectedCurrency.isEmpty ? null : selectedCurrency,
      clearCurrencySymbol: selectedCurrency.isEmpty,
      manualBudget: parsedBudget,
      clearManualBudget: parsedBudget == null,
    );
    await appState.updateSettings(
      appState.settings.updateActiveProfile(updatedProfile),
    );
  }

  inCtrl.dispose();
  outCtrl.dispose();
  budgetCtrl.dispose();
}

/// 聊天页顶部用量胶囊点击后的「Token 消耗与 API 余额详情」底部弹窗。
Future<void> showUsageDetailSheet(
  BuildContext context, {
  required AppState appState,
  required TokenUsage? lastTurnUsage,
  required int sessionPromptTokens,
  required int sessionCompletionTokens,
  required double sessionCost,
  required String sessionCurrency,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return ListenableBuilder(
        listenable: appState,
        builder: (ctx, _) {
          final magic = appState.magicTheme;
          final profile = appState.settings.activeProfile;
          final price = ModelPricingCatalog.resolve(profile);
          final stats = appState.currentProfileUsage;
          final balance = appState.currentProfileBalance;
          final refreshing = appState.refreshingBalance;
          final sessionTotal = sessionPromptTokens + sessionCompletionTokens;

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: LiquidGlass(
                theme: magic,
                borderRadius: BorderRadius.circular(24),
                blur: 24,
                opacity: magic.isLight ? 0.88 : 0.78,
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 38,
                          height: 4,
                          decoration: BoxDecoration(
                            color: magic.glassBorder.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Icon(
                            Icons.account_balance_wallet_rounded,
                            color: magic.accentGold,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '消耗与余额 · ${profile.name}',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: magic.textPrimary,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () =>
                                showPricingBudgetDialog(ctx, appState),
                            icon: Icon(
                              Icons.tune_rounded,
                              size: 16,
                              color: magic.accentGold,
                            ),
                            label: Text(
                              '单价/预算',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: magic.accentGold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // API 剩余余额卡片
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          color: magic.accentGold.withValues(
                            alpha: magic.isLight ? 0.14 : 0.12,
                          ),
                          border: Border.all(
                            color: magic.accentGold.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    balance == null
                                        ? 'API 剩余余额（点击右侧刷新）'
                                        : '${balance.providerLabel} · ${balance.isManualBudget ? "预算剩余" : "剩余余额"}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: magic.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    balance?.balance != null
                                        ? ModelPricingCatalog.formatMoney(
                                            balance!.balance!,
                                            balance.currency,
                                          )
                                        : (balance == null ? '--' : '未开通直查'),
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: magic.accentGold,
                                    ),
                                  ),
                                  if (balance != null &&
                                      balance.message.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      balance.message,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        height: 1.35,
                                        color: magic.textSecondary,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonalIcon(
                              onPressed: refreshing
                                  ? null
                                  : () async {
                                      try {
                                        await appState.refreshCurrentBalance();
                                      } catch (e) {
                                        if (ctx.mounted) {
                                          ScaffoldMessenger.of(ctx)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text('查询余额失败：$e'),
                                            ),
                                          );
                                        }
                                      }
                                    },
                              icon: refreshing
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.refresh_rounded, size: 16),
                              label: const Text('刷新'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      // 三栏数据概览
                      Row(
                        children: [
                          Expanded(
                            child: _metricCard(
                              magic,
                              title: lastTurnUsage?.isEstimated == true
                                  ? '本轮回复 (≈估算)'
                                  : '本轮回复',
                              value: lastTurnUsage == null
                                  ? '0 tok'
                                  : '${ModelPricingCatalog.formatTokens(lastTurnUsage.totalTokens)} tok',
                              sub: lastTurnUsage == null
                                  ? '发送后显示'
                                  : '${ModelPricingCatalog.formatMoney(lastTurnUsage.cost, lastTurnUsage.currency)}\n入 ${lastTurnUsage.promptTokens} · 出 ${lastTurnUsage.completionTokens}',
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _metricCard(
                              magic,
                              title: '当前会话',
                              value:
                                  '${ModelPricingCatalog.formatTokens(sessionTotal)} tok',
                              sub:
                                  '${ModelPricingCatalog.formatMoney(sessionCost, sessionCurrency)}\n入 $sessionPromptTokens · 出 $sessionCompletionTokens',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _metricCard(
                        magic,
                        title: '配置档累计（${stats.requestCount} 次请求 · ${price.label}）',
                        value:
                            '${ModelPricingCatalog.formatTokens(stats.totalTokens)} tok  ·  ${ModelPricingCatalog.formatMoney(stats.totalCost, stats.currency)}',
                        sub:
                            '累计输入 ${stats.totalPromptTokens} · 累计输出 ${stats.totalCompletionTokens} · 单价 ${price.currency}${price.inputPerMillion}/${price.outputPerMillion} (每1M)',
                        trailing: TextButton(
                          onPressed: () async {
                            await appState.resetCurrentProfileUsage();
                          },
                          child: const Text(
                            '清零',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

Widget _metricCard(
  dynamic magic, {
  required String title,
  required String value,
  required String sub,
  Widget? trailing,
}) {
  return Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      color: magic.glassTint.withValues(alpha: magic.isLight ? 0.35 : 0.08),
      border: Border.all(
        color: magic.glassBorder.withValues(alpha: 0.28),
      ),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(fontSize: 11.5, color: magic.textSecondary),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: magic.textPrimary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                sub,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.35,
                  color: magic.textSecondary,
                ),
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}
