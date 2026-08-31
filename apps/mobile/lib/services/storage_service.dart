import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/cloudinary_config.dart';
import '../utils/image_resolver.dart';

class StorageService {
  static final StorageService instance = StorageService._();
  StorageService._();

  /// Returns a cloud URL when [imagePath] is a local file; otherwise returns [imagePath] unchanged.
  Future<String?> resolveImageUrl(
    String? imagePath, {
    required int shopId,
    bool isShopLogo = false,
  }) async {
    final path = imagePath?.trim();
    if (path == null || path.isEmpty) return null;
    if (_isRemoteUrl(path) || path.startsWith('assets/')) return path;
    if (kIsWeb) return path;
    if (!isLocalImagePath(path)) return path;

    try {
      if (isShopLogo) {
        return await uploadShopLogo(File(path), shopId: shopId);
      }
      return await uploadProductImage(File(path), shopId: shopId);
    } catch (e) {
      debugPrint('Image upload failed: $e');
      return null;
    }
  }

  Future<String> uploadProductImage(File file, {required int shopId}) async {
    return _uploadImage(
      file,
      folder: 'pikup/products/$shopId',
    );
  }

  Future<String> uploadShopLogo(File file, {required int shopId}) async {
    return _uploadImage(
      file,
      folder: 'pikup/shops/$shopId',
    );
  }

  Future<String> _uploadImage(File file, {required String folder}) async {
    final configError = CloudinaryConfig.validateConfig();
    if (configError != null) {
      throw Exception(configError);
    }

    final timestamp = (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString();
    final signature = _signUpload({
      'folder': folder,
      'timestamp': timestamp,
    });

    final uri = Uri.parse(
      'https://api.cloudinary.com/v1_1/${CloudinaryConfig.cloudName}/image/upload',
    );
    final request = http.MultipartRequest('POST', uri)
      ..fields['api_key'] = CloudinaryConfig.apiKey
      ..fields['timestamp'] = timestamp
      ..fields['signature'] = signature
      ..fields['folder'] = folder
      ..files.add(await http.MultipartFile.fromPath('file', file.path));

    final response = await request.send();
    final body = await response.stream.bytesToString();

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Cloudinary upload failed (${response.statusCode}): $body');
    }

    final data = jsonDecode(body) as Map<String, dynamic>;
    final url = data['secure_url']?.toString() ?? data['url']?.toString();
    if (url == null || url.isEmpty) {
      throw Exception('Cloudinary response missing image URL');
    }
    return url;
  }

  String _signUpload(Map<String, String> params) {
    final sortedKeys = params.keys.toList()..sort();
    final toSign = sortedKeys.map((key) => '$key=${params[key]}').join('&');
    final bytes = utf8.encode(toSign + CloudinaryConfig.apiSecret);
    return sha1.convert(bytes).toString();
  }

  bool _isRemoteUrl(String path) =>
      path.startsWith('http://') || path.startsWith('https://');
}
