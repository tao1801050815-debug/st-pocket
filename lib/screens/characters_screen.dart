import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../models/character.dart';
import '../state/app_state.dart';
import '../theme/magic_theme.dart';
import '../widgets/avatar_widget.dart';
import '../widgets/liquid_glass.dart';
import 'chat_screen.dart';

class CharactersScreen extends StatefulWidget {
  final AppState appState;

  const CharactersScreen({super.key, required this.appState});

  @override
  State<CharactersScreen> createState() => _CharactersScreenState();
}

class _CharactersScreenState extends State<CharactersScreen> {
  String _query = '';
  bool _importing = false;

  Future<void> _showImportMenu() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.folder_open_rounded),
              title: const Text('从文件导入角色卡'),
              subtitle: const Text('支持 .png、.json、.txt、.md'),
              onTap: () {
                Navigator.pop(ctx);
                _importCharacterFromFile();
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_note_rounded),
              title: const Text('粘贴文本 / 手动创建角色'),
              subtitle: const Text('直接粘贴设定文本或 JSON 角色卡内容'),
              onTap: () {
                Navigator.pop(ctx);
                _createCharacterFromTextDialog();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _createCharacterFromTextDialog() async {
    final nameCtrl = TextEditingController();
    final contentCtrl = TextEditingController();
    final firstMesCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('粘贴文本创建角色'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: '角色名称（粘贴 JSON 时可留空）',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: contentCtrl,
                minLines: 5,
                maxLines: 10,
                decoration: const InputDecoration(
                  labelText: '角色设定 / 直接粘贴文本或 JSON',
                  alignLabelWithHint: true,
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: firstMesCtrl,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: '开场白（可选）',
                  alignLabelWithHint: true,
                  isDense: true,
                ),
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
            onPressed: () {
              if (contentCtrl.text.trim().isEmpty) return;
              Navigator.pop(ctx, true);
            },
            child: const Text('创建角色'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        final created = await widget.appState.createCharacterFromText(
          name: nameCtrl.text.trim().isEmpty ? '自定义角色' : nameCtrl.text.trim(),
          rawText: contentCtrl.text.trim(),
          firstMes: firstMesCtrl.text.trim(),
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('已创建角色：${created.name}')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('创建失败：$e')),
          );
        }
      }
    }

    nameCtrl.dispose();
    contentCtrl.dispose();
    firstMesCtrl.dispose();
  }

  Future<void> _importCharacterFromFile() async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'json', 'txt', 'md'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final picked = result.files.first;
      final bytes = picked.bytes ??
          (picked.path != null ? await File(picked.path!).readAsBytes() : null);
      if (bytes == null) {
        throw const FormatException('无法读取所选文件内容');
      }

      final imported = await widget.appState.importCharacter(
        bytes: bytes,
        fileName: picked.name,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已导入角色：${imported.name}')),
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

  void _showQuickThemePicker() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return ListenableBuilder(
          listenable: widget.appState,
          builder: (_, _) {
            final activeId = widget.appState.settings.themeId;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '切换魔法典籍主题色',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: MagicThemes.all.map((t) {
                        final selected = t.id == activeId;
                        return GestureDetector(
                          onTap: () {
                            widget.appState.updateSettings(
                              widget.appState.settings.copyWith(themeId: t.id),
                            );
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              color: t.swatchPrimary.withValues(alpha: 0.22),
                              border: Border.all(
                                color: selected
                                    ? t.swatchAccent
                                    : t.swatchAccent.withValues(alpha: 0.35),
                                width: selected ? 2 : 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(
                                      colors: [t.swatchPrimary, t.swatchAccent],
                                    ),
                                    border: Border.all(
                                      color: Colors.white54,
                                      width: 1,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  t.name,
                                  style: TextStyle(
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _bindWorldDialog(StCharacter character) async {
    final books = widget.appState.worldBooks;
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('为「${character.name}」绑定世界书'),
        content: books.isEmpty
            ? const Text('还没有导入世界书，请先切到底部「世界书」标签导入 .json 文件。')
            : SizedBox(
                width: double.maxFinite,
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ListTile(
                      leading: Icon(
                        character.boundWorldName == null
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                      ),
                      title: const Text('不绑定（仅使用全局/内置世界书）'),
                      onTap: () => Navigator.pop(ctx, ''),
                    ),
                    const Divider(height: 1),
                    for (final b in books)
                      ListTile(
                        leading: Icon(
                          character.boundWorldName == b.name
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                        ),
                        title: Text(b.name),
                        subtitle: Text('${b.entries.length} 条设定'),
                        onTap: () => Navigator.pop(ctx, b.name),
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

    if (selected != null) {
      await widget.appState.bindWorldToCharacter(
        character,
        selected.isEmpty ? null : selected,
      );
    }
  }

  Future<void> _confirmDelete(StCharacter character) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除角色卡'),
        content: Text('确定删除「${character.name}」及其聊天记录吗？'),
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
      await widget.appState.deleteCharacter(character);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final magic = widget.appState.magicTheme;
        final all = widget.appState.characters;
        final filtered = _query.trim().isEmpty
            ? all
            : all.where((c) {
                final q = _query.toLowerCase();
                return c.name.toLowerCase().contains(q) ||
                    c.description.toLowerCase().contains(q) ||
                    c.tags.any((t) => t.toLowerCase().contains(q));
              }).toList();

        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            title: const Text('魔法典籍 · 角色'),
            actions: [
              IconButton(
                tooltip: '切换主题色',
                icon: Icon(Icons.palette_outlined, color: magic.accentGold),
                onPressed: _showQuickThemePicker,
              ),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: LiquidGlassCard(
                  theme: magic,
                  borderRadius: BorderRadius.circular(20),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  onTap: _importing ? null : _showImportMenu,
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
                        '导入角色',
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
          body: Column(
            children: [
              if (!widget.appState.settings.isApiReady ||
                  widget.appState.settings.apiKey.trim().isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: LiquidGlass(
                    theme: magic,
                    borderRadius: BorderRadius.circular(14),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.auto_awesome,
                          size: 17,
                          color: magic.accentGold,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '先到底部「设置」页填入 API Key，即可直接开聊',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: magic.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: LiquidGlass(
                  theme: magic,
                  borderRadius: BorderRadius.circular(16),
                  blur: 14,
                  opacity: magic.isLight ? 0.30 : 0.10,
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: '搜索角色名、标签或设定...',
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: magic.accentGold,
                      ),
                      isDense: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          '点击右上角「导入角色」导入 .png / .json / .txt 或粘贴文本建卡',
                          style: TextStyle(color: magic.textSecondary),
                        ),
                      )
                    : ListView.separated(
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 104),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) =>
                            _buildCard(context, filtered[index], magic),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCard(
    BuildContext context,
    StCharacter character,
    MagicThemeSpec magic,
  ) {
    final subtitle = character.creatorNotes.trim().isNotEmpty
        ? character.creatorNotes.trim()
        : (character.description.trim().isNotEmpty
            ? character.description.trim()
            : character.firstMes.trim());

    return LiquidGlassCard(
      theme: magic,
      borderRadius: BorderRadius.circular(18),
      padding: const EdgeInsets.fromLTRB(12, 11, 6, 11),
      onTap: () {
        Navigator.of(context).push(
          MagicPageRoute(
            builder: (_) => ChatScreen(
              appState: widget.appState,
              character: character,
            ),
          ),
        );
      },
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: magic.accentGold.withValues(alpha: 0.6),
                width: 1.2,
              ),
            ),
            child: CharacterAvatar(
              localPath: character.avatarLocalPath,
              fallbackName: character.name,
              radius: 25,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        character.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: magic.textPrimary,
                        ),
                      ),
                    ),
                    if (character.boundWorldName != null ||
                        character.embeddedEntries.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: magic.accentGold.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: magic.accentGold.withValues(alpha: 0.45),
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          character.boundWorldName ?? '内置世界书',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: magic.accentGold,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle.isEmpty
                      ? '轻触翻开对话篇章'
                      : subtitle.replaceAll('\n', ' '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: magic.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: Icon(
              Icons.more_vert_rounded,
              size: 20,
              color: magic.textSecondary,
            ),
            onSelected: (v) {
              if (v == 'world') {
                _bindWorldDialog(character);
              } else if (v == 'delete') {
                _confirmDelete(character);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'world', child: Text('绑定世界书')),
              PopupMenuItem(value: 'delete', child: Text('删除角色')),
            ],
          ),
        ],
      ),
    );
  }
}
