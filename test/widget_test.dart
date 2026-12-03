import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillytavern_mobile/models/api_profile.dart';
import 'package:sillytavern_mobile/models/character.dart';
import 'package:sillytavern_mobile/models/chat_message.dart';
import 'package:sillytavern_mobile/models/prompt_preset.dart';
import 'package:sillytavern_mobile/models/regex_rule.dart';
import 'package:sillytavern_mobile/models/usage_stats.dart';
import 'package:sillytavern_mobile/models/world_info.dart';
import 'package:sillytavern_mobile/services/balance_service.dart';
import 'package:sillytavern_mobile/services/github_updater.dart';
import 'package:sillytavern_mobile/services/local_model_manager.dart';
import 'package:sillytavern_mobile/services/local_repository.dart';
import 'package:sillytavern_mobile/services/png_card_parser.dart';
import 'package:sillytavern_mobile/services/prompt_builder.dart';
import 'package:sillytavern_mobile/services/reasoning_parser.dart';

Uint8List _buildMinimalCardPng(Map<String, dynamic> cardJson) {
  final builder = BytesBuilder();
  builder.add([137, 80, 78, 71, 13, 10, 26, 10]);

  final b64 = base64Encode(utf8.encode(jsonEncode(cardJson)));
  final chunkData = <int>[
    ...latin1.encode('chara'),
    0,
    ...latin1.encode(b64),
  ];
  final lenBytes = ByteData(4)..setUint32(0, chunkData.length, Endian.big);
  builder.add(lenBytes.buffer.asUint8List());
  builder.add(ascii.encode('tEXt'));
  builder.add(chunkData);
  builder.add([0, 0, 0, 0]);

  builder.add([0, 0, 0, 0]);
  builder.add(ascii.encode('IEND'));
  builder.add([0, 0, 0, 0]);
  return builder.toBytes();
}

void main() {
  test('PngCardParser 能解析 SillyTavern PNG tEXt chara 元数据', () {
    final pngBytes = _buildMinimalCardPng({
      'name': '雾见川修仙模拟器',
      'data': {
        'name': '雾见川修仙模拟器',
        'description': '凡人修仙文字冒险',
        'first_mes': '灵气初生，欢迎{{user}}',
      },
    });

    final parsed = PngCardParser.parsePngCard(pngBytes);
    final char = StCharacter.fromJson(parsed);
    expect(char.name, '雾见川修仙模拟器');
    expect(char.description, '凡人修仙文字冒险');
    expect(char.firstMes, '灵气初生，欢迎{{user}}');
  });

  test('ReasoningParser 拆分闭合与流式未闭合 think 标签', () {
    final closed = ReasoningParser.split(
      rawContent: '<think>先算属性</think>\n欢迎踏入修仙界',
    );
    expect(closed.reasoning, '先算属性');
    expect(closed.content, '欢迎踏入修仙界');
    expect(closed.isThinkingOpen, isFalse);

    final streaming = ReasoningParser.split(
      rawContent: '<think>正在推演天机...',
    );
    expect(streaming.reasoning, '正在推演天机...');
    expect(streaming.content, '');
    expect(streaming.isThinkingOpen, isTrue);
  });

  test('PromptBuilder 触发常驻与递归关键词世界书并替换宏', () {
    const char = StCharacter(
      id: 'char_test',
      name: '青莲剑仙',
      description: '{{char}}正在等待{{user}}',
    );
    const entries = [
      WorldInfoEntry(
        uid: 1,
        comment: '世界观常驻',
        content: '灵气复苏时代',
        constant: true,
        order: 10,
      ),
      WorldInfoEntry(
        uid: 2,
        comment: '筑基设定',
        keys: ['筑基'],
        content: '筑基需聚气成液，并与灵根倍率相关',
        order: 20,
      ),
      WorldInfoEntry(
        uid: 4,
        comment: '灵根倍率',
        keys: ['灵根倍率'],
        content: '单灵根修炼速度 2.0 倍',
        order: 25,
      ),
      WorldInfoEntry(
        uid: 3,
        comment: '未命中设定',
        keys: ['魔域'],
        content: '极北魔域',
        order: 30,
      ),
    ];
    final history = [
      const ChatMessage(name: '历飞宇', isUser: true, mes: '我想打听筑基的条件'),
    ];

    final result = PromptBuilder.build(
      character: char,
      history: history,
      worldEntries: entries,
      userName: '历飞宇',
      maxContextTokens: 8192,
    );

    expect(result.triggeredWorldEntryNames, ['世界观常驻', '筑基设定', '灵根倍率']);
    final sys = result.messages.first['content']!;
    expect(sys, contains('青莲剑仙正在等待历飞宇'));
    expect(sys, contains('灵气复苏时代'));
    expect(sys, contains('单灵根修炼速度 2.0 倍'));
    expect(sys, isNot(contains('极北魔域')));
  });

  test('PromptPreset 解析 SillyTavern 预设 JSON 与参数', () {
    final preset = PromptPreset.fromSillyTavernJson('修仙文风.json', {
      'temperature': 0.85,
      'openai_max_tokens': 8192,
      'prompts': [
        {'identifier': 'main', 'content': '保持古典仙侠文风'},
        {'identifier': 'disabled_item', 'content': '不要启用'},
      ],
      'prompt_order': [
        {
          'character_id': 100001,
          'order': [
            {'identifier': 'main', 'enabled': true},
            {'identifier': 'disabled_item', 'enabled': false},
          ],
        }
      ],
    });
    expect(preset.name, '修仙文风');
    expect(preset.temperature, 0.85);
    expect(preset.maxTokens, 8192);
    expect(preset.systemPrompt, contains('保持古典仙侠文风'));
    expect(preset.systemPrompt, isNot(contains('不要启用')));
  });

  test('RegexProcessor 支持 ST 风格正则与捕获组替换', () {
    final rule = RegexRule.fromJson({
      'scriptName': '清洗系统标签',
      'findRegex': r'/<meta>(.*?)<\/meta>/gi',
      'replaceString': r'【$1】',
      'disabled': false,
    });
    final out = RegexProcessor.apply(
      '剧情继续 <meta>炼气三层</meta>',
      [rule],
      forDisplay: true,
    );
    expect(out, '剧情继续 【炼气三层】');
  });

  test('AppSettings 支持多组 API 配置档与旧版迁移', () {
    final migrated = AppSettings.fromJson({
      'apiBaseUrl': 'https://custom.example/v1',
      'apiKey': 'sk-test',
      'model': 'demo-model',
    });
    expect(migrated.apiProfiles.length, 1);
    expect(migrated.apiBaseUrl, 'https://custom.example/v1');
    expect(migrated.model, 'demo-model');
  });

  test('LocalRepository 解析纯文本与 JSON 文本角色卡', () {
    final plain = LocalRepository.parseTextCharacterPayload(
      rawText: '身份：昆仑剑修\n性格：清冷果决\n开场白：道友请留步。',
      fallbackName: '清霜剑尊',
    );
    expect(plain['name'], '清霜剑尊');
    expect(plain['description'], contains('昆仑剑修'));
    expect(plain['first_mes'], '道友请留步。');

    final jsonText = LocalRepository.parseTextCharacterPayload(
      rawText: '{"name":"星辰法师","description":"霍格沃茨毕业生"}',
      fallbackName: '忽略名',
    );
    expect(jsonText['name'], '星辰法师');
    expect(jsonText['description'], '霍格沃茨毕业生');
  });

  test('GithubUpdater 版本号比较与双端下载地址分流正确', () {
    expect(GithubUpdater.isNewer('v1.1.5', '1.1.4'), isTrue);
    expect(GithubUpdater.isNewer('v1.2.0', '1.1.9'), isTrue);
    expect(GithubUpdater.isNewer('v1.1.4', '1.1.4'), isFalse);
    expect(GithubUpdater.isNewer('v1.0.9', '1.1.4'), isFalse);

    const release = GithubReleaseInfo(
      tagName: 'v1.1.2',
      body: 'test',
      htmlUrl: 'https://github.com/u/r/releases/tag/v1.1.2',
      apkDownloadUrl: 'https://github.com/u/r/releases/download/v1.1.2/app.apk',
      ipaDownloadUrl: 'https://github.com/u/r/releases/download/v1.1.2/app.ipa',
    );
    expect(release.preferredDownloadUrl(isIosOverride: true), endsWith('.ipa'));
    expect(release.preferredDownloadUrl(isIosOverride: false), endsWith('.apk'));
  });

  test('ModelPricingCatalog 与 BalanceService 正确计算费用、估算 Token 与手动预算扣减', () {
    const dsProfile = ApiProfile(
      id: 'ds',
      name: 'DeepSeek',
      baseUrl: 'https://api.deepseek.com/v1',
      model: 'deepseek-chat',
    );
    final dsPrice = ModelPricingCatalog.resolve(dsProfile);
    expect(dsPrice.currency, '¥');
    expect(dsPrice.calculateCost(500000, 250000), closeTo(3.0, 0.0001));

    const geminiProfile = ApiProfile(
      id: 'gem',
      name: 'Gemini',
      baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
      model: 'gemini-2.5-flash',
      manualBudget: 10.0,
    );
    final gemPrice = ModelPricingCatalog.resolve(geminiProfile);
    expect(gemPrice.currency, '\$');
    final cost = gemPrice.calculateCost(1000000, 1000000);
    expect(cost, closeTo(2.80, 0.0001));

    const stats = ProfileUsageStats(
      profileId: 'gem',
      totalPromptTokens: 1000000,
      totalCompletionTokens: 1000000,
      totalCost: 2.80,
      currency: '\$',
      requestCount: 12,
    );
    final budgetBalance = BalanceService.buildManualBudgetBalance(
      profile: geminiProfile,
      stats: stats,
    );
    expect(budgetBalance.isManualBudget, isTrue);
    expect(budgetBalance.balance, closeTo(7.20, 0.0001));
    expect(ModelPricingCatalog.estimateTokens('凡人修仙传 Hello World'), greaterThan(4));

    // 上下文缓存命中 1 折计费验证（1M 输入中 900k 命中缓存 + 100k 未命中）
    final cachedCost = dsPrice.calculateCost(1000000, 0, cachedPromptTokens: 900000);
    expect(cachedCost, closeTo(0.38, 0.0001));
    final savings = dsPrice.calculateCacheSavings(1000000, 900000);
    expect(savings, closeTo(1.62, 0.0001));

    // 本地 GGUF 配置档免费验证
    const localProfile = ApiProfile(
      id: 'loc',
      name: '本地 Qwen3',
      engineType: ApiEngineType.local,
      baseUrl: '',
      model: 'Qwen3-4B',
      localModelPath: '/tmp/qwen3.gguf',
    );
    expect(ModelPricingCatalog.resolve(localProfile).calculateCost(50000, 10000), 0.0);
  });

  test('PromptBuilder 支持人设描述、作者注释按深度插入与继续生成', () {
    const char = StCharacter(id: 'c1', name: '白露剑尊', description: '高冷剑修');
    const history = [
      ChatMessage(name: '历飞宇', isUser: true, mes: '第一句'),
      ChatMessage(name: '白露剑尊', isUser: false, mes: '第二句'),
      ChatMessage(name: '历飞宇', isUser: true, mes: '第三句'),
      ChatMessage(name: '白露剑尊', isUser: false, mes: '第四句未完'),
    ];

    final res = PromptBuilder.build(
      character: char,
      history: history,
      worldEntries: const [],
      userName: '历飞宇',
      maxContextTokens: 8192,
      personaDescription: '身负五行伪灵根的谨慎散修',
      authorNote: '保持古风白描',
      authorNoteDepth: 2,
      continueFromLastAssistant: true,
    );

    expect(res.messages.first['content'], contains('身负五行伪灵根'));
    // sys + 2 条前历史 + 作者注释 + 2 条后历史 + 续写指令
    expect(res.messages[3]['role'], 'system');
    expect(res.messages[3]['content'], contains('保持古风白描'));
    expect(res.messages.last['content'], contains('续写'));
  });

  test('v1.2.0 配置项序列化、镜像下载链接与会话元数据解析正确', () {
    final settings = AppSettings(
      chatScrollMode: ChatScrollMode.readingMode,
      enableHaptics: false,
      useHfMirror: true,
      personas: const [
        UserPersona(id: 'p1', name: '历飞宇', description: '散修'),
        UserPersona(id: 'p2', name: '哈利', description: '格兰芬多'),
      ],
      activePersonaId: 'p2',
      quickReplies: const [
        QuickReplyItem(id: 'q1', label: '测试', content: '你好', autoSend: false),
      ],
    );
    final restored = AppSettings.fromJson(settings.toJson());
    expect(restored.chatScrollMode, ChatScrollMode.readingMode);
    expect(restored.enableHaptics, isFalse);
    expect(restored.activePersona.name, '哈利');
    expect(restored.quickReplies.first.autoSend, isFalse);

    final rec = LocalModelManager.recommendedModels.first;
    expect(rec.buildDownloadUrl(useMirror: true), startsWith('https://hf-mirror.com/'));
    expect(rec.buildDownloadUrl(useMirror: false), startsWith('https://huggingface.co/'));

    final meta = ChatSessionMetadata.fromHeaderJson({
      'chat_metadata': {
        'note_prompt': '加强战斗描写',
        'note_depth': 3,
        'note_enabled': true,
      },
    });
    expect(meta.hasEffectiveNote, isTrue);
    expect(meta.noteDepth, 3);
  });
}
