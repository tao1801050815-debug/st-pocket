import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../models/character.dart';
import '../models/chat_message.dart';
import '../models/usage_stats.dart';
import '../services/direct_llm_client.dart';
import '../services/prompt_builder.dart';
import '../state/app_state.dart';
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

  late StCharacter _character;
  List<ChatFileSummary> _chatFiles = const [];
  String _currentSessionId = '';
  List<ChatMessage> _messages = [];
  List<String> _lastTriggeredWorldEntries = const [];

  bool _loadingChat = true;
  bool _generating = false;
  StreamSubscription<StreamChunk>? _genSub;
  TokenUsage? _lastTurnUsage;

  @override
  void initState() {
    super.initState();
    _character = widget.character;
    _initChat();
    _silentRefreshBalanceIfNeeded();
  }

  Future<void> _silentRefreshBalanceIfNeeded() async {
    final s = widget.appState.settings;
    if (!s.showUsageBar || s.apiKey.trim().isEmpty) return;
    if (widget.appState.currentProfileBalance != null) return;
    try {
      await widget.appState.refreshCurrentBalance();
    } catch (_) {}
  }

  ({int prompt, int completion, double cost, String currency})
      _computeSessionUsage() {
    var prompt = 0;
    var completion = 0;
    var cost = 0.0;
    String? currency;
    for (final m in _messages) {
      final raw = m.extra['st_pocket_usage'];
      if (raw is Map<String, dynamic>) {
        final u = TokenUsage.fromJson(raw);
        prompt += u.promptTokens;
        completion += u.completionTokens;
        cost += u.cost;
        currency = u.currency;
      }
    }
    currency ??= ModelPricingCatalog.resolve(
      widget.appState.settings.activeProfile,
    ).currency;
    return (
      prompt: prompt,
      completion: completion,
      cost: cost,
      currency: currency,
    );
  }

  @override
  void dispose() {
    _genSub?.cancel();
    widget.appState.llm.cancelActiveGeneration();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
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
        await _openSession(chats.first.fileId);
      } else {
        await _startNewChat();
      }
    } finally {
      if (mounted) setState(() => _loadingChat = false);
    }
  }

  Future<void> _openSession(String sessionId) async {
    final userName = widget.appState.settings.userName;
    final loaded = await widget.appState.repo
        .loadChatMessages(_character.id, sessionId);
    _currentSessionId = sessionId;
    _messages = List<ChatMessage>.from(loaded);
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
    if (mounted) {
      setState(() {});
      _scrollToBottom(jump: true);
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

  Future<void> _startNewChat() async {
    final userName = widget.appState.settings.userName;
    _currentSessionId = _generateSessionId();
    _messages = [];
    if (_character.firstMes.trim().isNotEmpty) {
      _messages.add(_buildGreetingMessage(userName));
    }
    await _persistChat();
    _chatFiles = await widget.appState.repo.listCharacterChats(_character.id);
    if (mounted) {
      setState(() {});
      _scrollToBottom(jump: true);
    }
  }

  Future<void> _persistChat() async {
    if (_currentSessionId.isEmpty) return;
    await widget.appState.repo
        .saveChatMessages(_character.id, _currentSessionId, _messages);
  }

  void _scrollToBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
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

  Future<void> _sendMessage() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || _generating) return;

    _inputCtrl.clear();
    final userName = widget.appState.settings.userName;
    final userMsg = ChatMessage(
      name: userName,
      isUser: true,
      mes: text,
      sendDate: DateTime.now().toIso8601String(),
      swipes: [text],
      swipeId: 0,
    );

    setState(() {
      _messages.add(userMsg);
    });
    _scrollToBottom();
    await _persistChat();
    await _generateAssistantReply(asNewSwipe: false);
  }

  Future<void> _generateAssistantReply({required bool asNewSwipe}) async {
    if (_generating) return;

    final settings = widget.appState.settings;
    if (!settings.isApiReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先到底部「设置」页填写 API 地址和模型名')),
      );
      return;
    }

    final historyForPrompt =
        asNewSwipe && _messages.isNotEmpty && !_messages.last.isUser
            ? _messages.sublist(0, _messages.length - 1)
            : List<ChatMessage>.from(_messages);

    final worldEntries =
        widget.appState.collectWorldEntriesForCharacter(_character);

    final built = PromptBuilder.build(
      character: _character,
      history: historyForPrompt,
      worldEntries: worldEntries,
      userName: settings.userName,
      maxContextTokens: settings.maxContext,
      scanDepth: 4,
      preset: settings.activePreset,
      regexRules: settings.regexRules,
    );
    _lastTriggeredWorldEntries = built.triggeredWorldEntryNames;

    int targetIndex;
    if (asNewSwipe && _messages.isNotEmpty && !_messages.last.isUser) {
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

    setState(() => _generating = true);
    _scrollToBottom();

    final contentBuf = StringBuffer();
    final reasoningBuf = StringBuffer();
    int? serverPromptTokens;
    int? serverCompletionTokens;
    int? serverTotalTokens;

    final stream = widget.appState.llm.streamGenerate(
      messages: built.messages,
      settings: settings,
    );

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
        if (chunk.completionTokens != null) {
          serverCompletionTokens = chunk.completionTokens;
        }
        if (chunk.totalTokens != null) {
          serverTotalTokens = chunk.totalTokens;
        }

        if (chunk.contentDelta.isEmpty && chunk.reasoningDelta.isEmpty) {
          return;
        }

        final cur = _messages[targetIndex];
        final nextContent = contentBuf.toString();
        final nextSwipes = List<String>.from(cur.swipes);
        if (cur.swipeId >= 0 && cur.swipeId < nextSwipes.length) {
          nextSwipes[cur.swipeId] = nextContent;
        }
        if (mounted) {
          setState(() {
            _messages[targetIndex] = cur.copyWith(
              mes: nextContent,
              swipes: nextSwipes,
              reasoningText: reasoningBuf.toString(),
            );
          });
          _scrollToBottom();
        }
      },
      onError: (err) async {
        if (mounted) {
          setState(() => _generating = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('生成失败：$err')),
          );
        }
        await _persistChat();
      },
      onDone: () async {
        final hasServerUsage =
            serverPromptTokens != null || serverCompletionTokens != null;
        final promptTok = serverPromptTokens ??
            ModelPricingCatalog.estimateMessagesTokens(built.messages);
        final completionTok = serverCompletionTokens ??
            ModelPricingCatalog.estimateTokens(
              '${reasoningBuf.toString()}${contentBuf.toString()}',
            );
        final totalTok = serverTotalTokens ?? (promptTok + completionTok);
        final price = ModelPricingCatalog.resolve(settings.activeProfile);
        final cost = price.calculateCost(promptTok, completionTok);
        final usage = TokenUsage(
          promptTokens: promptTok,
          completionTokens: completionTok,
          totalTokens: totalTok,
          cost: cost,
          currency: price.currency,
          isEstimated: !hasServerUsage,
        );

        if (targetIndex >= 0 && targetIndex < _messages.length) {
          final cur = _messages[targetIndex];
          final nextExtra = Map<String, dynamic>.from(cur.extra)
            ..['st_pocket_usage'] = usage.toJson();
          _messages[targetIndex] = cur.copyWith(extra: nextExtra);
        }
        _lastTurnUsage = usage;
        await widget.appState.recordUsage(usage);

        if (mounted) {
          setState(() => _generating = false);
        }
        await _persistChat();
      },
      cancelOnError: true,
    );
  }

  void _stopGeneration() {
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
    });
    await _persistChat();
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

  void _showHistorySheet() {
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

  @override
  Widget build(BuildContext context) {
    final magic = widget.appState.magicTheme;
    final settings = widget.appState.settings;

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
                color: magic.textPrimary,
              ),
            ),
            Text(
              '${settings.model} · Max ${settings.maxTokens}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: magic.textSecondary),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '世界书绑定与触发',
            icon: Badge(
              isLabelVisible: _lastTriggeredWorldEntries.isNotEmpty,
              label: Text('${_lastTriggeredWorldEntries.length}'),
              child: Icon(Icons.menu_book_rounded, color: magic.accentGold),
            ),
            onPressed: _showWorldDialog,
          ),
          IconButton(
            tooltip: '历史会话 / 新建对话',
            icon: Icon(Icons.history_rounded, color: magic.accentGold),
            onPressed: _showHistorySheet,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: widget.appState,
        builder: (context, _) {
          final curSettings = widget.appState.settings;
          final curMagic = widget.appState.magicTheme;
          final session = _computeSessionUsage();
          final sessionTotalTokens = session.prompt + session.completion;
          final balance = widget.appState.currentProfileBalance;
          final refreshingBalance = widget.appState.refreshingBalance;

          return Column(
            children: [
              if (curSettings.showUsageBar)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
                  child: GestureDetector(
                    onTap: () => showUsageDetailSheet(
                      context,
                      appState: widget.appState,
                      lastTurnUsage: _lastTurnUsage,
                      sessionPromptTokens: session.prompt,
                      sessionCompletionTokens: session.completion,
                      sessionCost: session.cost,
                      sessionCurrency: session.currency,
                    ),
                    child: LiquidGlass(
                      theme: curMagic,
                      borderRadius: BorderRadius.circular(14),
                      blur: 16,
                      opacity: curMagic.isLight ? 0.34 : 0.14,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.toll_rounded,
                            size: 14,
                            color: curMagic.accentGold,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _lastTurnUsage != null
                                  ? '${_lastTurnUsage!.isEstimated ? "≈" : ""}${ModelPricingCatalog.formatTokens(_lastTurnUsage!.totalTokens)} · 会话 ${ModelPricingCatalog.formatTokens(sessionTotalTokens)} tok'
                                  : '会话 ${ModelPricingCatalog.formatTokens(sessionTotalTokens)} tok',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: curMagic.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            ModelPricingCatalog.formatMoney(
                              session.cost,
                              session.currency,
                            ),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: curMagic.accentGold,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 11,
                            margin: const EdgeInsets.symmetric(horizontal: 7),
                            color: curMagic.glassBorder.withValues(alpha: 0.35),
                          ),
                          Text(
                            balance?.shortDisplay ?? '查余额',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: balance?.balance != null
                                  ? curMagic.textPrimary
                                  : curMagic.textSecondary,
                            ),
                          ),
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
                                            content: Text('查询余额失败：$e'),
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
                                      child: CircularProgressIndicator(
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
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: _loadingChat
                    ? Center(
                        child: CircularProgressIndicator(
                          color: curMagic.accentGold,
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) {
                          final msg = _messages[index];
                          final isLastAssistant =
                              index == _messages.length - 1 && !msg.isUser;
                          return MessageBubble(
                            key: ValueKey('${index}_${msg.swipeId}'),
                            message: msg,
                            magicTheme: curMagic,
                            characterAvatarPath: _character.avatarLocalPath,
                            isLastAssistantMessage: isLastAssistant,
                            isStreaming: _generating && isLastAssistant,
                            collapseThinkingByDefault:
                                curSettings.collapseThinkingByDefault,
                            enableLatexPanels: curSettings.enableLatexPanels,
                            regexRules: curSettings.regexRules,
                            onSwipeLeft: () => _switchSwipe(index, -1),
                            onSwipeRight: () => _switchSwipe(index, 1),
                            onRegenerate: () =>
                                _generateAssistantReply(asNewSwipe: true),
                            onEdit: () => _editMessage(index),
                            onDelete: () => _deleteMessage(index),
                          );
                        },
                      ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  child: LiquidGlass(
                    theme: curMagic,
                    borderRadius: BorderRadius.circular(26),
                    blur: 20,
                    opacity: curMagic.isLight ? 0.36 : 0.14,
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
                            style: TextStyle(color: curMagic.textPrimary),
                            decoration: InputDecoration(
                              hintText: '写下你的行动或对话...',
                              hintStyle: TextStyle(
                                color: curMagic.textSecondary
                                    .withValues(alpha: 0.75),
                              ),
                              isDense: true,
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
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
                              backgroundColor:
                                  curMagic.accentGold.withValues(alpha: 0.25),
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
                            icon: const Icon(Icons.arrow_upward_rounded),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
