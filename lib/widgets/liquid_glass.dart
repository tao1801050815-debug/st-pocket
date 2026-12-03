import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import '../theme/magic_theme.dart';

/// 高透明度液态玻璃容器（Liquid Glass）：
/// - 实时高斯模糊 BackdropFilter
/// - 左上至右下的斜向液态反光渐变（高透，让底层魔法书花纹清晰透出）
/// - 1px 鎏金/玻璃高光描边与柔和光晕阴影
class LiquidGlass extends StatelessWidget {
  final MagicThemeSpec theme;
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius borderRadius;
  final double blur;
  final double? opacity;
  final Color? tintOverride;
  final BorderSide? borderOverride;

  const LiquidGlass({
    super.key,
    required this.theme,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius = const BorderRadius.all(Radius.circular(18)),
    this.blur = 16,
    this.opacity,
    this.tintOverride,
    this.borderOverride,
  });

  @override
  Widget build(BuildContext context) {
    final baseTint = tintOverride ?? theme.glassTint;
    final topAlpha = opacity ?? (theme.isLight ? 0.34 : 0.14);
    final bottomAlpha = (topAlpha * 0.45).clamp(0.03, 0.35);

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: (theme.isLight ? theme.ornamentColor : Colors.black)
                .withValues(alpha: theme.isLight ? 0.12 : 0.24),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  baseTint.withValues(alpha: topAlpha),
                  baseTint.withValues(alpha: bottomAlpha),
                ],
              ),
              border: Border.fromBorderSide(
                borderOverride ??
                    BorderSide(
                      color: theme.glassBorder.withValues(
                        alpha: theme.isLight ? 0.42 : 0.30,
                      ),
                      width: 1.0,
                    ),
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// 带丝滑按压微缩放回弹效果的液态玻璃可点击卡片
class LiquidGlassCard extends StatefulWidget {
  final MagicThemeSpec theme;
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final BorderRadius borderRadius;
  final double? opacity;
  final Color? tintOverride;

  const LiquidGlassCard({
    super.key,
    required this.theme,
    required this.child,
    this.onTap,
    this.padding,
    this.borderRadius = const BorderRadius.all(Radius.circular(18)),
    this.opacity,
    this.tintOverride,
  });

  @override
  State<LiquidGlassCard> createState() => _LiquidGlassCardState();
}

class _LiquidGlassCardState extends State<LiquidGlassCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: widget.onTap != null ? (_) => setState(() => _pressed = true) : null,
      onTapCancel: widget.onTap != null ? () => setState(() => _pressed = false) : null,
      onTapUp: widget.onTap != null ? (_) => setState(() => _pressed = false) : null,
      child: AnimatedScale(
        scale: _pressed ? 0.975 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: LiquidGlass(
          theme: widget.theme,
          borderRadius: widget.borderRadius,
          opacity: widget.opacity,
          tintOverride: widget.tintOverride,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: widget.borderRadius,
              splashColor: widget.theme.accentGold.withValues(alpha: 0.18),
              highlightColor: widget.theme.accentGold.withValues(alpha: 0.08),
              onTap: widget.onTap,
              child: Padding(
                padding: widget.padding ?? EdgeInsets.zero,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 丝滑淡入+微缩放页面转场路由
class MagicPageRoute<T> extends PageRouteBuilder<T> {
  MagicPageRoute({required WidgetBuilder builder})
      : super(
          transitionDuration: const Duration(milliseconds: 280),
          reverseTransitionDuration: const Duration(milliseconds: 220),
          pageBuilder: (context, animation, secondaryAnimation) =>
              builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
                child: child,
              ),
            );
          },
        );
}
