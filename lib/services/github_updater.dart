import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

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
  static const String currentVersion = '1.1.2';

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

  /// 统一的平台感知更新弹窗（支持自动弹窗与手动检查复用）
  static Future<void> showUpdateDialog(
    BuildContext context, {
    required GithubReleaseInfo info,
    required bool hasUpdate,
    VoidCallback? onIgnoreVersion,
  }) async {
    final downloadUrl = info.preferredDownloadUrl();
    final assetLabel = info.platformAssetLabel();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(hasUpdate ? '发现新版本 ${info.tagName}' : '当前已是最新版'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '当前版本：v$currentVersion\n最新版本：${info.tagName}\n当前平台：$assetLabel',
              ),
              if (info.body.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  info.body.trim(),
                  style: const TextStyle(fontSize: 12.5, height: 1.45),
                ),
              ],
              const SizedBox(height: 10),
              SelectableText(
                downloadUrl,
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          if (hasUpdate && onIgnoreVersion != null)
            TextButton(
              onPressed: () {
                onIgnoreVersion();
                Navigator.pop(ctx);
              },
              child: const Text('忽略此版'),
            ),
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: downloadUrl));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('已复制 $assetLabel 链接，在浏览器打开即可下载更新'),
                ),
              );
            },
            child: Text('复制 $assetLabel 链接'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}
