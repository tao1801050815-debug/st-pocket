import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../models/api_profile.dart';
import '../services/local_model_manager.dart';
import '../state/app_state.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/magic_book_background.dart';

class LocalModelsScreen extends StatefulWidget {
  final AppState appState;

  const LocalModelsScreen({super.key, required this.appState});

  @override
  State<LocalModelsScreen> createState() => _LocalModelsScreenState();
}

class _LocalModelsScreenState extends State<LocalModelsScreen> {
  List<InstalledGgufModel> _installed = const [];
  bool _loadingList = true;
  String? _downloadingId;
  ModelDownloadProgress? _progress;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _refreshList();
  }

  Future<void> _refreshList() async {
    setState(() => _loadingList = true);
    try {
      final list = await widget.appState.modelManager.listInstalledModels();
      if (mounted) setState(() => _installed = list);
    } finally {
      if (mounted) setState(() => _loadingList = false);
    }
  }

  Future<void> _selectModelForActiveProfile(InstalledGgufModel model) async {
    final profile = widget.appState.settings.activeProfile;
    final updated = profile.copyWith(
      engineType: ApiEngineType.local,
      localModelPath: model.path,
      model: model.displayName,
    );
    await widget.appState.updateSettings(
      widget.appState.settings.updateActiveProfile(updated),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已启用本地模型：${model.displayName}')),
      );
    }
  }

  Future<void> _downloadRecommended(RecommendedGgufModel rec) async {
    if (_downloadingId != null) return;
    final url = rec.buildDownloadUrl(
      useMirror: widget.appState.settings.useHfMirror,
    );
    setState(() {
      _downloadingId = rec.id;
      _progress = ModelDownloadProgress(
        fileName: rec.fileName,
        receivedBytes: 0,
        totalBytes: 0,
        bytesPerSecond: 0,
      );
    });

    try {
      final installed = await widget.appState.modelManager.downloadModel(
        url: url,
        fileName: rec.fileName,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      await _refreshList();
      await _selectModelForActiveProfile(installed);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _downloadingId = null;
          _progress = null;
        });
      }
    }
  }

  Future<void> _importLocalGguf() async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: false,
      );
      if (res == null || res.files.isEmpty) return;
      final picked = res.files.first;
      if (picked.path == null) {
        throw Exception('无法读取所选文件路径');
      }
      if (!picked.name.toLowerCase().endsWith('.gguf')) {
        throw Exception('请选择 .gguf 格式的量化模型文件');
      }
      final imported = await widget.appState.modelManager.importLocalFile(
        sourcePath: picked.path!,
        fileName: picked.name,
      );
      await _refreshList();
      await _selectModelForActiveProfile(imported);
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

  Future<void> _deleteModel(InstalledGgufModel model) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除本地模型'),
        content: Text('确定删除「${model.fileName}」（${model.sizeLabel}）以释放空间吗？'),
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

    if (widget.appState.localLlm.loadedModelPath == model.path) {
      await widget.appState.localLlm.unloadModel();
    }
    await widget.appState.modelManager.deleteModel(model.path);
    final profile = widget.appState.settings.activeProfile;
    if (profile.localModelPath == model.path) {
      await widget.appState.updateSettings(
        widget.appState.settings.updateActiveProfile(
          profile.copyWith(clearLocalModelPath: true),
        ),
      );
    }
    await _refreshList();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final s = widget.appState.settings;
        final magic = widget.appState.magicTheme;
        final activePath = s.activeProfile.localModelPath;

        return MagicBookBackground(
          theme: magic,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              title: const Text('本地离线模型（GGUF）'),
              actions: [
                if (widget.appState.localLlm.loadedModelPath != null)
                  TextButton(
                    onPressed: () async {
                      await widget.appState.localLlm.unloadModel();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('已卸载内存中的本地模型')),
                        );
                      }
                      setState(() {});
                    },
                    child: Text(
                      '释放内存',
                      style: TextStyle(color: magic.accentGold, fontSize: 12.5),
                    ),
                  ),
              ],
            ),
            body: ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
              children: [
                LiquidGlass(
                  theme: magic,
                  borderRadius: BorderRadius.circular(18),
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('使用国内镜像源下载（hf-mirror）'),
                        subtitle: const Text(
                          '默认开启以加速国内下载；支持断点续传，随时可取消',
                        ),
                        value: s.useHfMirror,
                        onChanged: (v) => widget.appState.updateSettings(
                          s.copyWith(useHfMirror: v),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '基于 llama.cpp（iOS Metal / Android Vulkan），断网免费运行。建议 6~8GB 内存设备优先选用 1.7B~4B（Q4_K_M）模型。',
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.45,
                          color: magic.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: _importing ? null : _importLocalGguf,
                          icon: _importing
                              ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.folder_open_rounded, size: 18),
                          label: const Text('从手机导入已有 .gguf 模型文件'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _title(magic, '已安装模型（${_installed.length}）'),
                if (_loadingList)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: CircularProgressIndicator(color: magic.accentGold),
                    ),
                  )
                else if (_installed.isEmpty)
                  LiquidGlass(
                    theme: magic,
                    borderRadius: BorderRadius.circular(16),
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      '暂无已安装的本地模型，可在下方推荐列表一键下载，或点击上方导入本地 .gguf 文件。',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: magic.textSecondary,
                        height: 1.5,
                      ),
                    ),
                  )
                else
                  for (final m in _installed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: LiquidGlass(
                        theme: magic,
                        borderRadius: BorderRadius.circular(16),
                        borderOverride: BorderSide(
                          color: activePath == m.path
                              ? magic.accentGold
                              : magic.glassBorder.withValues(alpha: 0.28),
                          width: activePath == m.path ? 1.5 : 1.0,
                        ),
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.displayName,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                      color: magic.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${m.sizeLabel}${activePath == m.path ? " · 当前使用中" : ""}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: activePath == m.path
                                          ? magic.accentGold
                                          : magic.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (activePath != m.path)
                              FilledButton.tonal(
                                onPressed: () =>
                                    _selectModelForActiveProfile(m),
                                child: const Text('使用'),
                              ),
                            IconButton(
                              tooltip: '删除模型',
                              icon: const Icon(Icons.delete_outline, size: 19),
                              onPressed: () => _deleteModel(m),
                            ),
                          ],
                        ),
                      ),
                    ),
                const SizedBox(height: 18),
                _title(magic, '精选手机端推荐模型'),
                for (final rec in LocalModelManager.recommendedModels) ...[
                  _buildRecommendedCard(magic, rec),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildRecommendedCard(
    dynamic magic,
    RecommendedGgufModel rec,
  ) {
    final isDownloading = _downloadingId == rec.id;
    final alreadyInstalled = _installed.any((m) => m.fileName == rec.fileName);
    final prog = isDownloading ? _progress : null;

    return LiquidGlass(
      theme: magic,
      borderRadius: BorderRadius.circular(16),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${rec.name} (${rec.quantization})',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: magic.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: magic.accentGold.withValues(alpha: 0.18),
                  border: Border.all(
                    color: magic.accentGold.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  rec.tag,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: magic.accentGold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            '${rec.sizeLabel} · ${rec.description}',
            style: TextStyle(
              fontSize: 12,
              height: 1.45,
              color: magic.textSecondary,
            ),
          ),
          if (isDownloading && prog != null) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(value: prog.fraction),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  prog.totalBytes > 0
                      ? '${(prog.receivedBytes / (1024 * 1024)).toStringAsFixed(1)} / ${(prog.totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB · ${prog.speedLabel}'
                      : '正在连接下载服务器...',
                  style: TextStyle(fontSize: 11.5, color: magic.textSecondary),
                ),
                TextButton(
                  onPressed: () =>
                      widget.appState.modelManager.cancelActiveDownload(),
                  child: const Text('取消', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonalIcon(
                onPressed: (_downloadingId != null || alreadyInstalled)
                    ? null
                    : () => _downloadRecommended(rec),
                icon: Icon(
                  alreadyInstalled
                      ? Icons.check_circle_outline_rounded
                      : Icons.download_rounded,
                  size: 16,
                ),
                label: Text(alreadyInstalled ? '已安装' : '下载并启用'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _title(dynamic magic, String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: magic.accentGold,
        ),
      ),
    );
  }
}
