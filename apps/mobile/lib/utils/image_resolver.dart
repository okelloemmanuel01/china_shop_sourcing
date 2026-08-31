import 'dart:io';
import 'package:flutter/foundation.dart';

/// Picks the best image reference when merging local and remote product data.
/// Prefers cloud URLs so new devices can always load the image.
String? resolveProductImage(String? local, String? remote) {
  if (_isUsableRemote(remote)) return remote;
  if (_isUsableRemote(local)) return local;
  if (_isUsableLocal(local)) return local;
  if (_isUsableLocal(remote)) return remote;
  return null;
}

/// Returns a path only if it can actually be shown on this device.
String? displayableProductImage(String? path) {
  final p = path?.trim();
  if (p == null || p.isEmpty) return null;
  if (_isUsableRemote(p)) return optimizeCloudinaryUrl(p);
  if (p.startsWith('assets/')) return p;
  if (_isUsableLocal(p)) return p;
  return null;
}

/// Serves smaller/optimized Cloudinary derivatives when possible.
String optimizeCloudinaryUrl(String url) {
  if (!url.contains('res.cloudinary.com/') || !url.contains('/upload/')) {
    return url;
  }
  if (url.contains('f_auto') || url.contains('q_auto')) return url;
  return url.replaceFirst('/upload/', '/upload/f_auto,q_auto,c_limit,w_900/');
}

bool isBrokenLocalImagePath(String? path) {
  final p = path?.trim();
  if (p == null || p.isEmpty) return false;
  if (_isUsableRemote(p) || p.startsWith('assets/')) return false;
  return p.contains('/');
}

bool _isUsableRemote(String? path) {
  final p = path?.trim();
  if (p == null || p.isEmpty) return false;
  return p.startsWith('http://') || p.startsWith('https://');
}

bool _isUsableLocal(String? path) {
  final p = path?.trim();
  if (p == null || p.isEmpty) return false;
  if (p.startsWith('assets/')) return true;
  if (kIsWeb) return false;
  if (!p.contains('/')) return false;
  try {
    return File(p).existsSync();
  } catch (_) {
    return false;
  }
}

bool isLocalImagePath(String? path) {
  final p = path?.trim();
  if (p == null || p.isEmpty) return false;
  if (_isUsableRemote(p) || p.startsWith('assets/')) return false;
  return p.contains('/');
}

bool isRemoteImageUrl(String? path) {
  final p = path?.trim();
  if (p == null || p.isEmpty) return false;
  return p.startsWith('http://') || p.startsWith('https://');
}
