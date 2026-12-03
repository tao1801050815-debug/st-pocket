import 'dart:io';
import 'package:material_ui/material_ui.dart';

class CharacterAvatar extends StatelessWidget {
  final String? localPath;
  final String fallbackName;
  final double radius;

  const CharacterAvatar({
    super.key,
    required this.localPath,
    required this.fallbackName,
    this.radius = 22,
  });

  @override
  Widget build(BuildContext context) {
    final initial = fallbackName.trim().isNotEmpty
        ? fallbackName.trim()[0].toUpperCase()
        : '?';

    if (localPath != null && localPath!.isNotEmpty) {
      final file = File(localPath!);
      if (file.existsSync()) {
        return ClipOval(
          child: Image.file(
            file,
            width: radius * 2,
            height: radius * 2,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _fallback(context, initial),
          ),
        );
      }
    }
    return _fallback(context, initial);
  }

  Widget _fallback(BuildContext context, String initial) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [
            cs.primary.withValues(alpha: 0.78),
            cs.tertiary.withValues(alpha: 0.78),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontSize: radius * 0.85,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
