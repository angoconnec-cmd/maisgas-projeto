import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:supabase_flutter/supabase_flutter.dart';

const profileAvatarBucket = 'profile-avatars';
const maxProfileAvatarBytes = 5 * 1024 * 1024;

String? normalizeContactPhone(String value) {
  final input = value.trim();
  if (!RegExp(r'^[+0-9()\s.\-]+$').hasMatch(input)) return null;
  final digits = input.replaceAll(RegExp(r'[^0-9]'), '');
  if (RegExp(r'^9[0-9]{8}$').hasMatch(digits)) return '+244$digits';
  if (RegExp(r'^2449[0-9]{8}$').hasMatch(digits)) return '+$digits';
  return null;
}

String? validateContactName(String? value) {
  final length = (value ?? '').trim().runes.length;
  return length < 3 || length > 80
      ? 'Indique o seu nome (3 a 80 caracteres).'
      : null;
}

bool isIncompleteContactProfile(Object error) =>
    error is PostgrestException && error.message == 'profile_incomplete';

class ContactProfile {
  const ContactProfile({
    required this.name,
    required this.phone,
    this.avatarPath,
  });
  final String name;
  final String phone;
  final String? avatarPath;
}

class ContactProfileService {
  ContactProfileService._();

  static final instance = ContactProfileService._();
  SupabaseClient get _client => Supabase.instance.client;

  Future<ContactProfile> load() async {
    final user = _client.auth.currentUser;
    if (user == null) throw const AuthException('Inicie sessão novamente.');
    final row = await _client
        .from('profiles')
        .select('name,phone,avatar_path')
        .eq('id', user.id)
        .single();
    final phone = row['phone'] as String?;
    return ContactProfile(
      name: row['name'] as String? ?? '',
      phone: phone != null && phone.trim().isNotEmpty
          ? phone
          : user.phone ?? '',
      avatarPath: row['avatar_path'] as String?,
    );
  }

  Future<bool> isComplete() => _client.rpc<bool>('current_profile_is_complete');

  Future<Uint8List> loadAvatar(String path) =>
      _client.storage.from(profileAvatarBucket).download(path);

  Future<void> save({
    required String name,
    required String phone,
    required String? previousPath,
    required Uint8List? newPhoto,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) throw const AuthException('Inicie sessão novamente.');
    final canonicalPhone = normalizeContactPhone(phone);
    if (validateContactName(name) != null || canonicalPhone == null) {
      throw const FormatException('invalid_profile_details');
    }
    final bucket = _client.storage.from(profileAvatarBucket);
    var path = previousPath;
    String? uploaded;
    try {
      if (newPhoto != null) {
        if (newPhoto.isEmpty || newPhoto.length > maxProfileAvatarBytes) {
          throw const FormatException('invalid_profile_photo');
        }
        final random = Random.secure();
        final identifier = List.generate(
          16,
          (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
        ).join();
        uploaded = '${user.id}/$identifier.png';
        await bucket.uploadBinary(
          uploaded,
          newPhoto,
          fileOptions: const FileOptions(
            contentType: 'image/png',
            cacheControl: '0',
          ),
        );
        path = uploaded;
      }
      if (path == null) throw const FormatException('invalid_profile_photo');
      await _client.rpc<bool>(
        'save_contact_profile',
        params: {
          'p_name': name.trim(),
          'p_phone': canonicalPhone,
          'p_avatar_path': path,
        },
      );
    } catch (_) {
      if (uploaded != null) {
        try {
          // The policy refuses deletion if the RPC linked this image despite
          // an uncertain network response.
          await bucket.remove([uploaded]);
        } catch (_) {}
      }
      rethrow;
    }
    if (uploaded != null && previousPath != null) {
      try {
        await bucket.remove([previousPath]);
      } catch (_) {
        // Changing the profile still succeeded; prior assets are not shared.
      }
    }
  }
}

/// Decode the local selection and encode a small photograph without EXIF/GPS
/// metadata. The server independently enforces the private bucket limits.
Future<Uint8List> prepareProfilePhoto(Uint8List bytes) async {
  if (bytes.isEmpty || bytes.length > 10 * 1024 * 1024) {
    throw const FormatException('image_size');
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    final width = descriptor.width;
    final height = descriptor.height;
    if (width < 32 || height < 32 || width * height > 42000000) {
      throw const FormatException('image_dimensions');
    }
    final scale = min(1.0, 768.0 / max(width, height));
    codec = await descriptor.instantiateCodec(
      targetWidth: max(1, (width * scale).round()),
      targetHeight: max(1, (height * scale).round()),
    );
    image = (await codec.getNextFrame()).image;
    final encoded = await image.toByteData(format: ui.ImageByteFormat.png);
    if (encoded == null || encoded.lengthInBytes > maxProfileAvatarBytes) {
      throw const FormatException('image_size');
    }
    return encoded.buffer.asUint8List(
      encoded.offsetInBytes,
      encoded.lengthInBytes,
    );
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer.dispose();
  }
}
