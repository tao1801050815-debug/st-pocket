import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class RecommendedGgufModel {
  final String id;
  final String name;
  final String quantization;
  final String sizeLabel;
  final String tag;
  final String description;
  final String hfRepo;
  final String fileName;
  final bool recommended;

  const RecommendedGgufModel({
    required this.id,
    required this.name,
    required this.quantization,
    required this.sizeLabel,
    required this.tag,
    required this.description,
    required this.hfRepo,
    required this.fileName,
    this.recommended = false,
  });

  String buildDownloadUrl({required bool useMirror}) {
    final host = useMirror ? 'https://hf-mirror.com' : 'https://huggingface.co';
    return '$host/$hfRepo/resolve/main/$fileName';
  }
}

class InstalledGgufModel {
  final String fileName;
  final String path;
  final int sizeBytes;
  final DateTime modifiedAt;

  const InstalledGgufModel({
    required this.fileName,
    required this.path,
    required this.sizeBytes,
    required this.modifiedAt,
  });

  String get displayName => fileName.endsWith('.gguf')
      ? fileName.substring(0, fileName.length - 5)
      : fileName;

  String get sizeLabel {
    final gb = sizeBytes / (1024 * 1024 * 1024);
    if (gb >= 1.0) return '${gb.toStringAsFixed(2)} GB';
    final mb = sizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }
}

class ModelDownloadProgress {
  final String fileName;
  final int receivedBytes;
  final int totalBytes;
  final double bytesPerSecond;

  const ModelDownloadProgress({
    required this.fileName,
    required this.receivedBytes,
    required this.totalBytes,
    required this.bytesPerSecond,
  });

  double? get fraction =>
      totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : null;

  String get speedLabel {
    final mbps = bytesPerSecond / (1024 * 1024);
    if (mbps >= 1.0) return '${mbps.toStringAsFixed(1)} MB/s';
    final kbps = bytesPerSecond / 1024;
    return '${kbps.toStringAsFixed(0)} KB/s';
  }
}

class LocalModelManager {
  static const recommendedModels = <RecommendedGgufModel>[
    RecommendedGgufModel(
      id: 'qwen3_4b',
      name: 'Qwen3-4B',
      quantization: 'Q4_K_M',
      sizeLabel: '~2.5 GB',
      tag: '推荐甜点 · 中文强',
      description: '8GB+ 手机首选，支持思考模式与中文角色扮演，速度与文笔最均衡',
      hfRepo: 'Qwen/Qwen3-4B-GGUF',
      fileName: 'Qwen3-4B-Q4_K_M.gguf',
      recommended: true,
    ),
    RecommendedGgufModel(
      id: 'qwen3_1_7b',
      name: 'Qwen3-1.7B',
      quantization: 'Q4_K_M',
      sizeLabel: '~1.1 GB',
      tag: '轻量省内存',
      description: '老机型 / 6GB 内存 iPhone 稳跑不闪退，响应极快，适合快速体验',
      hfRepo: 'Qwen/Qwen3-1.7B-GGUF',
      fileName: 'Qwen3-1.7B-Q4_K_M.gguf',
    ),
    RecommendedGgufModel(
      id: 'gemma3_4b',
      name: 'Gemma-3-4B-it',
      quantization: 'Q4_K_M',
      sizeLabel: '~2.5 GB',
      tag: '细腻描写',
      description: 'Google 出品轻量对话模型，叙事自然，多语言及英文角色卡表现优秀',
      hfRepo: 'bartowski/google_gemma-3-4b-it-GGUF',
      fileName: 'google_gemma-3-4b-it-Q4_K_M.gguf',
    ),
  ];

  http.Client? _activeDownloadClient;
  bool _cancelRequested = false;

  Future<Directory> _modelsDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(
      '${docs.path}${Platform.pathSeparator}st_pocket${Platform.pathSeparator}models',
    );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<List<InstalledGgufModel>> listInstalledModels() async {
    final dir = await _modelsDir();
    final result = <InstalledGgufModel>[];
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      if (!entity.path.toLowerCase().endsWith('.gguf')) continue;
      final stat = await entity.stat();
      final name = entity.uri.pathSegments.isNotEmpty
          ? entity.uri.pathSegments.last
          : entity.path.split(Platform.pathSeparator).last;
      result.add(
        InstalledGgufModel(
          fileName: name,
          path: entity.path,
          sizeBytes: stat.size,
          modifiedAt: stat.modified,
        ),
      );
    }
    result.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    return result;
  }

  Future<InstalledGgufModel> importLocalFile({
    required String sourcePath,
    required String fileName,
  }) async {
    final dir = await _modelsDir();
    var safeName = fileName.replaceAll(RegExp(r'[\\/:*?"<>|\r\n]'), '_').trim();
    if (!safeName.toLowerCase().endsWith('.gguf')) {
      safeName = '$safeName.gguf';
    }
    final target = File('${dir.path}${Platform.pathSeparator}$safeName');
    await File(sourcePath).copy(target.path);
    final stat = await target.stat();
    return InstalledGgufModel(
      fileName: safeName,
      path: target.path,
      sizeBytes: stat.size,
      modifiedAt: stat.modified,
    );
  }

  Future<void> deleteModel(String path) async {
    final f = File(path);
    if (await f.exists()) {
      await f.delete();
    }
    final part = File('$path.part');
    if (await part.exists()) {
      await part.delete();
    }
  }

  void cancelActiveDownload() {
    _cancelRequested = true;
    _activeDownloadClient?.close();
    _activeDownloadClient = null;
  }

  /// 支持 HTTP Range 断点续传的 GGUF 模型下载器。
  Future<InstalledGgufModel> downloadModel({
    required String url,
    required String fileName,
    required void Function(ModelDownloadProgress progress) onProgress,
  }) async {
    cancelActiveDownload();
    _cancelRequested = false;

    final dir = await _modelsDir();
    final safeName =
        fileName.replaceAll(RegExp(r'[\\/:*?"<>|\r\n]'), '_').trim();
    final targetFile = File('${dir.path}${Platform.pathSeparator}$safeName');
    final partFile = File('${targetFile.path}.part');

    var existingBytes = 0;
    if (await partFile.exists()) {
      existingBytes = await partFile.length();
    }

    final client = http.Client();
    _activeDownloadClient = client;
    IOSink? sink;

    try {
      final request = http.Request('GET', Uri.parse(url));
      request.headers['User-Agent'] = 'ST-Pocket-App';
      if (existingBytes > 0) {
        request.headers['Range'] = 'bytes=$existingBytes-';
      }

      final response =
          await client.send(request).timeout(const Duration(seconds: 30));

      if (response.statusCode != 200 && response.statusCode != 206) {
        throw Exception('模型下载失败（HTTP ${response.statusCode}）');
      }

      final resuming = response.statusCode == 206 && existingBytes > 0;
      if (!resuming) {
        existingBytes = 0;
      }

      final contentLen = response.contentLength ?? 0;
      final totalBytes =
          contentLen > 0 ? (resuming ? existingBytes + contentLen : contentLen) : 0;

      sink = partFile.openWrite(
        mode: resuming ? FileMode.append : FileMode.write,
      );

      var received = existingBytes;
      var windowBytes = 0;
      final sw = Stopwatch()..start();
      var lastEmitMs = 0;

      await for (final chunk in response.stream) {
        if (_cancelRequested) {
          throw Exception('已取消下载（已保留断点进度，下次可续传）');
        }
        sink.add(chunk);
        received += chunk.length;
        windowBytes += chunk.length;

        final nowMs = sw.elapsedMilliseconds;
        if (nowMs - lastEmitMs >= 250) {
          final elapsedSec = (nowMs - lastEmitMs) / 1000.0;
          final speed = elapsedSec > 0 ? windowBytes / elapsedSec : 0.0;
          onProgress(
            ModelDownloadProgress(
              fileName: safeName,
              receivedBytes: received,
              totalBytes: totalBytes,
              bytesPerSecond: speed,
            ),
          );
          windowBytes = 0;
          lastEmitMs = nowMs;
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;

      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await partFile.rename(targetFile.path);
      final stat = await targetFile.stat();

      onProgress(
        ModelDownloadProgress(
          fileName: safeName,
          receivedBytes: stat.size,
          totalBytes: stat.size,
          bytesPerSecond: 0,
        ),
      );

      return InstalledGgufModel(
        fileName: safeName,
        path: targetFile.path,
        sizeBytes: stat.size,
        modifiedAt: stat.modified,
      );
    } finally {
      await sink?.close();
      client.close();
      if (identical(_activeDownloadClient, client)) {
        _activeDownloadClient = null;
      }
    }
  }
}
