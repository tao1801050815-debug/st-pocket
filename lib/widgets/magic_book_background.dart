import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../theme/magic_theme.dart';

/// 哈利波特魔法书风格动态矢量背景：
/// - 典籍渐变底纹 + 边缘暗角（书页质感）
/// - 上下对称鎏金魔法书花纹与四角卷草纹饰
/// - 居中慢速旋转的星象魔法阵与呼吸微光星尘
class MagicBookBackground extends StatefulWidget {
  final MagicThemeSpec theme;
  final Widget child;
  final bool animate;

  const MagicBookBackground({
    super.key,
    required this.theme,
    required this.child,
    this.animate = false,
  });

  @override
  State<MagicBookBackground> createState() => _MagicBookBackgroundState();
}

class _MagicBookBackgroundState extends State<MagicBookBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 48),
    );
    if (widget.animate) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant MagicBookBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate != oldWidget.animate) {
      if (widget.animate) {
        _controller.repeat();
      } else {
        _controller.stop();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: t.bgGradient,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 柔和的中心魔法光晕
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.1),
                  radius: 0.95,
                  colors: [
                    t.ornamentColor.withValues(alpha: t.isLight ? 0.14 : 0.12),
                    t.ornamentSecondary.withValues(
                      alpha: t.isLight ? 0.05 : 0.07,
                    ),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          // 魔法书上下对称花纹、四角卷草与星象魔法阵（默认静态零重绘，开启微动效后慢速旋转）
          IgnorePointer(
            child: RepaintBoundary(
              child: widget.animate
                  ? AnimatedBuilder(
                      animation: _controller,
                      builder: (_, _) => CustomPaint(
                        painter: _MagicBookPainter(
                          theme: t,
                          progress: _controller.value,
                        ),
                      ),
                    )
                  : CustomPaint(
                      painter: _MagicBookPainter(
                        theme: t,
                        progress: 0.0,
                      ),
                    ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

class _MagicBookPainter extends CustomPainter {
  final MagicThemeSpec theme;
  final double progress;

  _MagicBookPainter({
    required this.theme,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final primaryAlpha = theme.isLight ? 0.34 : 0.28;
    final subtleAlpha = theme.isLight ? 0.20 : 0.16;

    final goldPaint = Paint()
      ..color = theme.ornamentColor.withValues(alpha: primaryAlpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..strokeCap = StrokeCap.round;

    final thinPaint = Paint()
      ..color = theme.ornamentColor.withValues(alpha: subtleAlpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    final fillPaint = Paint()
      ..color = theme.ornamentColor.withValues(alpha: subtleAlpha * 0.9)
      ..style = PaintingStyle.fill;

    // 1. 典籍内页细双线边框
    const inset = 10.0;
    final outerRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(inset, inset, size.width - inset * 2, size.height - inset * 2),
      const Radius.circular(18),
    );
    canvas.drawRRect(outerRect, thinPaint);

    // 2. 顶部与底部对称魔法书花纹带
    _drawTopOrBottomFlourish(canvas, size, isTop: true, stroke: goldPaint, fill: fillPaint);
    _drawTopOrBottomFlourish(canvas, size, isTop: false, stroke: goldPaint, fill: fillPaint);

    // 3. 四角卷草角饰
    _drawCornerOrnament(canvas, const Offset(16, 16), 1, 1, goldPaint, fillPaint);
    _drawCornerOrnament(canvas, Offset(size.width - 16, 16), -1, 1, goldPaint, fillPaint);
    _drawCornerOrnament(canvas, Offset(16, size.height - 16), 1, -1, goldPaint, fillPaint);
    _drawCornerOrnament(canvas, Offset(size.width - 16, size.height - 16), -1, -1, goldPaint, fillPaint);

    // 4. 居中缓慢旋转的星象魔法阵
    _drawArcaneCircle(canvas, size, thinPaint, fillPaint);

    // 5. 魔法星尘呼吸微光
    _drawStardust(canvas, size);
  }

  void _drawTopOrBottomFlourish(
    Canvas canvas,
    Size size, {
    required bool isTop,
    required Paint stroke,
    required Paint fill,
  }) {
    final cx = size.width / 2;
    final yBase = isTop ? 26.0 : size.height - 26.0;
    final dir = isTop ? 1.0 : -1.0;

    // 中心菱形魔法宝石
    final diamond = Path()
      ..moveTo(cx, yBase - 6 * dir)
      ..lineTo(cx + 8, yBase + 4 * dir)
      ..lineTo(cx, yBase + 14 * dir)
      ..lineTo(cx - 8, yBase + 4 * dir)
      ..close();
    canvas.drawPath(diamond, stroke);
    canvas.drawCircle(Offset(cx, yBase + 4 * dir), 2.4, fill);

    // 左右对称卷草藤蔓曲线
    final span = math.min(size.width * 0.40, 170.0);
    for (final side in [-1.0, 1.0]) {
      final path = Path()
        ..moveTo(cx + side * 12, yBase + 4 * dir)
        ..cubicTo(
          cx + side * (span * 0.25),
          yBase - 10 * dir,
          cx + side * (span * 0.45),
          yBase + 18 * dir,
          cx + side * (span * 0.72),
          yBase + 2 * dir,
        )
        ..cubicTo(
          cx + side * (span * 0.85),
          yBase - 8 * dir,
          cx + side * (span * 0.96),
          yBase + 10 * dir,
          cx + side * span,
          yBase + 4 * dir,
        );
      canvas.drawPath(path, stroke);

      // 次级回旋花纹
      final curl = Path()
        ..moveTo(cx + side * (span * 0.35), yBase + 6 * dir)
        ..quadraticBezierTo(
          cx + side * (span * 0.48),
          yBase + 24 * dir,
          cx + side * (span * 0.60),
          yBase + 12 * dir,
        );
      canvas.drawPath(curl, stroke);

      // 小星芒点缀
      _drawFourPointStar(
        canvas,
        Offset(cx + side * (span * 0.56), yBase - 4 * dir),
        4.2,
        fill,
      );
      canvas.drawCircle(
        Offset(cx + side * (span + 8), yBase + 4 * dir),
        2.0,
        fill,
      );
    }
  }

  void _drawCornerOrnament(
    Canvas canvas,
    Offset origin,
    double sx,
    double sy,
    Paint stroke,
    Paint fill,
  ) {
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(sx, sy);

    final path = Path()
      ..moveTo(0, 42)
      ..lineTo(0, 8)
      ..quadraticBezierTo(0, 0, 8, 0)
      ..lineTo(42, 0);
    canvas.drawPath(path, stroke);

    final scroll = Path()
      ..moveTo(6, 30)
      ..cubicTo(6, 12, 12, 6, 30, 6)
      ..moveTo(12, 22)
      ..quadraticBezierTo(18, 12, 26, 14);
    canvas.drawPath(scroll, stroke);

    canvas.drawCircle(const Offset(10, 10), 2.2, fill);
    canvas.restore();
  }

  void _drawArcaneCircle(
    Canvas canvas,
    Size size,
    Paint thinPaint,
    Paint fillPaint,
  ) {
    final center = Offset(size.width * 0.5, size.height * 0.48);
    final r = math.min(size.width, size.height) * 0.34;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(progress * math.pi * 2);

    canvas.drawCircle(Offset.zero, r, thinPaint);
    canvas.drawCircle(Offset.zero, r * 0.88, thinPaint);
    canvas.drawCircle(Offset.zero, r * 0.56, thinPaint);

    // 12 宫星象刻度线与符文圆点
    for (var i = 0; i < 12; i++) {
      final angle = (math.pi * 2 / 12) * i;
      final p1 = Offset(math.cos(angle) * r * 0.88, math.sin(angle) * r * 0.88);
      final p2 = Offset(math.cos(angle) * r, math.sin(angle) * r);
      canvas.drawLine(p1, p2, thinPaint);
      if (i % 3 == 0) {
        final dot = Offset(
          math.cos(angle) * r * 0.94,
          math.sin(angle) * r * 0.94,
        );
        canvas.drawCircle(dot, 2.2, fillPaint);
      }
    }

    // 交错六芒星几何线
    for (final offsetAngle in [0.0, math.pi / 3]) {
      final tri = Path();
      for (var i = 0; i < 3; i++) {
        final a = offsetAngle + (math.pi * 2 / 3) * i;
        final pt = Offset(math.cos(a) * r * 0.86, math.sin(a) * r * 0.86);
        if (i == 0) {
          tri.moveTo(pt.dx, pt.dy);
        } else {
          tri.lineTo(pt.dx, pt.dy);
        }
      }
      tri.close();
      canvas.drawPath(tri, thinPaint);
    }

    canvas.restore();
  }

  void _drawStardust(Canvas canvas, Size size) {
    const seeds = <Offset>[
      Offset(0.14, 0.22),
      Offset(0.84, 0.18),
      Offset(0.24, 0.38),
      Offset(0.78, 0.34),
      Offset(0.12, 0.65),
      Offset(0.88, 0.62),
      Offset(0.30, 0.78),
      Offset(0.72, 0.82),
      Offset(0.50, 0.16),
      Offset(0.52, 0.86),
    ];

    for (var i = 0; i < seeds.length; i++) {
      final wave = 0.5 + 0.5 * math.sin((progress * math.pi * 4) + i * 1.1);
      final alpha = (theme.isLight ? 0.18 : 0.14) + wave * 0.24;
      final paint = Paint()
        ..color = theme.ornamentColor.withValues(alpha: alpha)
        ..style = PaintingStyle.fill;
      final pt = Offset(
        seeds[i].dx * size.width,
        seeds[i].dy * size.height + math.sin(progress * math.pi * 2 + i) * 6,
      );
      _drawFourPointStar(canvas, pt, 2.0 + wave * 2.4, paint);
    }
  }

  void _drawFourPointStar(
    Canvas canvas,
    Offset c,
    double r,
    Paint paint,
  ) {
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _MagicBookPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.theme.id != theme.id;
  }
}
