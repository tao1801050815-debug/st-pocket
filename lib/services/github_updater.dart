import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

class GithubReleaseInfo {
  final String tagName;
  final String body;
  final String htmlUrl;
  final String? apkDownloadUrl;
  final String? ipaDownloadUrl;

  const GithubReleaseInfo({
    required this.tagName,
    required this.body,
    required this.htmlUrl,
    this.apkDownloadUrl,
    this.ipaDownloadUrl,
  });

  /// 按当前运行平台返回最匹配的安装包下载链接（iOS 优先 IPA，Android 优先 APK）。
  String preferredDownloadUrl({bool? isIosOverride}) {
    final isIos = isIosOverride ?? Platform.isIOS;
    if (isIos) {
      return ipaDownloadUrl ?? htmlUrl;
    }
    return apkDownloadUrl ?? htmlUrl;
  }

  String platformAssetLabel({bool? isIosOverride}) {
    final isIos = isIosOverride ?? Platform.isIOS;
    if (isIos) {
      return ipaDownloadUrl != null ? 'iOS IPA 安装包' : 'Release 发布页';
    }
    return apkDownloadUrl != null ? 'Android APK 安装包' : 'Release 发布页';
  }
}

class GithubUpdater {
  static const String currentVersion = '1.2.1';

  static String _normalizeVersion(String raw) {
    final s = raw.trim().toLowerCase();
    return s.startsWith('v') ? s.substring(1) : s;
  }

  static bool isNewer(String remoteTag, String localVersion) {
    final rParts = _normalizeVersion(remoteTag)
        .split('.')
        .map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
    final lParts = _normalizeVersion(localVersion)
        .split('.')
        .map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
    final maxLen = rParts.length > lParts.length ? rParts.length : lParts.length;
    for (var i = 0; i < maxLen; i++) {
      final r = i < rParts.length ? rParts[i] : 0;
      final l = i < lParts.length ? lParts[i] : 0;
      if (r != l) return r > l;
    }
    return false;
  }

  static Future<GithubReleaseInfo> fetchLatestRelease(String repo) async {
    final cleaned = repo.trim().replaceAll(RegExp(r'^https?://github\.com/'), '');
    if (!cleaned.contains('/')) {
      throw const FormatException('仓库格式应为 用户名/仓库名，例如 alice/st-pocket');
    }
    final uri = Uri.parse('https://api.github.com/repos/$cleaned/releases/latest');
    final resp = await http.get(
      uri,
      headers: const {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'ST-Pocket-App',
      },
    ).timeout(const Duration(seconds: 15));

    if (resp.statusCode == 404) {
      throw const FormatException('未找到 Release 版本，请确认仓库已推送 v* 标签发布过 Release');
    }
    if (resp.statusCode != 200) {
      throw FormatException('GitHub API 请求失败（HTTP ${resp.statusCode}）');
    }

    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    String? apkUrl;
    String? ipaUrl;
    final assets = data['assets'];
    if (assets is List) {
      for (final a in assets.whereType<Map>()) {
        final name = (a['name'] ?? '').toString().toLowerCase();
        final url = (a['browser_download_url'] ?? '').toString();
        if (name.endsWith('.apk') && url.isNotEmpty) {
          apkUrl = url;
        } else if (name.endsWith('.ipa') && url.isNotEmpty) {
          ipaUrl = url;
        }
      }
    }

    return GithubReleaseInfo(
      tagName: (data['tag_name'] ?? '').toString(),
      body: (data['body'] ?? '').toString(),
      htmlUrl: (data['html_url'] ?? '').toString(),
      apkDownloadUrl: apkUrl,
      ipaDownloadUrl: ipaUrl,
    );
  }

  /// 统一的平台感知更新弹窗（Android 支持应用内直下+安装，iOS 支持一键唤起全能签/巨魔/Safari）。
  static Future<void> showUpdateDialog(
    BuildContext context, {
    required GithubReleaseInfo info,
    required bool hasUpdate,
    VoidCallback? onIgnoreVersion,
  }) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _UpdateDialog(
        info: info,
        hasUpdate: hasUpdate,
        onIgnoreVersion: onIgnoreVersion,
      ),
    );
  }
}

class _UpdateDialog extends StatefulWidget {
  final GithubReleaseInfo info;
  final bool hasUpdate;
  final VoidCallback? onIgnoreVersion;

  const _UpdateDialog({
    required this.info,
    required this.hasUpdate,
    this.onIgnoreVersion,
  });

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _downloading = false;
  double? _progress;
  String _statusText = '';
  http.Client? _downloadClient;

  @override
  void dispose() {
    _downloadClient?.close();
    super.dispose();
  }

  Future<void> _downloadAndInstallApk() async {
    final url = widget.info.apkDownloadUrl;
    if (url == null || url.isEmpty) {
      await _openExternal(widget.info.htmlUrl);
      return;
    }

    setState(() {
      _downloading = true;
      _progress = 0;
      _statusText = '正在连接下载服务器...';
    });

    final client = http.Client();
    _downloadClient = client;
    IOSink? sink;

    try {
      final request = http.Request('GET', Uri.parse(url));
      final response =
          await client.send(request).timeout(const Duration(seconds: 30));

      if (response.statusCode != 200) {
        throw Exception('下载失败（HTTP ${response.statusCode}）');
      }

      final total = response.contentLength ?? 0;
      final tmpDir = await getTemporaryDirectory();
      final safeTag = widget.info.tagName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final apkFile = File('${tmpDir.path}/ST-Pocket-$safeTag.apk');
      if (await apkFile.exists()) {
        await apkFile.delete();
      }

      sink = apkFile.openWrite();
      var received = 0;

      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (mounted) {
          final mb = (received / (1024 * 1024)).toStringAsFixed(1);
          final totalMb =
              total > 0 ? '/${(total / (1024 * 1024)).toStringAsFixed(1)} MB' : ' MB';
          setState(() {
            _progress = total > 0 ? (received / total).clamp(0.0, 1.0) : null;
            _statusText = '正在下载：$mb$totalMb';
          });
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;

      if (mounted) {
        setState(() {
          _progress = 1.0;
          _statusText = '下载完成，正在拉起系统安装器...';
        });
      }

      final result = await OpenFilex.open(
        apkFile.path,
        type: 'application/vnd.android.package-archive',
      );
      if (mounted && result.type != ResultType.done) {
        setState(() {
          _downloading = false;
          _statusText = '拉起安装失败（${result.message}），可尝试用浏览器打开下载';
        });
      } else if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
      await sink?.close();
      if (mounted) {
        setState(() {
          _downloading = false;
          _statusText = '下载失败：$e';
        });
      }
    } finally {
      client.close();
      if (identical(_downloadClient, client)) {
        _downloadClient = null;
      }
    }
  }

  Future<void> _openExternal(String url) async {
    final uri = Uri.parse(url);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      await Clipboard.setData(ClipboardData(text: url));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('无法直接唤起应用，已复制链接到剪贴板')),
        );
      }
    }
  }

  Future<void> _openEsign() async {
    final esignUri = Uri.parse('esign://');
    if (await canLaunchUrl(esignUri)) {
      await launchUrl(esignUri, mode: LaunchMode.externalApplication);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已唤起全能签，请在软件源中下拉刷新一键覆盖更新')),
        );
      }
    } else {
      await _openExternal(widget.info.preferredDownloadUrl());
    }
  }

  Future<void> _openTrollStore() async {
    final ipaUrl = widget.info.ipaDownloadUrl;
    if (ipaUrl == null) {
      await _openExternal(widget.info.htmlUrl);
      return;
    }
    final trollUri = Uri.parse(
      'apple-magnifier://install?url=${Uri.encodeComponent(ipaUrl)}',
    );
    if (await canLaunchUrl(trollUri)) {
      await launchUrl(trollUri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('未检测到巨魔（TrollStore），正在用浏览器下载 IPA')),
      );
      await _openExternal(ipaUrl);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    final isAndroid = Platform.isAndroid;
    final isIos = Platform.isIOS;
    final downloadUrl = info.preferredDownloadUrl();
    final assetLabel = info.platformAssetLabel();

    return AlertDialog(
      title: Text(widget.hasUpdate ? '发现新版本 ${info.tagName}' : '当前已是最新版'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '当前版本：v${GithubUpdater.currentVersion}\n'
              '最新版本：${info.tagName}\n'
              '当前平台：$assetLabel',
            ),
            if (info.body.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                info.body.trim(),
                style: const TextStyle(fontSize: 12.5, height: 1.45),
              ),
            ],
            if (_downloading || _statusText.isNotEmpty) ...[
              const SizedBox(height: 14),
              if (_downloading)
                LinearProgressIndicator(value: _progress),
              if (_statusText.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  _statusText,
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ],
          ],
        ),
      ),
      actions: [
        if (!_downloading && widget.hasUpdate && widget.onIgnoreVersion != null)
          TextButton(
            onPressed: () {
              widget.onIgnoreVersion!();
              Navigator.pop(context);
            },
            child: const Text('忽略此版'),
          ),
        if (!_downloading)
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: downloadUrl));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('已复制 $assetLabel 链接')),
              );
            },
            child: const Text('复制链接'),
          ),
        if (isIos && !_downloading) ...[
          TextButton(
            onPressed: _openTrollStore,
            child: const Text('巨魔安装'),
          ),
          TextButton(
            onPressed: _openEsign,
            child: const Text('全能签更新'),
          ),
          FilledButton(
            onPressed: () => _openExternal(downloadUrl),
            child: const Text('下载 IPA'),
          ),
        ] else if (isAndroid) ...[
          if (_downloading)
            TextButton(
              onPressed: () {
                _downloadClient?.close();
                Navigator.pop(context);
              },
              child: const Text('取消下载'),
            )
          else
            FilledButton(
              onPressed: _downloadAndInstallApk,
              child: const Text('立即下载安装'),
            ),
        ] else ...[
          FilledButton(
            onPressed: () => _openExternal(downloadUrl),
            child: const Text('浏览器打开'),
          ),
        ],
        if (!_downloading)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
      ],
    );
  }
}
