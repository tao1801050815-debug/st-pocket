import 'dart:convert';
import 'package:http/http.dart' as http;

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
}

class GithubUpdater {
  static const String currentVersion = '1.1.0';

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
}
