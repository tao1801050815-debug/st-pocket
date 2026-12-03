import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../models/world_info.dart';
import '../state/app_state.dart';
import '../widgets/liquid_glass.dart';

class WorldInfoScreen extends StatefulWidget {
  final AppState appState;

  const WorldInfoScreen({super.key, required this.appState});

  @override
  State<WorldInfoScreen> createState() => _WorldInfoScreenState();
}

class _WorldInfoScreenState extends State<WorldInfoScreen> {
  bool _importing = false;

  Future<void> _importWorld() async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final picked = result.files.first;
      final bytes = picked.bytes ??
          (picked.path != null ? await File(picked.path!).readAsBytes() : null);
      if (bytes == null) {
        throw const FormatException('无法读取文件');
      }

      final book = await widget.appState.importWorldBook(
        bytes: bytes,
        fileName: picked.name,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('已导入世界书「${book.name}」（${book.entries.length} 条）'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导入失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _confirmDelete(WorldInfoBook book) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除世界书'),
        content: Text('确定删除「${book.name}」吗？'),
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
    if (ok == true) {
      await widget.appState.deleteWorldBook(book.name);
    }
  }

  void _openBookPreview(BuildContext context, WorldInfoBook book) {
    final magic = widget.appState.magicTheme;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.4,
          maxChildSize: 0.92,
          builder: (_, scrollCtrl) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${book.name}（${book.entries.length} 条）',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.separated(
                    controller: scrollCtrl,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.all(14),
                    itemCount: book.entries.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final e = book.entries[i];
                      final title = e.comment.isNotEmpty
                          ? e.comment
                          : (e.keys.isNotEmpty
                              ? e.keys.join(', ')
                              : '条目 #${e.uid}');
                      return LiquidGlass(
                        theme: magic,
                        borderRadius: BorderRadius.circular(14),
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    title,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      color: magic.textPrimary,
                                    ),
                                  ),
                                ),
                                if (e.constant)
                                  Chip(
                                    label: Text(
                                      '常驻',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: magic.accentGold,
                                      ),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                              ],
                            ),
                            if (e.keys.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                '关键词：${e.keys.join(' / ')}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: magic.accentGold,
                                ),
                              ),
                            ],
                            const SizedBox(height: 6),
                            Text(
                              e.content,
                              maxLines: 6,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.45,
                                color: magic.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final magic = widget.appState.magicTheme;
        final books = widget.appState.worldBooks;
        final globals = widget.appState.settings.globalWorldNames.toSet();

        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            title: const Text('禁书库 · 世界书'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: LiquidGlassCard(
                  theme: magic,
                  borderRadius: BorderRadius.circular(20),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  onTap: _importing ? null : _importWorld,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_importing)
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: magic.accentGold,
                          ),
                        )
                      else
                        Icon(Icons.add_rounded, size: 17, color: magic.accentGold),
                      const SizedBox(width: 4),
                      Text(
                        '导入世界书',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: magic.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          body: books.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: LiquidGlass(
                      theme: magic,
                      borderRadius: BorderRadius.circular(20),
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        '暂无世界书\n点击右上角「导入世界书」选择 .json 文件\n导入后可开启全局生效，或在角色卡菜单里单独绑定',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: magic.textSecondary,
                          height: 1.65,
                        ),
                      ),
                    ),
                  ),
                )
              : ListView.separated(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 104),
                  itemCount: books.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final book = books[index];
                    final isGlobal = globals.contains(book.name);
                    return LiquidGlassCard(
                      theme: magic,
                      borderRadius: BorderRadius.circular(16),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      onTap: () => _openBookPreview(context, book),
                      child: Row(
                        children: [
                          Icon(
                            Icons.menu_book_rounded,
                            color: isGlobal
                                ? magic.accentGold
                                : magic.textSecondary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  book.name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    color: magic.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${book.entries.length} 条设定 · ${isGlobal ? "全局生效中" : "按角色绑定生效"}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: magic.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: isGlobal,
                            onChanged: (_) =>
                                widget.appState.toggleGlobalWorld(book.name),
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.delete_outline,
                              size: 20,
                              color: magic.textSecondary,
                            ),
                            onPressed: () => _confirmDelete(book),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}
