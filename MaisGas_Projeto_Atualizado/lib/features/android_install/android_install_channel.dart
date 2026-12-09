import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/supabase_config.dart';

const androidInstallBucket = 'maisgas-android-releases';

class AndroidInstallRelease {
  const AndroidInstallRelease._(this.code, this.name, this.apk, this.sha256);

  final int code;
  final String name;
  final String apk;
  final String sha256;

  static AndroidInstallRelease parse(List<int> bytes) {
    if (bytes.length > 2048) throw const FormatException('manifest size');
    final json = jsonDecode(utf8.decode(bytes));
    if (json is! Map<String, dynamic>) {
      throw const FormatException('manifest');
    }
    final code = json['versionCode'];
    final name = json['versionName'];
    final apk = json['apk'];
    final hash = json['sha256'];
    if (code is! int ||
        code < 7 ||
        code > 2100000000 ||
        name is! String ||
        !RegExp(
          r'^[0-9]{1,5}(?:\.[0-9]{1,5}){2}(?:[-+][0-9A-Za-z.-]{1,28})?$',
        ).hasMatch(name) ||
        apk != 'mais-gas-android-v$code.apk' ||
        hash is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash)) {
      throw const FormatException('invalid Android release');
    }
    return AndroidInstallRelease._(code, name, apk as String, hash);
  }

  bool matches(AndroidInstallRelease other) =>
      code == other.code &&
      name == other.name &&
      apk == other.apk &&
      sha256 == other.sha256;
}

bool trustedAndroidInstallUrl(
  Uri uri,
  Uri origin,
  AndroidInstallRelease release,
) =>
    uri.scheme == 'https' &&
    origin.scheme == 'https' &&
    uri.host == origin.host &&
    uri.port == origin.port &&
    uri.userInfo.isEmpty &&
    !uri.hasFragment &&
    uri.path ==
        '/storage/v1/object/sign/$androidInstallBucket/${release.apk}' &&
    uri.queryParameters['token']?.isNotEmpty == true;

abstract class AndroidInstallChannel {
  String? get currentUser;
  Future<AndroidInstallRelease> readRelease();
  Future<Uri> signedDownload(AndroidInstallRelease release);
  Future<bool> openDownload(Uri uri);
}

class SupabaseAndroidInstallChannel implements AndroidInstallChannel {
  const SupabaseAndroidInstallChannel();

  SupabaseClient get _client => Supabase.instance.client;

  @override
  String? get currentUser => _client.auth.currentUser?.id;

  @override
  Future<AndroidInstallRelease> readRelease() async {
    final user = currentUser;
    if (user == null) throw StateError('signed in session required');
    final bytes = await _client.storage
        .from(androidInstallBucket)
        .download(
          'android.json',
          cacheNonce: DateTime.now().microsecondsSinceEpoch.toString(),
        );
    if (currentUser != user) throw StateError('session changed');
    return AndroidInstallRelease.parse(bytes);
  }

  @override
  Future<Uri> signedDownload(AndroidInstallRelease release) async {
    final user = currentUser;
    if (user == null) throw StateError('signed in session required');
    final url = await _client.storage
        .from(androidInstallBucket)
        .createSignedUrl(
          release.apk,
          600,
          download: DownloadBehavior.withOriginalName,
        );
    if (currentUser != user) throw StateError('session changed');
    final uri = Uri.parse(url);
    if (!trustedAndroidInstallUrl(
      uri,
      Uri.parse(SupabaseConfig.url),
      release,
    )) {
      throw const FormatException('invalid download origin');
    }
    return uri;
  }

  @override
  Future<bool> openDownload(Uri uri) =>
      launchUrl(uri, webOnlyWindowName: '_self');
}
