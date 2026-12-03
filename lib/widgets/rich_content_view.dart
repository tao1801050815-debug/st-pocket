import 'package:material_ui/material_ui.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_math_fork/flutter_math.dart';

/// 双引擎富文本渲染器：
/// 1. 遇到 `\fcolorbox` / `\colorbox` 修仙/RPG 面板块时，解析为原生自适应手机宽度的精致卡片；
/// 2. 遇到标准 `$$...$$` / `\[...\]` 数学公式时，交由 `flutter_math_fork` 渲染；
/// 3. 其余内容由 `flutter_markdown` 渲染。
class RichContentView extends StatelessWidget {
  final String text;
  final bool enableLatexPanels;
  final Color? textColor;

  const RichContentView({
    super.key,
    required this.text,
    this.enableLatexPanels = true,
    this.textColor,
  });

  static final _blockRegex = RegExp(
    r'(\$\$[\s\S]+?\$\$|\\\[[\s\S]+?\\\]|\\\([\s\S]*?\\f?colorbox[\s\S]*?\\\)|\(\s*\\f?colorbox[\s\S]*?\)\s*(?=\n|$))',
  );

  @override
  Widget build(BuildContext context) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return const SizedBox.shrink();
    }

    if (!enableLatexPanels ||
        (!trimmed.contains(r'$$') &&
            !trimmed.contains(r'\[') &&
            !trimmed.contains('colorbox'))) {
      return _buildMarkdown(context, trimmed);
    }

    final segments = <_ContentSegment>[];
    var cursor = 0;

    for (final match in _blockRegex.allMatches(trimmed)) {
      if (match.start > cursor) {
        final before = trimmed.substring(cursor, match.start).trim();
        if (before.isNotEmpty) {
          segments.add(_ContentSegment.markdown(before));
        }
      }
      final rawBlock = match.group(0) ?? '';
      if (rawBlock.contains('colorbox')) {
        segments.add(_ContentSegment.panel(rawBlock));
      } else {
        segments.add(_ContentSegment.math(rawBlock));
      }
      cursor = match.end;
    }

    if (cursor < trimmed.length) {
      final tail = trimmed.substring(cursor).trim();
      if (tail.isNotEmpty) {
        segments.add(_ContentSegment.markdown(tail));
      }
    }

    if (segments.isEmpty) {
      return _buildMarkdown(context, trimmed);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < segments.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _buildSegment(context, segments[i]),
        ],
      ],
    );
  }

  Widget _buildSegment(BuildContext context, _ContentSegment seg) {
    switch (seg.type) {
      case _SegmentType.markdown:
        return _buildMarkdown(context, seg.raw);
      case _SegmentType.math:
        return _buildMathBlock(context, seg.raw);
      case _SegmentType.panel:
        return _LatexPanelCard(rawTex: seg.raw);
    }
  }

  Widget _buildMarkdown(BuildContext context, String data) {
    final theme = Theme.of(context);
    final color = textColor ?? theme.colorScheme.onSurface;
    final accent = theme.colorScheme.primary;
    return MarkdownBody(
      data: data,
      selectable: true,
      softLineBreak: true,
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: color,
          fontSize: 15,
          height: 1.6,
        ),
        a: TextStyle(
          color: accent,
          decoration: TextDecoration.underline,
          decorationColor: accent.withValues(alpha: 0.7),
        ),
        em: TextStyle(
          color: color.withValues(alpha: 0.88),
          fontStyle: FontStyle.italic,
        ),
        strong: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
        ),
        del: TextStyle(
          color: color.withValues(alpha: 0.65),
          decoration: TextDecoration.lineThrough,
          decorationColor: color.withValues(alpha: 0.65),
        ),
        listBullet: TextStyle(
          color: accent,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          height: 1.6,
        ),
        checkbox: TextStyle(
          color: accent,
          fontSize: 15,
        ),
        h1: TextStyle(
          color: accent,
          fontSize: 21,
          fontWeight: FontWeight.w700,
          height: 1.4,
        ),
        h2: TextStyle(
          color: accent,
          fontSize: 18.5,
          fontWeight: FontWeight.w700,
          height: 1.4,
        ),
        h3: TextStyle(
          color: color,
          fontSize: 16.5,
          fontWeight: FontWeight.w700,
          height: 1.45,
        ),
        h4: TextStyle(
          color: color,
          fontSize: 15.5,
          fontWeight: FontWeight.w700,
          height: 1.45,
        ),
        h5: TextStyle(
          color: color.withValues(alpha: 0.92),
          fontSize: 14.5,
          fontWeight: FontWeight.w700,
        ),
        h6: TextStyle(
          color: color.withValues(alpha: 0.85),
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        tableHead: TextStyle(
          color: accent,
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
        ),
        tableBody: TextStyle(
          color: color,
          fontSize: 13.5,
          height: 1.45,
        ),
        tableBorder: TableBorder.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
          width: 0.8,
        ),
        blockquote: TextStyle(
          color: color.withValues(alpha: 0.88),
          fontSize: 14,
          height: 1.5,
        ),
        blockquoteDecoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          border: Border(
            left: BorderSide(
              color: accent.withValues(alpha: 0.8),
              width: 3,
            ),
          ),
          borderRadius: const BorderRadius.only(
            topRight: Radius.circular(6),
            bottomRight: Radius.circular(6),
          ),
        ),
        code: TextStyle(
          fontFamily: 'monospace',
          fontSize: 13,
          color: accent,
          backgroundColor:
              theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        ),
        codeblockDecoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(10),
        ),
        horizontalRuleDecoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
              width: 1,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMathBlock(BuildContext context, String raw) {
    var inner = raw.trim();
    if (inner.startsWith(r'$$') && inner.endsWith(r'$$')) {
      inner = inner.substring(2, inner.length - 2).trim();
    } else if (inner.startsWith(r'\[') && inner.endsWith(r'\]')) {
      inner = inner.substring(2, inner.length - 2).trim();
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(10),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Math.tex(
          inner,
          textStyle: TextStyle(
            fontSize: 15,
            color: textColor ?? Theme.of(context).colorScheme.onSurface,
          ),
          onErrorFallback: (err) => Text(
            inner,
            style: TextStyle(
              fontSize: 13,
              fontFamily: 'monospace',
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

enum _SegmentType { markdown, math, panel }

class _ContentSegment {
  final _SegmentType type;
  final String raw;

  const _ContentSegment._(this.type, this.raw);
  factory _ContentSegment.markdown(String raw) =>
      _ContentSegment._(_SegmentType.markdown, raw);
  factory _ContentSegment.math(String raw) =>
      _ContentSegment._(_SegmentType.math, raw);
  factory _ContentSegment.panel(String raw) =>
      _ContentSegment._(_SegmentType.panel, raw);
}

/// 将 `\fcolorbox{border}{bg}{...}` / `\colorbox{bg}{...}` 解析为手机端自适应修仙/RPG 面板卡片。
class _LatexPanelCard extends StatelessWidget {
  final String rawTex;

  const _LatexPanelCard({required this.rawTex});

  static Color? _parseColor(String? raw) {
    if (raw == null) return null;
    final s = raw.trim().toLowerCase();
    if (s.startsWith('#')) {
      final hex = s.substring(1);
      if (hex.length == 6) {
        final v = int.tryParse(hex, radix: 16);
        if (v != null) return Color(0xFF000000 | v);
      } else if (hex.length == 3) {
        final r = hex[0] * 2;
        final g = hex[1] * 2;
        final b = hex[2] * 2;
        final v = int.tryParse('$r$g$b', radix: 16);
        if (v != null) return Color(0xFF000000 | v);
      }
    }
    const named = <String, Color>{
      'gold': Color(0xFFD4AF37),
      'yellow': Color(0xFFE6C200),
      'orange': Color(0xFFE68A2E),
      'red': Color(0xFFE05252),
      'crimson': Color(0xFFDC143C),
      'cyan': Color(0xFF38BDF8),
      'teal': Color(0xFF2DD4BF),
      'green': Color(0xFF4ADE80),
      'emerald': Color(0xFF34D399),
      'blue': Color(0xFF60A5FA),
      'purple': Color(0xFFA78BFA),
      'violet': Color(0xFF8B5CF6),
      'white': Color(0xFFF3F4F6),
      'gray': Color(0xFF9CA3AF),
      'grey': Color(0xFF9CA3AF),
      'black': Color(0xFF12151E),
    };
    return named[s];
  }

  static String _cleanTexLine(String input) {
    var s = input;
    // 去掉外层包装命令，保留可读文本
    s = s.replaceAll(RegExp(r'\\begin\{array\}\{[^}]*\}'), '');
    s = s.replaceAll(r'\end{array}', '');
    s = s.replaceAll(RegExp(r'\\scalebox\{[^}]*\}\{'), '');
    s = s.replaceAll(RegExp(r'\\rule\{[^}]*\}\{[^}]*\}'), '───');
    s = s.replaceAll(RegExp(r'\\quad|\\qquad|\\;|\\,|\\:|\\!'), ' ');
    s = s.replaceAll(r'\overline', '');
    s = s.replaceAll(RegExp(r'\\textbf\{([^}]*)\}'), r'**$1**');
    s = s.replaceAll(RegExp(r'\\textit\{([^}]*)\}'), r'*$1*');
    s = s.replaceAll(RegExp(r'\\text\{([^}]*)\}'), r'$1');
    s = s.replaceAll(RegExp(r'\\textcolor\{[^}]*\}\{([^}]*)\}'), r'$1');
    s = s.replaceAll(RegExp(r'\\f?colorbox\{[^}]*\}(?:\{[^}]*\})?\{'), '');
    // 清理残留的配对花括号
    s = s.replaceAll('{', '').replaceAll('}', '');
    s = s.replaceAll(RegExp(r'\\(?![a-zA-Z])'), '');
    return s.trim();
  }

  @override
  Widget build(BuildContext context) {
    final fcolorMatch =
        RegExp(r'\\fcolorbox\{([^}]+)\}\{([^}]+)\}').firstMatch(rawTex);
    final borderColor =
        _parseColor(fcolorMatch?.group(1)) ?? const Color(0xFF64B5F6);
    final parsedBg = _parseColor(fcolorMatch?.group(2));

    // 确保背景在暗色主题下柔和可读
    final bgColor = parsedBg != null
        ? Color.alphaBlend(
            parsedBg.withValues(alpha: 0.22),
            const Color(0xFF151924),
          )
        : const Color(0xFF151924);

    var body = rawTex.trim();
    if (body.startsWith(r'$$') && body.endsWith(r'$$')) {
      body = body.substring(2, body.length - 2);
    } else if (body.startsWith(r'\[') && body.endsWith(r'\]')) {
      body = body.substring(2, body.length - 2);
    } else if (body.startsWith(r'\(') && body.endsWith(r'\)')) {
      body = body.substring(2, body.length - 2);
    } else if (body.startsWith('(') && body.endsWith(')')) {
      body = body.substring(1, body.length - 1);
    }

    final rawLines = body.split(RegExp(r'\\\\|\n'));
    final lines = rawLines
        .map(_cleanTexLine)
        .where((l) => l.isNotEmpty)
        .toList();

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: borderColor.withValues(alpha: 0.75),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: borderColor.withValues(alpha: 0.14),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < lines.length; i++) ...[
            if (lines[i].contains('───'))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Divider(
                  height: 1,
                  color: borderColor.withValues(alpha: 0.35),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2.5),
                child: MarkdownBody(
                  data: lines[i],
                  selectable: true,
                  styleSheet: MarkdownStyleSheet(
                    p: TextStyle(
                      color: i == 0
                          ? borderColor
                          : const Color(0xFFF3F4F6).withValues(alpha: 0.94),
                      fontSize: i == 0 ? 15.5 : 14,
                      fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w400,
                      height: 1.5,
                    ),
                    listBullet: TextStyle(
                      color: borderColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                    em: TextStyle(
                      color: const Color(0xFFF3F4F6).withValues(alpha: 0.85),
                      fontStyle: FontStyle.italic,
                    ),
                    strong: TextStyle(
                      color: borderColor.withValues(alpha: 0.95),
                      fontWeight: FontWeight.w700,
                    ),
                    code: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12.5,
                      color: borderColor,
                      backgroundColor: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
