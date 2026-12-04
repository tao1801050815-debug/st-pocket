import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/chat_message.dart';
import '../models/regex_rule.dart';
import '../services/reasoning_parser.dart';
import '../theme/magic_theme.dart';
import 'avatar_widget.dart';
import 'liquid_glass.dart';
import 'rich_content_view.dart';

class MessageBubble extends StatefulWidget {
  final ChatMessage message;
  final MagicThemeSpec magicTheme;
  final String? characterAvatarPath;
  final bool isLastAssistantMessage;
  final bool isStreaming;
  final bool collapseThinkingByDefault;
  final bool enableLatexPanels;
  final List<RegexRule> regexRules;
  final VoidCallback? onSwipeLeft;
  final VoidCallback? onSwipeRight;
  final VoidCallback? onRegenerate;
  final VoidCallback? onContinue;
  final VoidCallback? onBranch;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final bool highlighted;

  const MessageBubble({
    super.key,
    required this.message,
    required this.magicTheme,
    required this.characterAvatarPath,
    required this.isLastAssistantMessage,
    required this.isStreaming,
    required this.collapseThinkingByDefault,
    required this.enableLatexPanels,
    this.regexRules = const [],
    this.onSwipeLeft,
    this.onSwipeRight,
    this.onRegenerate,
    this.onContinue,
    this.onBranch,
    this.onEdit,
    this.onDelete,
    this.highlighted = false,
  });

  @override
  State<MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<MessageBubble> {
  late bool _thinkingExpanded;
  String? _cachedRawMes;
  String? _cachedRawReasoning;
  List<RegexRule>? _cachedRegexRules;
  late ParsedReasoningContent _parsed;
  late String _displayContent;

  @override
  void initState() {
    super.initState();
    _thinkingExpanded = !widget.collapseThinkingByDefault;
    _recomputeDisplayIfNeeded();
  }

  @override
  void didUpdateWidget(covariant MessageBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    _recomputeDisplayIfNeeded();
  }

  void _recomputeDisplayIfNeeded() {
    final msg = widget.message;
    if (_cachedRawMes == msg.mes &&
        _cachedRawReasoning == msg.reasoning &&
        identical(_cachedRegexRules, widget.regexRules)) {
      return;
    }
    _cachedRawMes = msg.mes;
    _cachedRawReasoning = msg.reasoning;
    _cachedRegexRules = widget.regexRules;
    _parsed = ReasoningParser.split(
      rawContent: msg.mes,
      externalReasoning: msg.reasoning,
    );
    _displayContent = RegexProcessor.apply(
      _parsed.content,
      widget.regexRules,
      forDisplay: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final magic = widget.magicTheme;
    final msg = widget.message;
    final isUser = msg.isUser;
    final parsed = _parsed;
    final displayContent = _displayContent;

    final bubbleRadius = BorderRadius.only(
      topLeft: Radius.circular(isUser ? 18 : 6),
      topRight: Radius.circular(isUser ? 6 : 18),
      bottomLeft: const Radius.circular(18),
      bottomRight: const Radius.circular(18),
    );

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
        crossAxisAlignment:
            isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment:
                isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
            children: [
              if (!isUser) ...[
                CharacterAvatar(
                  localPath: widget.characterAvatarPath,
                  fallbackName: msg.name,
                  radius: 14,
                ),
                const SizedBox(width: 8),
              ],
              Text(
                msg.name,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: magic.textSecondary,
                ),
              ),
              const SizedBox(width: 4),
              PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                iconSize: 18,
                icon: Icon(
                  Icons.more_horiz,
                  color: magic.textSecondary.withValues(alpha: 0.75),
                ),
                onSelected: (value) {
                  if (value == 'copy') {
                    Clipboard.setData(ClipboardData(text: parsed.content));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('已复制正文内容'),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  } else if (value == 'branch') {
                    widget.onBranch?.call();
                  } else if (value == 'edit') {
                    widget.onEdit?.call();
                  } else if (value == 'delete') {
                    widget.onDelete?.call();
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'copy', child: Text('复制正文')),
                  PopupMenuItem(value: 'branch', child: Text('从此处开分支')),
                  PopupMenuItem(value: 'edit', child: Text('编辑消息')),
                  PopupMenuItem(value: 'delete', child: Text('删除消息')),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth:
                  MediaQuery.of(context).size.width * (isUser ? 0.84 : 0.94),
            ),
            child: LiquidGlass(
              theme: magic,
              borderRadius: bubbleRadius,
              enableBlur: false,
              opacity: isUser
                  ? (magic.isLight ? 0.34 : 0.30)
                  : (magic.isLight ? 0.44 : 0.56),
              tintOverride: isUser
                  ? magic.userBubbleTint
                  : (magic.isLight
                      ? magic.glassTint
                      : magic.assistantBubbleTint),
              borderOverride: BorderSide(
                color: widget.highlighted
                    ? magic.accentGold
                    : (isUser
                        ? magic.accentGold.withValues(alpha: 0.50)
                        : magic.glassBorder.withValues(
                            alpha: magic.isLight ? 0.42 : 0.24,
                          )),
                width: widget.highlighted ? 1.8 : 1.0,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!isUser && parsed.reasoning.isNotEmpty) ...[
                    _buildThinkingCard(
                      context,
                      parsed.reasoning,
                      isActiveThinking:
                          widget.isStreaming && parsed.content.isEmpty,
                    ),
                    if (parsed.content.isNotEmpty) const SizedBox(height: 10),
                  ],
                  if (displayContent.isNotEmpty)
                    RichContentView(
                      text: displayContent,
                      enableLatexPanels: widget.enableLatexPanels,
                      textColor: magic.textPrimary,
                    )
                  else if (widget.isStreaming)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: magic.accentGold,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          parsed.reasoning.isNotEmpty ? '深度思考中...' : '正在书写...',
                          style: TextStyle(
                            fontSize: 13,
                            color: magic.textSecondary,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          if (!isUser &&
              widget.isLastAssistantMessage &&
              !widget.isStreaming) ...[
            const SizedBox(height: 4),
            _buildSwipeBar(context, msg),
          ],
        ],
      ),
      ),
    );
  }

  Widget _buildThinkingCard(
    BuildContext context,
    String reasoning, {
    required bool isActiveThinking,
  }) {
    final magic = widget.magicTheme;
    return Container(
      decoration: BoxDecoration(
        color: magic.glassTint.withValues(alpha: magic.isLight ? 0.28 : 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: magic.glassBorder.withValues(alpha: 0.28),
        ),
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () =>
                  setState(() => _thinkingExpanded = !_thinkingExpanded),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_outlined,
                      size: 15,
                      color: magic.accentGold,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        isActiveThinking
                            ? '推演中...（${reasoning.length} 字）'
                            : '思考过程（${reasoning.length} 字）',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: magic.textSecondary,
                        ),
                      ),
                    ),
                    AnimatedRotation(
                      turns: _thinkingExpanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 220),
                      child: Icon(
                        Icons.keyboard_arrow_down,
                        size: 18,
                        color: magic.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_thinkingExpanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                child: SelectableText(
                  reasoning,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.5,
                    color: magic.textSecondary.withValues(alpha: 0.9),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSwipeBar(BuildContext context, ChatMessage msg) {
    final magic = widget.magicTheme;
    final total = msg.effectiveSwipeCount;
    final current = (msg.swipeId + 1).clamp(1, total);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (total > 1) ...[
          IconButton(
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            onPressed: msg.swipeId > 0 ? widget.onSwipeLeft : null,
            icon: const Icon(Icons.chevron_left),
            tooltip: '上一个分支',
          ),
          Text(
            '$current / $total',
            style: TextStyle(fontSize: 12, color: magic.textSecondary),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            onPressed: msg.swipeId < total - 1 ? widget.onSwipeRight : null,
            icon: const Icon(Icons.chevron_right),
            tooltip: '下一个分支',
          ),
        ],
        if (widget.onContinue != null)
          TextButton.icon(
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              foregroundColor: magic.accentGold,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: widget.onContinue,
            icon: const Icon(Icons.fast_forward_rounded, size: 15),
            label: const Text('继续', style: TextStyle(fontSize: 12)),
          ),
        TextButton.icon(
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            foregroundColor: magic.accentGold,
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          onPressed: widget.onRegenerate,
          icon: const Icon(Icons.refresh, size: 15),
          label: const Text('重生成', style: TextStyle(fontSize: 12)),
        ),
      ],
    );
  }
}
