// Comprobar si hay app o firmware de la pantalla nuevos (publicados en GitHub)
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

const _release = 'https://github.com/izansy05/VESCDisplayApp/releases/download/app';
const _fw = 'https://raw.githubusercontent.com/izansy05/VESCDisplayApp/main/firmware';

class FwInfo {
  final String ver, file, md5;
  final int size;
  FwInfo(this.ver, this.file, this.size, this.md5);
}

class Updates extends ChangeNotifier {
  int appBuild = 0, latestAppBuild = 0;
  String appVersion = '';
  Map<String, FwInfo> firmware = {};
  bool checked = false;

  bool get appUpdate => Platform.isAndroid && latestAppBuild > appBuild && appBuild > 0;

  FwInfo? displayUpdate(String board, String current) {
    final f = firmware[board];
    if (f == null || current.isEmpty) return null;
    return verNum(f.ver) > verNum(current) ? f : null;
  }

  static double verNum(String v) {
    final p = v.split('.');
    return (int.tryParse(p[0]) ?? 0) + (p.length > 1 ? (int.tryParse(p[1]) ?? 0) / 1000 : 0);
  }

  Future<void> check() async {
    try {
      final info = await PackageInfo.fromPlatform();
      appBuild = int.tryParse(info.buildNumber) ?? 0;
      appVersion = info.version;
    } catch (_) {}
    try {
      final r = await http.get(Uri.parse('$_release/app.json')).timeout(const Duration(seconds: 15));
      if (r.statusCode == 200) latestAppBuild = (jsonDecode(r.body)['build'] as num).toInt();
    } catch (_) {}
    try {
      final r = await http
          .get(Uri.parse('$_fw/version.json?t=${DateTime.now().millisecondsSinceEpoch}'))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body) as Map<String, dynamic>;
        firmware = {
          for (final e in d.entries)
            if (e.value is Map) e.key: FwInfo('${e.value['ver']}', '${e.value['file']}', e.value['size'], '${e.value['md5']}')
        };
      }
    } catch (_) {}
    checked = true;
    notifyListeners();
  }

  Future<void> openAppDownload() =>
      launchUrl(Uri.parse('$_release/VESCDisplay.apk'), mode: LaunchMode.externalApplication);

  /// Descarga el firmware y comprueba que llego entero
  Future<Uint8List?> download(FwInfo f) async {
    final r = await http.get(Uri.parse('$_fw/${f.file}')).timeout(const Duration(seconds: 90));
    if (r.statusCode != 200) return null;
    final b = r.bodyBytes;
    if (b.length != f.size || md5.convert(b).toString() != f.md5) return null;
    return b;
  }
}
