import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../models/api_profile.dart';
import '../models/regex_rule.dart';
import '../models/usage_stats.dart';
import '../services/github_updater.dart';
import '../state/app_state.dart';
import '../theme/magic_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/usage_dialogs.dart';
import 'local_models_screen.dart';

class SettingsScreen extends StatefulWidget {
  final AppState appState;

  const SettingsScreen({super.key, required this.appState});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _tokenPresets = [2048, 4096, 8192, 16384];
  static const _contextPresets = [16384, 32768, 65536, 128000];

  late final TextEditingController _urlCtrl;
  late final TextEditingController _keyCtrl;
  late final TextEditingController _modelCtrl;
  late final TextEditingController _repoCtrl;
  bool _obscureKey = true;
  bool _fetchingModels = false;
  bool _checkingUpdate = false;
  bool _busyBackup = false;

  @override
  void initState() {
    super.initState();
    final s = widget.appState.settings;
    _urlCtrl = TextEditingController(text: s.apiBaseUrl);
    _keyCtrl = TextEditingController(text: s.apiKey);
    _modelCtrl = TextEditingController(text: s.model);
    _repoCtrl = TextEditingController(text: s.githubRepo);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _keyCtrl.dispose();
    _modelCtrl.dispose();
    _repoCtrl.dispose();
    super.dispose();
  }

  void _syncControllersFromSettings() {
    final s = widget.appState.settings;
    _urlCtrl.text = s.apiBaseUrl;
    _keyCtrl.text = s.apiKey;
    _modelCtrl.text = s.model;
    _repoCtrl.text = s.githubRepo;
  }

  Future<void> _saveApiFields() async {
    await widget.appState.updateSettings(
      widget.appState.settings.copyWith(
        apiBaseUrl: _urlCtrl.text.trim(),
        apiKey: _keyCtrl.text.trim(),
        model: _modelCtrl.text.trim(),
      ),
    );
  }

  Future<void> _switchProfile(ApiProfile profile) async {
    await widget.appState.updateSettings(
      widget.appState.settings.copyWith(activeProfileId: profile.id),
    );
    _syncControllersFromSettings();
  }

  Future<void> _addProfileDialog() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('新增 API 配置档'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: '配置名称（如：Gemini中转 / OpenRouter）',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('创建'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty) return;

    final s = widget.appState.settings;
    final created = ApiProfile(
      id: 'prof_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      baseUrl: 'https://api.openai.com/v1',
      model: 'gpt-4o',
    );
    await widget.appState.updateSettings(
      s.copyWith(
        apiProfiles: [...s.apiProfiles, created],
        activeProfileId: created.id,
      ),
    );
    _syncControllersFromSettings();
  }

  Future<void> _deleteCurrentProfile() async {
    final s = widget.appState.settings;
    if (s.apiProfiles.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('至少保留一组 API 配置档')),
      );
      return;
    }
    final remaining =
        s.apiProfiles.where((p) => p.id != s.activeProfile.id).toList();
    await widget.appState.updateSettings(
      s.copyWith(
        apiProfiles: remaining,
        activeProfileId: remaining.first.id,
      ),
    );
    _syncControllersFromSettings();
  }

  Future<void> _applyPreset(ApiProviderPreset preset) async {
    _urlCtrl.text = preset.baseUrl;
    _modelCtrl.text = preset.defaultModel;
    await _saveApiFields();
  }

  Future<void> _fetchAndPickModel() async {
    await _saveApiFields();
    setState(() => _fetchingModels = true);
    try {
      final models = await widget.appState.refreshModels();
      if (!mounted) return;
      if (models.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('接口未返回模型列表，可手动输入模型 ID')),
        );
        return;
      }
      final picked = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('选择模型（共 ${models.length} 个）'),
          content: SizedBox(
            width: double.maxFinite,
            height: 320,
            child: ListView.builder(
              itemCount: models.length,
              itemBuilder: (_, i) => ListTile(
                dense: true,
                title: Text(models[i]),
                onTap: () => Navigator.pop(ctx, models[i]),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
          ],
        ),
      );
      if (picked != null && picked.isNotEmpty) {
        _modelCtrl.text = picked;
        await _saveApiFields();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('拉取模型失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _fetchingModels = false);
    }
  }

  Future<void> _importStPreset() async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (res == null || res.files.isEmpty) return;
      final picked = res.files.first;
      final bytes = picked.bytes ??
          (picked.path != null ? await File(picked.path!).readAsBytes() : null);
      if (bytes == null) return;

      final preset = await widget.appState.importSillyTavernPreset(
        bytes: bytes,
        fileName: picked.name,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '已导入预设「${preset.name}」（提取 ${preset.promptCount} 条系统提示词）',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导入预设失败：$e')),
        );
      }
    }
  }

  Future<void> _addRegexRuleDialog() async {
    final nameCtrl = TextEditingController();
    final patCtrl = TextEditingController();
    final repCtrl = TextEditingController();
    var applyDisplay = true;
    var applyPrompt = false;

    final created = await showDialog<RegexRule>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('新增正则替换规则'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: '规则名称',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: patCtrl,
                  decoration: const InputDecoration(
                    labelText: '匹配正则（支持 /pattern/flags）',
                    hintText: r'<status>[\s\S]*?</status>',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: repCtrl,
                  decoration: const InputDecoration(
                    labelText: '替换为（留空即删除，支持 \$1）',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('应用于界面显示'),
                  value: applyDisplay,
                  onChanged: (v) => setLocal(() => applyDisplay = v ?? true),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('应用于发送给模型的历史'),
                  value: applyPrompt,
                  onChanged: (v) => setLocal(() => applyPrompt = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                if (patCtrl.text.trim().isEmpty) return;
                Navigator.pop(
                  ctx,
                  RegexRule(
                    id: 'rx_${DateTime.now().millisecondsSinceEpoch}',
                    name: nameCtrl.text.trim().isEmpty
                        ? '自定义正则'
                        : nameCtrl.text.trim(),
                    pattern: patCtrl.text.trim(),
                    replacement: repCtrl.text,
                    applyToDisplay: applyDisplay,
                    applyToPrompt: applyPrompt,
                  ),
                );
              },
              child: const Text('添加'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    patCtrl.dispose();
    repCtrl.dispose();

    if (created != null) {
      final s = widget.appState.settings;
      await widget.appState.updateSettings(
        s.copyWith(regexRules: [...s.regexRules, created]),
      );
    }
  }

  Future<void> _importRegexJson() async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (res == null || res.files.isEmpty) return;
      final picked = res.files.first;
      final bytes = picked.bytes ??
          (picked.path != null ? await File(picked.path!).readAsBytes() : null);
      if (bytes == null) return;
      final count = await widget.appState.importRegexRulesJson(bytes);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已导入 $count 条正则规则')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导入正则失败：$e')),
        );
      }
    }
  }

  Future<void> _exportBackup() async {
    if (_busyBackup) return;
    setState(() => _busyBackup = true);
    try {
      final zipBytes = await widget.appState.exportBackupZip();
      final now = DateTime.now();
      String p2(int n) => n.toString().padLeft(2, '0');
      final fileName =
          'st_pocket_backup_${now.year}${p2(now.month)}${p2(now.day)}_${p2(now.hour)}${p2(now.minute)}.zip';
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: '导出 ST Pocket 整机备份',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: ['zip'],
        bytes: zipBytes,
      );
      if (mounted && savedPath != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('备份已导出：$fileName')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导出备份失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  Future<void> _restoreBackup() async {
    if (_busyBackup) return;
    setState(() => _busyBackup = true);
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['zip'],
        withData: true,
      );
      if (res == null || res.files.isEmpty) return;
      final picked = res.files.first;
      final bytes = picked.bytes ??
          (picked.path != null ? await File(picked.path!).readAsBytes() : null);
      if (bytes == null) return;

      await widget.appState.restoreBackupZip(bytes);
      _syncControllersFromSettings();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('整机备份已恢复，所有角色、世界书与聊天记录已同步')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('恢复备份失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  Future<void> _managePersonasDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final s = widget.appState.settings;
          return AlertDialog(
            title: const Text('用户人设管理（Persona）'),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final p in s.personas)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          p.id == s.activePersona.id
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_off_rounded,
                          size: 18,
                        ),
                        title: Text(p.name),
                        subtitle: Text(
                          p.description.trim().isEmpty
                              ? '未填写人设描述（仅替换 {{user}} 称呼）'
                              : p.description.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 17),
                              onPressed: () async {
                                await _editPersonaItemDialog(existing: p);
                                setLocal(() {});
                              },
                            ),
                            if (s.personas.length > 1)
                              IconButton(
                                icon:
                                    const Icon(Icons.delete_outline, size: 17),
                                onPressed: () async {
                                  final next = s.personas
                                      .where((x) => x.id != p.id)
                                      .toList();
                                  await widget.appState.updateSettings(
                                    s.copyWith(
                                      personas: next,
                                      activePersonaId: next.first.id,
                                    ),
                                  );
                                  setLocal(() {});
                                },
                              ),
                          ],
                        ),
                        onTap: () async {
                          await widget.appState.updateSettings(
                            s.copyWith(activePersonaId: p.id),
                          );
                          setLocal(() {});
                        },
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton.icon(
                onPressed: () async {
                  await _editPersonaItemDialog();
                  setLocal(() {});
                },
                icon: const Icon(Icons.add, size: 16),
                label: const Text('新增人设'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('完成'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _editPersonaItemDialog({UserPersona? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? '新增人设' : '编辑人设'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: '人设名称（将替换 {{user}}）',
                  hintText: '例如：散修·历飞宇',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: '人设外貌/性格/背景描述（可选）',
                  hintText: '会自动注入系统提示词，让角色了解你的身份与特点',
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
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (saved == true && nameCtrl.text.trim().isNotEmpty) {
      final s = widget.appState.settings;
      final list = List<UserPersona>.from(s.personas);
      if (existing == null) {
        final created = UserPersona(
          id: 'persona_${DateTime.now().millisecondsSinceEpoch}',
          name: nameCtrl.text.trim(),
          description: descCtrl.text.trim(),
        );
        list.add(created);
        await widget.appState.updateSettings(
          s.copyWith(personas: list, activePersonaId: created.id),
        );
      } else {
        final idx = list.indexWhere((x) => x.id == existing.id);
        if (idx >= 0) {
          list[idx] = existing.copyWith(
            name: nameCtrl.text.trim(),
            description: descCtrl.text.trim(),
          );
          await widget.appState.updateSettings(s.copyWith(personas: list));
        }
      }
    }
    nameCtrl.dispose();
    descCtrl.dispose();
  }

  Future<void> _manageQuickRepliesDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final s = widget.appState.settings;
          return AlertDialog(
            title: const Text('快捷回复按钮管理'),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (s.quickReplies.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('暂无快捷回复按钮'),
                      ),
                    for (var i = 0; i < s.quickReplies.length; i++)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(s.quickReplies[i].label),
                        subtitle: Text(
                          '${s.quickReplies[i].autoSend ? "[直发]" : "[填入]"} ${s.quickReplies[i].content}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, size: 17),
                          onPressed: () async {
                            final next =
                                List<QuickReplyItem>.from(s.quickReplies)
                                  ..removeAt(i);
                            await widget.appState.updateSettings(
                              s.copyWith(quickReplies: next),
                            );
                            setLocal(() {});
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton.icon(
                onPressed: () async {
                  await _addQuickReplyDialog();
                  setLocal(() {});
                },
                icon: const Icon(Icons.add, size: 16),
                label: const Text('新增按钮'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('完成'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _addQuickReplyDialog() async {
    final labelCtrl = TextEditingController();
    final contentCtrl = TextEditingController();
    var autoSend = true;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('新增快捷回复'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(
                  labelText: '按钮标题（如：查看背包）',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: contentCtrl,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: '发送或填入的内容',
                  isDense: true,
                ),
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('点击后直接发送（取消则仅填入输入框）'),
                value: autoSend,
                onChanged: (v) => setLocal(() => autoSend = v ?? true),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('添加'),
            ),
          ],
        ),
      ),
    );

    if (saved == true &&
        labelCtrl.text.trim().isNotEmpty &&
        contentCtrl.text.trim().isNotEmpty) {
      final s = widget.appState.settings;
      final item = QuickReplyItem(
        id: 'qr_${DateTime.now().millisecondsSinceEpoch}',
        label: labelCtrl.text.trim(),
        content: contentCtrl.text.trim(),
        autoSend: autoSend,
      );
      await widget.appState.updateSettings(
        s.copyWith(quickReplies: [...s.quickReplies, item]),
      );
    }
    labelCtrl.dispose();
    contentCtrl.dispose();
  }

  Future<void> _checkGithubUpdate() async {
    final repo = _repoCtrl.text.trim();
    await widget.appState.updateSettings(
      widget.appState.settings.copyWith(githubRepo: repo),
    );
    if (repo.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('请先填写 GitHub 仓库名，例如 用户名/st-pocket')),
        );
      }
      return;
    }

    setState(() => _checkingUpdate = true);
    try {
      final info = await GithubUpdater.fetchLatestRelease(repo);
      if (!mounted) return;
      final hasUpdate =
          GithubUpdater.isNewer(info.tagName, GithubUpdater.currentVersion);
      await GithubUpdater.showUpdateDialog(
        context,
        info: info,
        hasUpdate: hasUpdate,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('检查更新失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final s = widget.appState.settings;
        final magic = widget.appState.magicTheme;

        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            title: const Text('魔法工坊 · 设置'),
          ),
          body: ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
            children: [
              _sectionTitle(magic, '魔法典籍主题色'),
              LiquidGlass(
                theme: magic,
                borderRadius: BorderRadius.circular(18),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '当前：${magic.name}（${magic.subtitle}）',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: magic.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: MagicThemes.all.map((t) {
                        final selected = t.id == s.themeId;
                        return GestureDetector(
                          onTap: () => widget.appState.updateSettings(
                            s.copyWith(themeId: t.id),
                          ),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              color: selected
                                  ? t.swatchAccent.withValues(alpha: 0.25)
                                  : magic.glassTint.withValues(
                                      alpha: magic.isLight ? 0.25 : 0.06,
                                    ),
                              border: Border.all(
                                color: selected
                                    ? t.swatchAccent
                                    : magic.glassBorder.withValues(alpha: 0.28),
                                width: selected ? 1.6 : 1,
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
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    border: Border.all(
                                      color: Colors.white60,
                                      width: 1,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  t.name,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: magic.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    Divider(
                      height: 1,
                      color: magic.glassBorder.withValues(alpha: 0.22),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text('背景微动效（魔法阵旋转）'),
                      subtitle: const Text(
                        '默认关闭以零重绘省电降温；开启后背景星象阵缓慢旋转',
                        style: TextStyle(fontSize: 11.5),
                      ),
                      value: s.enableBackgroundAnimation,
                      onChanged: (v) => widget.appState.updateSettings(
                        s.copyWith(enableBackgroundAnimation: v),
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text('悬浮栏毛玻璃模糊'),
                      subtitle: const Text(
                        '仅作用于顶部计价栏/输入框/底栏；关闭后彻底零模糊极致省电',
                        style: TextStyle(fontSize: 11.5),
                      ),
                      value: s.enableBlurEffects,
                      onChanged: (v) => widget.appState.updateSettings(
                        s.copyWith(enableBlurEffects: v),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _sectionTitle(magic, '多组 API 配置档（无需电脑）'),
              LiquidGlass(
                theme: magic,
                borderRadius: BorderRadius.circular(18),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ...s.apiProfiles.map((p) {
                          final selected = p.id == s.activeProfile.id;
                          return ChoiceChip(
                            label: Text(p.name),
                            selected: selected,
                            onSelected: (_) => _switchProfile(p),
                          );
                        }),
                        ActionChip(
                          avatar: Icon(
                            Icons.add,
                            size: 16,
                            color: magic.accentGold,
                          ),
                          label: const Text('新增配置'),
                          onPressed: _addProfileDialog,
                        ),
                        if (s.apiProfiles.length > 1)
                          ActionChip(
                            avatar: const Icon(Icons.delete_outline, size: 16),
                            label: const Text('删除当前'),
                            onPressed: _deleteCurrentProfile,
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<ApiEngineType>(
                      segments: const [
                        ButtonSegment(
                          value: ApiEngineType.cloud,
                          icon: Icon(Icons.cloud_outlined, size: 16),
                          label: Text('云端 API'),
                        ),
                        ButtonSegment(
                          value: ApiEngineType.local,
                          icon: Icon(Icons.bolt_rounded, size: 16),
                          label: Text('本地离线 GGUF'),
                        ),
                      ],
                      selected: {s.activeProfile.engineType},
                      onSelectionChanged: (sel) async {
                        final nextType = sel.first;
                        final updated = s.activeProfile.copyWith(
                          engineType: nextType,
                        );
                        await widget.appState.updateSettings(
                          s.updateActiveProfile(updated),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    if (s.activeProfile.isLocal) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: magic.accentGold
                              .withValues(alpha: magic.isLight ? 0.1 : 0.08),
                          border: Border.all(
                            color: magic.accentGold.withValues(alpha: 0.34),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '当前本地模型：${s.activeProfile.displayModelName}',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: magic.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '离线基于 llama.cpp（iOS Metal / Android Vulkan）运行，完全免费不扣 API 余额。',
                              style: TextStyle(
                                fontSize: 11.5,
                                height: 1.4,
                                color: magic.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.tonalIcon(
                                onPressed: () => Navigator.push(
                                  context,
                                  MagicPageRoute(
                                    builder: (_) => LocalModelsScreen(
                                      appState: widget.appState,
                                    ),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.memory_rounded,
                                  size: 18,
                                ),
                                label: const Text('管理 / 下载 / 导入本地 GGUF 模型'),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '本地上下文：',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: magic.textSecondary,
                                  ),
                                ),
                                for (final ctxSize in const [2048, 4096, 8192])
                                  ChoiceChip(
                                    label: Text('${ctxSize ~/ 1024}K'),
                                    selected:
                                        s.activeProfile.localContextSize ==
                                            ctxSize,
                                    onSelected: (_) =>
                                        widget.appState.updateSettings(
                                      s.updateActiveProfile(
                                        s.activeProfile.copyWith(
                                          localContextSize: ctxSize,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '硬件加速：',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: magic.textSecondary,
                                  ),
                                ),
                                ChoiceChip(
                                  label: const Text('GPU 全开（推荐）'),
                                  selected: s.activeProfile.localGpuLayers != 0,
                                  onSelected: (_) =>
                                      widget.appState.updateSettings(
                                    s.updateActiveProfile(
                                      s.activeProfile
                                          .copyWith(localGpuLayers: -1),
                                    ),
                                  ),
                                ),
                                ChoiceChip(
                                  label: const Text('仅 CPU（低显存兜底）'),
                                  selected: s.activeProfile.localGpuLayers == 0,
                                  onSelected: (_) =>
                                      widget.appState.updateSettings(
                                    s.updateActiveProfile(
                                      s.activeProfile
                                          .copyWith(localGpuLayers: 0),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: AppSettings.presets.map((p) {
                          return ActionChip(
                            label: Text(
                              p.label,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            onPressed: () => _applyPreset(p),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _urlCtrl,
                        onChanged: (_) => _saveApiFields(),
                        decoration: const InputDecoration(
                          labelText: 'API Base URL（OpenAI 兼容）',
                          hintText: 'https://api.deepseek.com/v1',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _keyCtrl,
                        obscureText: _obscureKey,
                        onChanged: (_) => _saveApiFields(),
                        decoration: InputDecoration(
                          labelText: 'API Key',
                          hintText: 'sk-...',
                          isDense: true,
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureKey
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 18,
                            ),
                            onPressed: () =>
                                setState(() => _obscureKey = !_obscureKey),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _modelCtrl,
                              onChanged: (_) => _saveApiFields(),
                              decoration: const InputDecoration(
                                labelText: '模型名称（Model ID）',
                                hintText: 'deepseek-chat / gemini-2.5-pro',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonal(
                            onPressed:
                                _fetchingModels ? null : _fetchAndPickModel,
                            child: _fetchingModels
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('拉取列表'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Divider(
                        height: 1,
                        color: magic.glassBorder.withValues(alpha: 0.22),
                      ),
                      const SizedBox(height: 12),
                      _buildUsageBalanceCard(magic, s),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _sectionTitle(magic, 'SillyTavern 预设 & 生成参数'),
              LiquidGlass(
                theme: magic,
                borderRadius: BorderRadius.circular(18),
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        Icons.description_outlined,
                        color: magic.accentGold,
                      ),
                      title: Text(
                        s.activePreset != null
                            ? '当前预设：${s.activePreset!.name}'
                            : '导入 SillyTavern 预设（.json）',
                      ),
                      subtitle: Text(
                        s.activePreset != null
                            ? '已载入 ${s.activePreset!.promptCount} 条系统提示词'
                            : '自动读取社区预设中的提示词、温度与长度参数',
                        style: TextStyle(fontSize: 12, color: magic.textSecondary),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (s.activePreset != null)
                            IconButton(
                              tooltip: '清除预设',
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () => widget.appState.updateSettings(
                                s.copyWith(clearActivePreset: true),
                              ),
                            ),
                          FilledButton.tonal(
                            onPressed: _importStPreset,
                            child: const Text('导入'),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: magic.glassBorder.withValues(alpha: 0.2),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '最大回复长度（Max Tokens：${s.maxTokens}）',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: magic.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '推理模型或修仙面板建议 4096 / 8192，避免思考过程被截断',
                            style: TextStyle(
                              fontSize: 12,
                              color: magic.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            children: _tokenPresets.map((v) {
                              return ChoiceChip(
                                label: Text('$v'),
                                selected: s.maxTokens == v,
                                onSelected: (_) =>
                                    widget.appState.updateSettings(
                                  s.copyWith(maxTokens: v),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: magic.glassBorder.withValues(alpha: 0.2),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '上下文长度（Context：${s.maxContext}）',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: magic.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            children: _contextPresets.map((v) {
                              return ChoiceChip(
                                label: Text('${v ~/ 1024}K'),
                                selected: s.maxContext == v,
                                onSelected: (_) =>
                                    widget.appState.updateSettings(
                                  s.copyWith(maxContext: v),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: magic.glassBorder.withValues(alpha: 0.2),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '随机度（Temperature）',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: magic.textPrimary,
                                ),
                              ),
                              Text(
                                s.temperature.toStringAsFixed(2),
                                style: TextStyle(color: magic.accentGold),
                              ),
                            ],
                          ),
                          Slider(
                            value: s.temperature.clamp(0.0, 2.0),
                            min: 0.0,
                            max: 2.0,
                            divisions: 40,
                            onChanged: (v) => widget.appState.updateSettings(
                              s.copyWith(temperature: v),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _sectionTitle(magic, '正则替换规则（Regex）'),
              LiquidGlass(
                theme: magic,
                borderRadius: BorderRadius.circular(18),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: _addRegexRuleDialog,
                            icon: const Icon(Icons.add_rounded, size: 17),
                            label: const Text('新增规则'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: _importRegexJson,
                            icon: const Icon(Icons.file_upload_outlined, size: 17),
                            label: const Text('导入 ST 正则'),
                          ),
                        ),
                      ],
                    ),
                    if (s.regexRules.isEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        '暂无正则规则（可用于清洗模型多余标签或美化角色卡排版）',
                        style: TextStyle(
                          fontSize: 12,
                          color: magic.textSecondary,
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 8),
                      for (var i = 0; i < s.regexRules.length; i++)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(s.regexRules[i].name),
                          subtitle: Text(
                            '${s.regexRules[i].pattern} → ${s.regexRules[i].replacement.isEmpty ? "(删除)" : s.regexRules[i].replacement}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: magic.textSecondary,
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Switch(
                                value: s.regexRules[i].enabled,
                                onChanged: (v) {
                                  final list = List<RegexRule>.from(s.regexRules);
                                  list[i] = list[i].copyWith(enabled: v);
                                  widget.appState.updateSettings(
                                    s.copyWith(regexRules: list),
                                  );
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 18),
                                onPressed: () {
                                  final list = List<RegexRule>.from(s.regexRules)
                                    ..removeAt(i);
                                  widget.appState.updateSettings(
                                    s.copyWith(regexRules: list),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _sectionTitle(magic, '阅读与交互体验'),
              LiquidGlass(
                theme: magic,
                borderRadius: BorderRadius.circular(18),
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        Icons.person_outline_rounded,
                        color: magic.accentGold,
                      ),
                      title: const Text('多套用户人设（Persona / {{user}}）'),
                      subtitle: Text(
                        '当前：${s.activePersona.name}（共 ${s.personas.length} 套）',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                      onTap: _managePersonasDialog,
                    ),
                    Divider(
                      height: 1,
                      color: magic.glassBorder.withValues(alpha: 0.2),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '生成时滚动行为',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: magic.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            s.chatScrollMode.description,
                            style: TextStyle(
                              fontSize: 12,
                              color: magic.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: ChatScrollMode.values.map((m) {
                              return ChoiceChip(
                                label: Text(
                                  m.label,
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                selected: s.chatScrollMode == m,
                                onSelected: (_) =>
                                    widget.appState.updateSettings(
                                  s.copyWith(chatScrollMode: m),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: magic.glassBorder.withValues(alpha: 0.2),
                    ),
                    SwitchListTile(
                      title: const Text('聊天页显示快捷回复栏'),
                      subtitle: Text('已配置 ${s.quickReplies.length} 个快捷按钮'),
                      value: s.showQuickReplies,
                      onChanged: (v) => widget.appState.updateSettings(
                        s.copyWith(showQuickReplies: v),
                      ),
                    ),
                    ListTile(
                      dense: true,
                      leading: Icon(
                        Icons.flash_on_rounded,
                        color: magic.accentGold,
                        size: 19,
                      ),
                      title: const Text('管理快捷回复按钮'),
                      trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                      onTap: _manageQuickRepliesDialog,
                    ),
                    Divider(
                      height: 1,
                      color: magic.glassBorder.withValues(alpha: 0.2),
                    ),
                    SwitchListTile(
                      title: const Text('生成完成轻微震动反馈'),
                      value: s.enableHaptics,
                      onChanged: (v) => widget.appState.updateSettings(
                        s.copyWith(enableHaptics: v),
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: magic.glassBorder.withValues(alpha: 0.2),
                    ),
                    SwitchListTile(
                      title: const Text('思维链默认折叠'),
                      subtitle: const Text('收起思考过程，点击卡片随时展开'),
                      value: s.collapseThinkingByDefault,
                      onChanged: (v) => widget.appState.updateSettings(
                        s.copyWith(collapseThinkingByDefault: v),
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: magic.glassBorder.withValues(alpha: 0.2),
                    ),
                    SwitchListTile(
                      title: const Text('LaTeX / 修仙面板原生美化'),
                      subtitle: const Text('将 \\fcolorbox 面板自适应渲染为手机卡片'),
                      value: s.enableLatexPanels,
                      onChanged: (v) => widget.appState.updateSettings(
                        s.copyWith(enableLatexPanels: v),
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: magic.glassBorder.withValues(alpha: 0.2),
                    ),
                    SwitchListTile(
                      title: const Text('流式输出（打字机效果）'),
                      value: s.enableStreaming,
                      onChanged: (v) => widget.appState.updateSettings(
                        s.copyWith(enableStreaming: v),
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: magic.glassBorder.withValues(alpha: 0.2),
                    ),
                    SwitchListTile(
                      title: const Text('聊天页显示 Token 与余额条'),
                      subtitle: const Text('顶部实时展示消耗 Token、估算费用与 API 余额'),
                      value: s.showUsageBar,
                      onChanged: (v) => widget.appState.updateSettings(
                        s.copyWith(showUsageBar: v),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _sectionTitle(magic, '整机数据备份 & GitHub 更新'),
              LiquidGlass(
                theme: magic,
                borderRadius: BorderRadius.circular(18),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: _busyBackup ? null : _exportBackup,
                            icon: const Icon(Icons.archive_outlined, size: 18),
                            label: const Text('导出 ZIP 备份'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: _busyBackup ? null : _restoreBackup,
                            icon: const Icon(Icons.unarchive_outlined, size: 18),
                            label: const Text('从 ZIP 恢复'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Divider(
                      height: 1,
                      color: magic.glassBorder.withValues(alpha: 0.2),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '当前版本：v${GithubUpdater.currentVersion}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: magic.textSecondary,
                      ),
                    ),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('启动时自动检查更新'),
                      subtitle: const Text('有新版本时自动弹窗，按系统匹配 iOS IPA / Android APK'),
                      value: s.autoCheckUpdate,
                      onChanged: (v) => widget.appState.updateSettings(
                        s.copyWith(autoCheckUpdate: v),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _repoCtrl,
                            onChanged: (v) => widget.appState.updateSettings(
                              s.copyWith(githubRepo: v.trim()),
                            ),
                            decoration: const InputDecoration(
                              labelText: 'GitHub 仓库（用户名/仓库名）',
                              hintText: 'username/st-pocket',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonal(
                          onPressed:
                              _checkingUpdate ? null : _checkGithubUpdate,
                          child: _checkingUpdate
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('检查更新'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildUsageBalanceCard(MagicThemeSpec magic, AppSettings s) {
    final stats = widget.appState.currentProfileUsage;
    final balance = widget.appState.currentProfileBalance;
    final price = ModelPricingCatalog.resolve(s.activeProfile);
    final refreshing = widget.appState.refreshingBalance;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: magic.accentGold.withValues(alpha: magic.isLight ? 0.1 : 0.08),
        border: Border.all(
          color: magic.accentGold.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.account_balance_wallet_outlined,
                size: 16,
                color: magic.accentGold,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  balance == null
                      ? 'API 余额与消耗统计'
                      : '${balance.providerLabel} · ${balance.shortDisplay}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: magic.textPrimary,
                  ),
                ),
              ),
              FilledButton.tonal(
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: refreshing
                    ? null
                    : () async {
                        await _saveApiFields();
                        try {
                          final info =
                              await widget.appState.refreshCurrentBalance();
                          if (mounted && !info.supported) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(info.message)),
                            );
                          }
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('查询余额失败：$e')),
                            );
                          }
                        }
                      },
                child: refreshing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('刷新余额', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          if (balance != null && balance.message.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              balance.message,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.35,
                color: magic.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  '累计消耗：${ModelPricingCatalog.formatTokens(stats.totalTokens)} tok · ${ModelPricingCatalog.formatMoney(stats.totalCost, stats.currency)}（${stats.requestCount} 次）\n'
                  '当前计费：${price.label}（${price.currency}${price.inputPerMillion}/${price.outputPerMillion} 每1M）',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: magic.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ActionChip(
                avatar: Icon(
                  Icons.tune_rounded,
                  size: 15,
                  color: magic.accentGold,
                ),
                label: const Text('单价 / 手动预算', style: TextStyle(fontSize: 11.5)),
                onPressed: () =>
                    showPricingBudgetDialog(context, widget.appState),
              ),
              if (stats.requestCount > 0)
                ActionChip(
                  avatar: const Icon(Icons.restart_alt_rounded, size: 15),
                  label: const Text('清零累计', style: TextStyle(fontSize: 11.5)),
                  onPressed: () => widget.appState.resetCurrentProfileUsage(),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(MagicThemeSpec magic, String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: magic.accentGold,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
