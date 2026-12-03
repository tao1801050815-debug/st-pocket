import 'dart:async';
import 'dart:io';
import 'package:llamadart/llamadart.dart';
import '../models/api_profile.dart';
import 'llm_engine.dart';

/// 本地 GGUF 离线推理引擎（基于 llamadart / llama.cpp，iOS Metal / Android Vulkan & ARM64）。
class LocalLlmClient implements LlmEngine {
  LlamaEngine? _engine;
  String? _loadedModelPath;
  int _loadedContextSize = 0;
  int _loadedGpuLayers = -1;
  bool _loading = false;

  void Function(bool loading, String status)? onLoadingStateChanged;

  bool get isLoadingModel => _loading;
  String? get loadedModelPath => _loadedModelPath;

  Future<void> _ensureModelLoaded(ApiProfile profile) async {
    final modelPath = (profile.localModelPath ?? '').trim();
    if (modelPath.isEmpty) {
      throw LlmApiException('请先在「设置 → 本地模型」下载或导入一个 .gguf 模型文件');
    }
    final file = File(modelPath);
    if (!await file.exists()) {
      throw LlmApiException('本地模型文件不存在，可能已被删除，请重新选择或下载');
    }

    final targetCtx = profile.localContextSize.clamp(1024, 32768);
    final targetGpu = profile.localGpuLayers;

    if (_engine != null &&
        _loadedModelPath == modelPath &&
        _loadedContextSize == targetCtx &&
        _loadedGpuLayers == targetGpu) {
      return;
    }

    _loading = true;
    onLoadingStateChanged?.call(true, '正在将本地模型载入内存（首次约需 3~10 秒）...');
    try {
      await unloadModel();
      final engine = await LlamaEngine.load(
        LlamaModel(ModelSource.path(modelPath)),
        params: ModelParams(
          contextSize: targetCtx,
          gpuLayers: targetGpu,
        ),
      );
      _engine = engine;
      _loadedModelPath = modelPath;
      _loadedContextSize = targetCtx;
      _loadedGpuLayers = targetGpu;
    } catch (e) {
      await unloadModel();
      throw LlmApiException('本地模型加载失败：$e');
    } finally {
      _loading = false;
      onLoadingStateChanged?.call(false, '');
    }
  }

  Future<void> unloadModel() async {
    final prev = _engine;
    _engine = null;
    _loadedModelPath = null;
    _loadedContextSize = 0;
    if (prev != null) {
      try {
        await prev.dispose();
      } catch (_) {}
    }
  }

  @override
  void cancelActiveGeneration() {
    try {
      _engine?.cancelGeneration();
    } catch (_) {}
  }

  static LlamaChatRole _mapRole(String role) {
    switch (role.toLowerCase()) {
      case 'system':
        return LlamaChatRole.system;
      case 'assistant':
        return LlamaChatRole.assistant;
      default:
        return LlamaChatRole.user;
    }
  }

  static StreamChunk mapCompletionChunk(
    LlamaCompletionChunk chunk, {
    double? tokensPerSecond,
  }) {
    String content = '';
    String reasoning = '';
    if (chunk.choices.isNotEmpty) {
      final delta = chunk.choices.first.delta;
      content = delta.content ?? '';
      reasoning = delta.thinking ?? '';
    }
    final usage = chunk.usage;
    return StreamChunk(
      contentDelta: content,
      reasoningDelta: reasoning,
      promptTokens: usage?.promptTokens,
      cachedPromptTokens: usage?.cachedPromptTokens,
      completionTokens: usage?.completionTokens,
      totalTokens: usage?.totalTokens,
      tokensPerSecond: tokensPerSecond,
    );
  }

  @override
  Stream<StreamChunk> streamGenerate({
    required List<Map<String, String>> messages,
    required AppSettings settings,
  }) async* {
    await _ensureModelLoaded(settings.activeProfile);
    final engine = _engine;
    if (engine == null) {
      throw LlmApiException('本地推理引擎未就绪');
    }

    final llamaMessages = messages
        .map(
          (m) => LlamaChatMessage.fromText(
            role: _mapRole(m['role'] ?? 'user'),
            text: m['content'] ?? '',
          ),
        )
        .toList();

    final params = GenerationParams(
      maxTokens: settings.maxTokens.clamp(128, 8192),
      temp: settings.temperature.clamp(0.0, 2.0),
      topP: settings.topP.clamp(0.05, 1.0),
    );

    final sw = Stopwatch()..start();
    var emittedChunks = 0;

    await for (final rawChunk in engine.create(llamaMessages, params: params)) {
      if (rawChunk.choices.isNotEmpty) {
        final d = rawChunk.choices.first.delta;
        if ((d.content?.isNotEmpty ?? false) ||
            (d.thinking?.isNotEmpty ?? false)) {
          emittedChunks++;
        }
      }

      double? tps;
      if (rawChunk.usage != null && sw.elapsedMilliseconds > 0) {
        final comp = rawChunk.usage!.completionTokens;
        if (comp > 0) {
          tps = comp / (sw.elapsedMilliseconds / 1000.0);
        }
      } else if (emittedChunks > 0 && sw.elapsedMilliseconds > 200) {
        tps = emittedChunks / (sw.elapsedMilliseconds / 1000.0);
      }

      final mapped = mapCompletionChunk(rawChunk, tokensPerSecond: tps);
      if (mapped.contentDelta.isNotEmpty ||
          mapped.reasoningDelta.isNotEmpty ||
          mapped.hasUsage) {
        yield mapped;
      }
    }
  }
}
