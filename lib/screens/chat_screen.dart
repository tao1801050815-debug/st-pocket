import 'dart:async';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/api_profile.dart';
import '../models/character.dart';
import '../models/chat_message.dart';
import '../models/usage_stats.dart';
import '../services/direct_llm_client.dart';
import '../services/local_repository.dart';
import '../services/prompt_builder.dart';
import '../state/app_state.dart';
import '../theme/magic_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/message_bubble.dart';
import '../widgets/usage_dialogs.dart';

class ChatScreen extends StatefulWidget {
  final AppState appState;
  final StCharacter character;

  const ChatScreen({
    super.key,
    required this.appState,
    required this.character,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final Map<int, GlobalKey> _messageKeys = {};

  late StCharacter _character;
  List<ChatFileSummary> _chatFiles = const [];
  String _currentSessionId = '';
  ChatSessionMetadata _sessionMeta = const ChatSessionMetadata();
  List<ChatMessage> _messages = [];
  List<String> _lastTriggeredWorldEntries = const [];

  bool _loadingChat = true;
  bool _generating = false;
  bool _userScrolledUp = false;
  bool _showScrollToBottomFab = false;
  int? _highlightedIndex;
  Timer? _highlightTimer;
  Timer? _streamFlushTimer;
  StreamSubscription<StreamChunk>? _genSub;
  TokenUsage? _lastTurnUsage;
  ({
    int prompt,
    int cachedPrompt,
    int completion,
    double cost,
    double savedCost,
    String currency,
  })? _sessionUsageCache;

  @override
  void initState() {
    super.initState();
    _character = widget.character;
    _scrollCtrl.addListener(_handleScrollPosition);
    _initChat();
    _silentRefreshBalanceIfNeeded();
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _streamFlushTimer?.cancel();
    _genSub?.cancel();
    widget.appState.llm.cancelActiveGeneration();
    _scrollCtrl.removeListener(_handleScrollPosition);
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _handleScrollPosition() {
    if (!_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    final distFromBottom = pos.maxScrollExtent - pos.pixels;
    final shouldShow = distFromBottom > 140;
    if (shouldShow != _showScrollToBottomFab) {
      setState(() => _showScrollToBottomFab = shouldShow);
    }
    if (distFromBottom <= 36 && _userScrolledUp) {
      _userScrolledUp = false;
    }
  }

  Future<void> _silentRefreshBalanceIfNeeded() async {
    final s = widget.appState.settings;
    if (!s.showUsageBar) return;
    if (s.activeProfile.isLocal) return;
    if (s.apiKey.trim().isEmpty) return;
    if (widget.appState.currentProfileBalance != null) return;
    try {
      await widget.appState.refreshCurrentBalance();
    } catch (_) {}
  }

  ({
    int prompt,
    int cachedPrompt,
    int completion,
    double cost,
    double savedCost,
    String currency,
  }) _refreshSessionUsageCache() {
    final summary = _computeSessionUsage();
    _sessionUsageCache = summary;
    return summary;
  }

  ({
    int prompt,
    int cachedPrompt,
    int completion,
    double cost,
    double savedCost,
    String currency,
  }) _computeSessionUsage() {
    var prompt = 0;
    var cachedPrompt = 0;
    var completion = 0;
    var cost = 0.0;
    var savedCost = 0.0;
    String? currency;
    for (final m in _messages) {
      final raw = m.extra['st_pocket_usage'];
      if (raw is Map<String, dynamic>) {
        final u = TokenUsage.fromJson(raw);
        prompt += u.promptTokens;
        cachedPrompt += u.cachedPromptTokens;
        completion += u.completionTokens;
        cost += u.cost;
        savedCost += u.savedCost;
        currency = u.currency;
      }
    }
    currency ??= ModelPricingCatalog.resolve(
      widget.appState.settings.activeProfile,
    ).currency;
    return (
      prompt: prompt,
      cachedPrompt: cachedPrompt,
      completion: completion,
      cost: cost,
      savedCost: savedCost,
      currency: currency,
    );
  }

  GlobalKey _keyForIndex(int index) {
    return _messageKeys.putIfAbsent(index, () => GlobalKey());
  }

  String _generateSessionId() {
    final now = DateTime.now();
    String p2(int n) => n.toString().padLeft(2, '0');
    return '${now.year}-${p2(now.month)}-${p2(now.day)}_${p2(now.hour)}${p2(now.minute)}${p2(now.second)}';
  }

  Future<void> _initChat() async {
    setState(() => _loadingChat = true);
    try {
      final chats = await widget.appState.repo.listCharacterChats(_character.id);
      _chatFiles = chats;
      if (chats.isNotEmpty) {
        final lastId =
            await widget.appState.repo.getLastSessionId(_character.id);
        final targetId = (lastId != null &&
                chats.any((c) => c.fileId == lastId))
            ? lastId
            : chats.first.fileId;
        await _openSession(targetId, triggerScroll: false);
      } else {
        await _startNewChat(triggerScroll: false);
      }
    } finally {
      if (mounted) {
        setState(() => _loadingChat = false);
        _jumpToLatest();
      }
    }
  }

  Future<void> _openSession(
    String sessionId, {
    bool triggerScroll = true,
  }) async {
    final userName = widget.appState.settings.effectiveUserName;
    final loaded = await widget.appState.repo
        .loadChatSession(_character.id, sessionId);
    _currentSessionId = sessionId;
    _sessionMeta = loaded.metadata;
    _messages = List<ChatMessage>.from(loaded.messages);
    _messageKeys.clear();
    if (_messages.isEmpty && _character.firstMes.trim().isNotEmpty) {
      _messages.add(_buildGreetingMessage(userName));
    }
    _lastTurnUsage = null;
    for (var i = _messages.length - 1; i >= 0; i--) {
      final raw = _messages[i].extra['st_pocket_usage'];
      if (raw is Map<String, dynamic>) {
        _lastTurnUsage = TokenUsage.fromJson(raw);
        break;
      }
    }
    _refreshSessionUsageCache();
    await widget.appState.repo.setLastSessionId(_character.id, sessionId);
    if (mounted) {
      setState(() {});
      if (triggerScroll) _jumpToLatest();
    }
  }

  ChatMessage _buildGreetingMessage(String userName) {
    final first = PromptBuilder.replaceMacros(
      _character.firstMes,
      charName: _character.name,
      userName: userName,
    );
    final swipes = <String>[
      first,
      ..._character.alternateGreetings.map(
        (g) => PromptBuilder.replaceMacros(
          g,
          charName: _character.name,
          userName: userName,
        ),
      ),
    ];
    return ChatMessage(
      name: _character.name,
      isUser: false,
      mes: first,
      sendDate: DateTime.now().toIso8601String(),
      swipes: swipes,
      swipeId: 0,
    );
  }

  Future<void> _startNewChat({bool triggerScroll = true}) async {
    final userName = widget.appState.settings.effectiveUserName;
    _currentSessionId = _generateSessionId();
    _sessionMeta = const ChatSessionMetadata();
    _messages = [];
    _messageKeys.clear();
    _lastTurnUsage = null;
    if (_character.firstMes.trim().isNotEmpty) {
      _messages.add(_buildGreetingMessage(userName));
    }
    _refreshSessionUsageCache();
    await _persistChat();
    await widget.appState.repo
        .setLastSessionId(_character.id, _currentSessionId);
    _chatFiles = await widget.appState.repo.listCharacterChats(_character.id);
    if (mounted) {
      setState(() {});
      if (triggerScroll) _jumpToLatest();
    }
  }

  Future<void> _persistChat() async {
    if (_currentSessionId.isEmpty) return;
    await widget.appState.repo.saveChatSession(
      _character.id,
      _currentSessionId,
      _messages,
      metadata: _sessionMeta,
    );
  }

  /// 逐帧收敛到底部，解决 ListView.builder 懒加载高度未算完导致只滚一半或停在顶部的问题。
  void _jumpToLatest({int attempt = 0}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_scrollCtrl.hasClients) {
        if (attempt < 8) _jumpToLatest(attempt: attempt + 1);
        return;
      }
      final before = _scrollCtrl.position.maxScrollExtent;
      _scrollCtrl.jumpTo(before);
      _userScrolledUp = false;
      if (_showScrollToBottomFab) {
        setState(() => _showScrollToBottomFab = false);
      }
      if (attempt < 8) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_scrollCtrl.hasClients) return;
          if ((_scrollCtrl.position.maxScrollExtent - before).abs() > 2.0) {
            _jumpToLatest(attempt: attempt + 1);
          }
        });
      }
    });
  }

  void _scrollToBottom({bool jump = false, bool force = false}) {
    if (!force && _userScrolledUp) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      final target = _scrollCtrl.position.maxScrollExtent;
      if (jump) {
        _scrollCtrl.jumpTo(target);
      } else {
        _scrollCtrl.animateTo(
          target,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _scrollToMessageStart(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _messageKeys[index]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.08,
          duration: const Duration(milliseconds: 340),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  Future<void> _sendText(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || _generating) return;

    final userName = widget.appState.settings.effectiveUserName;
    final userMsg = ChatMessage(
      name: userName,
      isUser: true,
      mes: text,
      sendDate: DateTime.now().toIso8601String(),
      swipes: [text],
      swipeId: 0,
    );

    _userScrolledUp = false;
    setState(() {
      _messages.add(userMsg);
    });
    _scrollToBottom(force: true);
    await _persistChat();
    await _generateAssistantReply(asNewSwipe: false);
  }

  Future<void> _sendMessage() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || _generating) return;
    _inputCtrl.clear();
    await _sendText(text);
  }

  Future<void> _generateAssistantReply({
    required bool asNewSwipe,
    bool continueExisting = false,
  }) async {
    if (_generating) return;

    final settings = widget.appState.settings;
    if (!settings.isApiReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            settings.activeProfile.isLocal
                ? '请先到「设置 → 本地模型」下载或选择一个 .gguf 模型'
                : '请先到底部「设置」页填写 API 地址和模型名',
          ),
        ),
      );
      return;
    }

    final historyForPrompt =
        asNewSwipe && !continueExisting && _messages.isNotEmpty && !_messages.last.isUser
            ? _messages.sublist(0, _messages.length - 1)
            : List<ChatMessage>.from(_messages);

    final worldEntries =
        widget.appState.collectWorldEntriesForCharacter(_character);

    final effectiveContext = settings.activeProfile.isLocal
        ? settings.activeProfile.localContextSize
        : settings.maxContext;

    final built = PromptBuilder.build(
      character: _character,
      history: historyForPrompt,
      worldEntries: worldEntries,
      userName: settings.effectiveUserName,
      maxContextTokens: effectiveContext,
      scanDepth: 4,
      preset: settings.activePreset,
      regexRules: settings.regexRules,
      personaDescription: settings.activePersona.description,
      authorNote: _sessionMeta.hasEffectiveNote ? _sessionMeta.notePrompt : '',
      authorNoteDepth: _sessionMeta.noteDepth,
      continueFromLastAssistant: continueExisting,
    );
    _lastTriggeredWorldEntries = built.triggeredWorldEntryNames;

    int targetIndex;
    String prefixContent = '';
    String prefixReasoning = '';

    if (continueExisting && _messages.isNotEmpty && !_messages.last.isUser) {
      targetIndex = _messages.length - 1;
      prefixContent = _messages[targetIndex].mes;
      prefixReasoning = _messages[targetIndex].reasoning;
    } else if (asNewSwipe && _messages.isNotEmpty && !_messages.last.isUser) {
      targetIndex = _messages.length - 1;
      final existing = _messages[targetIndex];
      final nextSwipes = List<String>.from(existing.swipes)..add('');
      _messages[targetIndex] = existing.copyWith(
        mes: '',
        swipes: nextSwipes,
        swipeId: nextSwipes.length - 1,
        reasoningText: '',
      );
    } else {
      _messages.add(
        ChatMessage(
          name: _character.name,
          isUser: false,
          mes: '',
          sendDate: DateTime.now().toIso8601String(),
          swipes: [''],
          swipeId: 0,
        ),
      );
      targetIndex = _messages.length - 1;
    }

    _userScrolledUp = false;
    setState(() => _generating = true);

    if (settings.chatScrollMode == ChatScrollMode.readingMode) {
      _scrollToMessageStart(targetIndex);
    } else {
      _scrollToBottom(force: true);
    }

    final contentBuf = StringBuffer(prefixContent);
    final reasoningBuf = StringBuffer(prefixReasoning);
    int? serverPromptTokens;
    int? serverCachedPromptTokens;
    int? serverCompletionTokens;
    int? serverTotalTokens;
    double? lastTps;

    final stream = widget.appState.llm.streamGenerate(
      messages: built.messages,
      settings: settings,
    );

    var firstChunkFlushed = false;
    void flushStreamToUi({bool allowScroll = true}) {
      _streamFlushTimer?.cancel();
      _streamFlushTimer = null;
      if (!mounted || targetIndex < 0 || targetIndex >= _messages.length) {
        return;
      }
      final cur = _messages[targetIndex];
      final nextContent = contentBuf.toString();
      final nextReasoning = reasoningBuf.toString();
      if (cur.mes == nextContent && cur.reasoning == nextReasoning) {
        return;
      }
      final nextSwipes = List<String>.from(cur.swipes);
      if (cur.swipeId >= 0 && cur.swipeId < nextSwipes.length) {
        nextSwipes[cur.swipeId] = nextContent;
      }
      setState(() {
        _messages[targetIndex] = cur.copyWith(
          mes: nextContent,
          swipes: nextSwipes,
          reasoningText: nextReasoning,
        );
      });
      if (allowScroll && settings.chatScrollMode != ChatScrollMode.readingMode) {
        _scrollToBottom(jump: true);
      }
    }

    _genSub = stream.listen(
      (chunk) {
        if (chunk.contentDelta.isNotEmpty) {
          contentBuf.write(chunk.contentDelta);
        }
        if (chunk.reasoningDelta.isNotEmpty) {
          reasoningBuf.write(chunk.reasoningDelta);
        }
        if (chunk.promptTokens != null) {
          serverPromptTokens = chunk.promptTokens;
        }
        if (chunk.cachedPromptTokens != null) {
          serverCachedPromptTokens = chunk.cachedPromptTokens;
        }
        if (chunk.completionTokens != null) {
          serverCompletionTokens = chunk.completionTokens;
        }
        if (chunk.totalTokens != null) {
          serverTotalTokens = chunk.totalTokens;
        }
        if (chunk.tokensPerSecond != null) {
          lastTps = chunk.tokensPerSecond;
        }

        if (chunk.contentDelta.isEmpty && chunk.reasoningDelta.isEmpty) {
          return;
        }

        if (!firstChunkFlushed) {
          firstChunkFlushed = true;
          flushStreamToUi();
        } else {
          _streamFlushTimer ??= Timer(
            const Duration(milliseconds: 65),
            flushStreamToUi,
          );
        }
      },
      onError: (err) async {
        flushStreamToUi(allowScroll: false);
        if (mounted) {
          setState(() => _generating = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('生成失败：$err')),
          );
        }
        await _persistChat();
      },
      onDone: () async {
        flushStreamToUi(allowScroll: false);
        final hasServerUsage =
            serverPromptTokens != null || serverCompletionTokens != null;
        final promptTok = serverPromptTokens ??
            ModelPricingCatalog.estimateMessagesTokens(built.messages);
        final cachedTok = serverCachedPromptTokens ?? 0;
        final completionTok = serverCompletionTokens ??
            ModelPricingCatalog.estimateTokens(
              '${reasoningBuf.toString()}${contentBuf.toString()}',
            );
        final totalTok = serverTotalTokens ?? (promptTok + completionTok);
        final price = ModelPricingCatalog.resolve(settings.activeProfile);
        final cost = price.calculateCost(
          promptTok,
          completionTok,
          cachedPromptTokens: cachedTok,
        );
        final saved = price.calculateCacheSavings(promptTok, cachedTok);
        final usage = TokenUsage(
          promptTokens: promptTok,
          cachedPromptTokens: cachedTok,
          completionTokens: completionTok,
          totalTokens: totalTok,
          cost: cost,
          savedCost: saved,
          currency: price.currency,
          isEstimated: !hasServerUsage,
          tokensPerSecond: lastTps,
        );

        if (targetIndex >= 0 && targetIndex < _messages.length) {
          final cur = _messages[targetIndex];
          final nextExtra = Map<String, dynamic>.from(cur.extra)
            ..['st_pocket_usage'] = usage.toJson();
          _messages[targetIndex] = cur.copyWith(extra: nextExtra);
        }
        _lastTurnUsage = usage;
        _refreshSessionUsageCache();
        await widget.appState.recordUsage(usage);

        if (mounted) {
          setState(() => _generating = false);
          if (settings.enableHaptics) {
            HapticFeedback.lightImpact();
          }
          if (settings.chatScrollMode == ChatScrollMode.jumpToReplyStart &&
              !_userScrolledUp) {
            _scrollToMessageStart(targetIndex);
          }
        }
        await _persistChat();
      },
      cancelOnError: true,
    );
  }

  void _stopGeneration() {
    _streamFlushTimer?.cancel();
    _streamFlushTimer = null;
    _genSub?.cancel();
    widget.appState.llm.cancelActiveGeneration();
    setState(() => _generating = false);
    _persistChat();
  }

  Future<void> _switchSwipe(int index, int delta) async {
    final msg = _messages[index];
    final nextId = (msg.swipeId + delta).clamp(0, msg.swipes.length - 1);
    if (nextId == msg.swipeId) return;
    setState(() {
      _messages[index] = msg.copyWith(
        swipeId: nextId,
        mes: msg.swipes[nextId],
      );
    });
    await _persistChat();
  }

  Future<void> _editMessage(int index) async {
    final msg = _messages[index];
    final ctrl = TextEditingController(text: msg.mes);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('编辑消息'),
        content: TextField(
          controller: ctrl,
          maxLines: 10,
          minLines: 4,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (saved == null) return;

    final nextSwipes = List<String>.from(msg.swipes);
    if (msg.swipeId >= 0 && msg.swipeId < nextSwipes.length) {
      nextSwipes[msg.swipeId] = saved;
    }
    setState(() {
      _messages[index] = msg.copyWith(mes: saved, swipes: nextSwipes);
    });
    await _persistChat();
  }

  Future<void> _deleteMessage(int index) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除消息'),
        content: const Text('确定删除这条消息吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _messages.removeAt(index);
      _messageKeys.clear();
      _refreshSessionUsageCache();
    });
    await _persistChat();
  }

  Future<void> _branchFromMessage(int index) async {
    final prefix = _messages.sublist(0, index + 1);
    final newId = await widget.appState.repo.branchChatSession(
      charId: _character.id,
      messagesUpToBranch: prefix,
      metadata: _sessionMeta,
      baseName: _currentSessionId,
    );
    _chatFiles = await widget.appState.repo.listCharacterChats(_character.id);
    await _openSession(newId);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已创建分支会话「$newId」并切换')),
      );
    }
  }

  Future<void> _showSearchDialog() async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final q = ctrl.text.trim().toLowerCase();
          final matches = <({int index, ChatMessage msg})>[];
          if (q.isNotEmpty) {
            for (var i = 0; i < _messages.length; i++) {
              if (_messages[i].mes.toLowerCase().contains(q)) {
                matches.add((index: i, msg: _messages[i]));
              }
            }
          }
          return AlertDialog(
            title: const Text('搜索当前会话'),
            content: SizedBox(
              width: double.maxFinite,
              height: 320,
              child: Column(
                children: [
                  TextField(
                    controller: ctrl,
                    autofocus: true,
                    onChanged: (_) => setLocal(() {}),
                    decoration: const InputDecoration(
                      hintText: '输入关键词（人名、道具、地点…）',
                      prefixIcon: Icon(Icons.search_rounded),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: q.isEmpty
                        ? const Center(child: Text('输入关键词即可检索全部消息'))
                        : matches.isEmpty
                            ? const Center(child: Text('未找到匹配内容'))
                            : ListView.builder(
                                itemCount: matches.length,
                                itemBuilder: (_, i) {
                                  final item = matches[i];
                                  final preview = item.msg.mes
                                      .replaceAll('\n', ' ')
                                      .trim();
                                  return ListTile(
                                    dense: true,
                                    title: Text(
                                      '#${item.index + 1} · ${item.msg.name}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    subtitle: Text(
                                      preview,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      _jumpAndHighlightMessage(item.index);
                                    },
                                  );
                                },
                              ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('关闭'),
              ),
            ],
          );
        },
      ),
    );
    ctrl.dispose();
  }

  void _jumpAndHighlightMessage(int index) {
    _highlightTimer?.cancel();
    setState(() => _highlightedIndex = index);

    // 若目标已在可见树中直接 ensureVisible，否则先按比例粗滚再精确定位
    final ctx = _messageKeys[index]?.currentContext;
    if (ctx != null) {
      _scrollToMessageStart(index);
    } else if (_scrollCtrl.hasClients && _messages.isNotEmpty) {
      final ratio = index / _messages.length;
      _scrollCtrl.jumpTo(
        (_scrollCtrl.position.maxScrollExtent * ratio)
            .clamp(0.0, _scrollCtrl.position.maxScrollExtent),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToMessageStart(index);
      });
    }

    _highlightTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _highlightedIndex = null);
    });
  }

  Future<void> _showAuthorNoteAndPersonaDialog() async {
    final noteCtrl = TextEditingController(text: _sessionMeta.notePrompt);
    var enabled = _sessionMeta.noteEnabled;
    var depth = _sessionMeta.noteDepth;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final s = widget.appState.settings;
          return AlertDialog(
            title: const Text('作者注释 & 人设切换'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '当前人设（{{user}}）',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: s.personas.map((p) {
                      return ChoiceChip(
                        label: Text(p.name),
                        selected: p.id == s.activePersona.id,
                        onSelected: (_) async {
                          await widget.appState.updateSettings(
                            s.copyWith(activePersonaId: p.id),
                          );
                          setLocal(() {});
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '作者注释（Author\'s Note）',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Switch(
                        value: enabled,
                        onChanged: (v) => setLocal(() => enabled = v),
                      ),
                    ],
                  ),
                  TextField(
                    controller: noteCtrl,
                    minLines: 3,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      hintText: '例如：[文风：古典仙侠白描，强化氛围细节，结尾给3个可选行动]',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text('注入深度：倒数第 $depth 条消息'),
                      Expanded(
                        child: Slider(
                          value: depth.clamp(0, 12).toDouble(),
                          min: 0,
                          max: 12,
                          divisions: 12,
                          onChanged: (v) => setLocal(() => depth = v.round()),
                        ),
                      ),
                    ],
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
          );
        },
      ),
    );

    if (saved == true) {
      setState(() {
        _sessionMeta = _sessionMeta.copyWith(
          notePrompt: noteCtrl.text.trim(),
          noteDepth: depth,
          noteEnabled: enabled,
        );
      });
      await _persistChat();
    }
    noteCtrl.dispose();
  }

  Future<void> _showWorldDialog() async {
    final books = widget.appState.worldBooks;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('世界书绑定与触发'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '当前绑定：${_character.boundWorldName ?? "无"}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if (books.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('不绑定'),
                      selected: _character.boundWorldName == null,
                      onSelected: (_) async {
                        await widget.appState
                            .bindWorldToCharacter(_character, null);
                        setState(() {
                          _character =
                              _character.copyWith(clearBoundWorld: true);
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                    ),
                    for (final b in books)
                      ChoiceChip(
                        label: Text(b.name),
                        selected: _character.boundWorldName == b.name,
                        onSelected: (_) async {
                          await widget.appState
                              .bindWorldToCharacter(_character, b.name);
                          setState(() {
                            _character =
                                _character.copyWith(boundWorldName: b.name);
                          });
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Text(
                _lastTriggeredWorldEntries.isEmpty
                    ? '最近一次生成未触发词条（发送消息后会显示命中详情）。'
                    : '最近一次命中（${_lastTriggeredWorldEntries.length} 条）：\n• ${_lastTriggeredWorldEntries.join('\n• ')}',
                style: const TextStyle(fontSize: 13, height: 1.5),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _renameSessionDialog(ChatFileSummary session) async {
    final ctrl = TextEditingController(text: session.fileId);
    final nextName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名会话'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '会话名称',
            isDense: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (nextName == null || nextName.isEmpty) return;

    final renamedId = await widget.appState.repo.renameChatSession(
      _character.id,
      session.fileId,
      nextName,
    );
    if (_currentSessionId == session.fileId) {
      _currentSessionId = renamedId;
    }
    _chatFiles = await widget.appState.repo.listCharacterChats(_character.id);
    if (mounted) setState(() {});
  }

  Future<void> _deleteSession(ChatFileSummary session) async {
    await widget.appState.repo.deleteChatSession(_character.id, session.fileId);
    _chatFiles = await widget.appState.repo.listCharacterChats(_character.id);
    if (_currentSessionId == session.fileId) {
      if (_chatFiles.isNotEmpty) {
        await _openSession(_chatFiles.first.fileId);
      } else {
        await _startNewChat();
      }
    } else if (mounted) {
      setState(() {});
    }
  }

  void _showHistorySheet() async {
    _chatFiles = await widget.appState.repo.listCharacterChats(_character.id);
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.add_comment_outlined),
                title: const Text('开启新对话'),
                onTap: () {
                  Navigator.pop(ctx);
                  _startNewChat();
                },
              ),
              const Divider(height: 1),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _chatFiles.length,
                  itemBuilder: (_, i) {
                    final f = _chatFiles[i];
                    final active = f.fileId == _currentSessionId;
                    return ListTile(
                      selected: active,
                      leading: Icon(
                        active
                            ? Icons.chat_bubble_rounded
                            : Icons.chat_bubble_outline_rounded,
                      ),
                      title: Text(f.fileId),
                      subtitle: Text(
                        '${f.chatItems} 条消息 · ${f.lastMesPreview.replaceAll('\n', ' ')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: PopupMenuButton<String>(
                        iconSize: 18,
                        onSelected: (v) async {
                          Navigator.pop(ctx);
                          if (v == 'rename') {
                            await _renameSessionDialog(f);
                          } else if (v == 'delete') {
                            await _deleteSession(f);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'rename', child: Text('重命名')),
                          PopupMenuItem(value: 'delete', child: Text('删除会话')),
                        ],
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        _openSession(f.fileId);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Color _surfaceGlassTint(MagicThemeSpec magic) {
    return magic.isLight ? magic.glassTint : magic.assistantBubbleTint;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final curSettings = widget.appState.settings;
        final curMagic = widget.appState.magicTheme;
        final profile = curSettings.activeProfile;
        final session = _sessionUsageCache ?? _refreshSessionUsageCache();
        final sessionTotalTokens = session.prompt + session.completion;
        final balance = widget.appState.currentProfileBalance;
        final refreshingBalance = widget.appState.refreshingBalance;
        final showUsage = curSettings.showUsageBar;
        final showQr =
            curSettings.showQuickReplies && curSettings.quickReplies.isNotEmpty;
        final topInset = showUsage ? 48.0 : 8.0;
        final bottomInset = showQr ? 128.0 : 90.0;
        final baseBg = curMagic.bgGradient.first;
        final cacheHitPct = session.prompt > 0 && session.cachedPrompt > 0
            ? ((session.cachedPrompt / session.prompt) * 100).round()
            : 0;

        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            titleSpacing: 4,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _character.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: curMagic.textPrimary,
                  ),
                ),
                Text(
                  profile.isLocal
                      ? '⚡ 离线 · ${profile.displayModelName}'
                      : '${profile.displayModelName} · Max ${curSettings.maxTokens}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      TextStyle(fontSize: 11.5, color: curMagic.textSecondary),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: '搜索聊天记录',
                icon: Icon(Icons.search_rounded, color: curMagic.accentGold),
                onPressed: _showSearchDialog,
              ),
              IconButton(
                tooltip: '作者注释 & 人设切换',
                icon: Badge(
                  isLabelVisible: _sessionMeta.hasEffectiveNote,
                  smallSize: 7,
                  child: Icon(
                    Icons.edit_note_rounded,
                    color: curMagic.accentGold,
                  ),
                ),
                onPressed: _showAuthorNoteAndPersonaDialog,
              ),
              IconButton(
                tooltip: '世界书绑定与触发',
                icon: Badge(
                  isLabelVisible: _lastTriggeredWorldEntries.isNotEmpty,
                  label: Text('${_lastTriggeredWorldEntries.length}'),
                  child:
                      Icon(Icons.menu_book_rounded, color: curMagic.accentGold),
                ),
                onPressed: _showWorldDialog,
              ),
              IconButton(
                tooltip: '历史会话 / 新建对话',
                icon: Icon(Icons.history_rounded, color: curMagic.accentGold),
                onPressed: _showHistorySheet,
              ),
            ],
          ),
          body: Stack(
            children: [
              // 1. 全屏沉浸式滚动消息层（滚过顶部计价栏和底部输入框时自然透出毛玻璃光影）
              Positioned.fill(
                child: _loadingChat
                    ? Center(
                        child: CircularProgressIndicator(
                          color: curMagic.accentGold,
                        ),
                      )
                    : NotificationListener<UserScrollNotification>(
                        onNotification: (n) {
                          if (n.direction == ScrollDirection.forward) {
                            _userScrolledUp = true;
                          }
                          return false;
                        },
                        child: ListView.builder(
                          controller: _scrollCtrl,
                          physics: const BouncingScrollPhysics(),
                          padding: EdgeInsets.only(
                            top: topInset,
                            bottom: bottomInset,
                          ),
                          itemCount: _messages.length,
                          itemBuilder: (context, index) {
                            final msg = _messages[index];
                            final isLastAssistant =
                                index == _messages.length - 1 && !msg.isUser;
                            return KeyedSubtree(
                              key: _keyForIndex(index),
                              child: MessageBubble(
                                key: ValueKey('${index}_${msg.swipeId}'),
                                message: msg,
                                magicTheme: curMagic,
                                characterAvatarPath: _character.avatarLocalPath,
                                isLastAssistantMessage: isLastAssistant,
                                isStreaming: _generating && isLastAssistant,
                                collapseThinkingByDefault:
                                    curSettings.collapseThinkingByDefault,
                                enableLatexPanels:
                                    curSettings.enableLatexPanels,
                                regexRules: curSettings.regexRules,
                                highlighted: _highlightedIndex == index,
                                onSwipeLeft: () => _switchSwipe(index, -1),
                                onSwipeRight: () => _switchSwipe(index, 1),
                                onRegenerate: () =>
                                    _generateAssistantReply(asNewSwipe: true),
                                onContinue: isLastAssistant && !_generating
                                    ? () => _generateAssistantReply(
                                          asNewSwipe: false,
                                          continueExisting: true,
                                        )
                                    : null,
                                onBranch: () => _branchFromMessage(index),
                                onEdit: () => _editMessage(index),
                                onDelete: () => _deleteMessage(index),
                              ),
                            );
                          },
                        ),
                      ),
              ),

              // 2. 顶部柔和渐隐遮罩 + 同色系深透计价胶囊条
              if (showUsage || widget.appState.localModelLoading)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          baseBg.withValues(alpha: 0.88),
                          baseBg.withValues(alpha: 0.45),
                          baseBg.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showUsage)
                          GestureDetector(
                            onTap: () => showUsageDetailSheet(
                              context,
                              appState: widget.appState,
                              lastTurnUsage: _lastTurnUsage,
                              sessionPromptTokens: session.prompt,
                              sessionCachedPromptTokens: session.cachedPrompt,
                              sessionCompletionTokens: session.completion,
                              sessionCost: session.cost,
                              sessionSavedCost: session.savedCost,
                              sessionCurrency: session.currency,
                            ),
                            child: LiquidGlass(
                              theme: curMagic,
                              borderRadius: BorderRadius.circular(14),
                              blur: 12,
                              opacity: curMagic.isLight ? 0.56 : 0.72,
                              tintOverride: _surfaceGlassTint(curMagic),
                              borderOverride: BorderSide(
                                color: curMagic.glassBorder.withValues(
                                  alpha: curMagic.isLight ? 0.40 : 0.30,
                                ),
                                width: 0.9,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 6,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    profile.isLocal
                                        ? Icons.bolt_rounded
                                        : Icons.toll_rounded,
                                    size: 14,
                                    color: curMagic.accentGold,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      _lastTurnUsage != null
                                          ? '${_lastTurnUsage!.isEstimated ? "≈" : ""}${ModelPricingCatalog.formatTokens(_lastTurnUsage!.totalTokens)} · 会话 ${ModelPricingCatalog.formatTokens(sessionTotalTokens)}'
                                          : '会话 ${ModelPricingCatalog.formatTokens(sessionTotalTokens)} tok',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.2,
                                        color: curMagic.textPrimary,
                                      ),
                                    ),
                                  ),
                                  if (!profile.isLocal && cacheHitPct > 0) ...[
                                    const SizedBox(width: 5),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(6),
                                        color: const Color(0xFF7DE0B3)
                                            .withValues(alpha: 0.16),
                                        border: Border.all(
                                          color: const Color(0xFF7DE0B3)
                                              .withValues(alpha: 0.35),
                                          width: 0.8,
                                        ),
                                      ),
                                      child: Text(
                                        '缓存$cacheHitPct%',
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w600,
                                          color: curMagic.isLight
                                              ? const Color(0xFF0E5238)
                                              : const Color(0xFF8CE0B8),
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(width: 6),
                                  Text(
                                    profile.isLocal
                                        ? (_lastTurnUsage?.tokensPerSecond !=
                                                null
                                            ? '${_lastTurnUsage!.tokensPerSecond!.toStringAsFixed(1)} t/s'
                                            : '本地免费')
                                        : ModelPricingCatalog.formatMoney(
                                            session.cost,
                                            session.currency,
                                          ),
                                    style: TextStyle(
                                      fontSize: 11.2,
                                      fontWeight: FontWeight.w700,
                                      color: curMagic.accentGold,
                                    ),
                                  ),
                                  Container(
                                    width: 1,
                                    height: 11,
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                    ),
                                    color: curMagic.glassBorder
                                        .withValues(alpha: 0.32),
                                  ),
                                  Text(
                                    profile.isLocal
                                        ? '离线'
                                        : (balance?.shortDisplay ?? '查余额'),
                                    style: TextStyle(
                                      fontSize: 11.2,
                                      color: balance?.balance != null ||
                                              profile.isLocal
                                          ? curMagic.textPrimary
                                          : curMagic.textSecondary,
                                    ),
                                  ),
                                  if (!profile.isLocal) ...[
                                    const SizedBox(width: 4),
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: refreshingBalance
                                          ? null
                                          : () async {
                                              try {
                                                await widget.appState
                                                    .refreshCurrentBalance();
                                              } catch (e) {
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    SnackBar(
                                                      content:
                                                          Text('查询余额失败：$e'),
                                                    ),
                                                  );
                                                }
                                              }
                                            },
                                      child: Padding(
                                        padding: const EdgeInsets.all(2),
                                        child: refreshingBalance
                                            ? SizedBox(
                                                width: 12,
                                                height: 12,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 1.6,
                                                  color: curMagic.accentGold,
                                                ),
                                              )
                                            : Icon(
                                                Icons.refresh_rounded,
                                                size: 14,
                                                color: curMagic.accentGold,
                                              ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        if (widget.appState.localModelLoading) ...[
                          const SizedBox(height: 6),
                          LiquidGlass(
                            theme: curMagic,
                            borderRadius: BorderRadius.circular(12),
                            blur: 14,
                            opacity: 0.78,
                            tintOverride: _surfaceGlassTint(curMagic),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 13,
                                  height: 13,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.8,
                                    color: curMagic.accentGold,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    widget.appState.localModelStatus.isEmpty
                                        ? '正在载入本地 GGUF 模型...'
                                        : widget.appState.localModelStatus,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: curMagic.accentGold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

              // 3. 右下角「↓ 最新」悬浮定位按钮
              if (_showScrollToBottomFab)
                Positioned(
                  right: 20,
                  bottom: bottomInset + 6,
                  child: GestureDetector(
                    onTap: () {
                      _userScrolledUp = false;
                      _scrollToBottom(force: true);
                    },
                    child: LiquidGlass(
                      theme: curMagic,
                      borderRadius: BorderRadius.circular(18),
                      enableBlur: false,
                      opacity: curMagic.isLight ? 0.78 : 0.84,
                      tintOverride: _surfaceGlassTint(curMagic),
                      borderOverride: BorderSide(
                        color: curMagic.accentGold.withValues(alpha: 0.55),
                        width: 1,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.arrow_downward_rounded,
                            size: 14,
                            color: curMagic.accentGold,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '最新',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: curMagic.accentGold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // 4. 底部柔和渐隐遮罩 + 快捷回复胶囊栏 + 同色系深透输入框
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        baseBg.withValues(alpha: 0.94),
                        baseBg.withValues(alpha: 0.72),
                        baseBg.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (showQr) ...[
                            SizedBox(
                              height: 30,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: curSettings.quickReplies.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 6),
                                itemBuilder: (_, i) {
                                  final qr = curSettings.quickReplies[i];
                                  return GestureDetector(
                                    onTap: _generating
                                        ? null
                                        : () {
                                            if (qr.autoSend) {
                                              _sendText(qr.content);
                                            } else {
                                              _inputCtrl.text =
                                                  _inputCtrl.text.isEmpty
                                                      ? qr.content
                                                      : '${_inputCtrl.text}\n${qr.content}';
                                            }
                                          },
                                    child: LiquidGlass(
                                      theme: curMagic,
                                      borderRadius: BorderRadius.circular(11),
                                      enableBlur: false,
                                      opacity: curMagic.isLight ? 0.55 : 0.72,
                                      tintOverride: _surfaceGlassTint(curMagic),
                                      borderOverride: BorderSide(
                                        color: curMagic.glassBorder
                                            .withValues(alpha: 0.30),
                                        width: 0.8,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      child: Center(
                                        child: Text(
                                          qr.label,
                                          style: TextStyle(
                                            fontSize: 11.2,
                                            fontWeight: FontWeight.w600,
                                            color: curMagic.accentGold,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          LiquidGlass(
                            theme: curMagic,
                            borderRadius: BorderRadius.circular(26),
                            blur: 12,
                            opacity: curMagic.isLight ? 0.62 : 0.78,
                            tintOverride: _surfaceGlassTint(curMagic),
                            borderOverride: BorderSide(
                              color: curMagic.glassBorder.withValues(
                                alpha: curMagic.isLight ? 0.45 : 0.36,
                              ),
                              width: 1.0,
                            ),
                            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _inputCtrl,
                                    minLines: 1,
                                    maxLines: 5,
                                    textInputAction: TextInputAction.newline,
                                    style:
                                        TextStyle(color: curMagic.textPrimary),
                                    decoration: InputDecoration(
                                      hintText: '写下你的行动或对话...',
                                      hintStyle: TextStyle(
                                        color: curMagic.textSecondary
                                            .withValues(alpha: 0.72),
                                      ),
                                      isDense: true,
                                      filled: false,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 10,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                if (_generating)
                                  IconButton.filledTonal(
                                    style: IconButton.styleFrom(
                                      backgroundColor: curMagic.accentGold
                                          .withValues(alpha: 0.25),
                                      foregroundColor: curMagic.accentGold,
                                    ),
                                    onPressed: _stopGeneration,
                                    icon: const Icon(Icons.stop_rounded),
                                  )
                                else
                                  IconButton.filled(
                                    style: IconButton.styleFrom(
                                      backgroundColor: curMagic.accentGold,
                                      foregroundColor: curMagic.isLight
                                          ? Colors.white
                                          : const Color(0xFF1A070B),
                                    ),
                                    onPressed: _sendMessage,
                                    icon:
                                        const Icon(Icons.arrow_upward_rounded),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
