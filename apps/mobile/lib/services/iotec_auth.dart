import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/iotec_pay_config.dart';

/// Shared OAuth2 client-credentials auth for IoTec Pay.
class IoTecAuth {
  static String? _accessToken;
  static DateTime? _tokenExpiry;
  static const Duration _timeout = Duration(seconds: 30);

  static void clearCache() {
    _accessToken = null;
    _tokenExpiry = null;
  }

  static Future<String> getAccessToken() async {
    if (_accessToken != null &&
        _tokenExpiry != null &&
        DateTime.now().isBefore(_tokenExpiry!)) {
      return _accessToken!;
    }

    final clientId = IoTecPayConfig.clientId.trim();
    final clientSecret = IoTecPayConfig.clientSecret.trim();
    if (clientId.isEmpty || clientSecret.isEmpty) {
      throw Exception(IoTecPayConfig.validateConfig() ?? 'Missing IoTec credentials');
    }

    // Live pay-* clients often reject scope=payments. Try configured scope first,
    // then fall back to no scope on invalid_scope.
    final scopesToTry = <String>[
      IoTecPayConfig.authScope.trim(),
      if (IoTecPayConfig.authScope.trim().isNotEmpty) '',
    ];

    http.Response? lastResponse;
    for (final scope in scopesToTry) {
      lastResponse = await _authenticate(
        clientId: clientId,
        clientSecret: clientSecret,
        scope: scope,
      );
      if (lastResponse.statusCode == 200) {
        return _cacheToken(lastResponse);
      }
      if (!_isInvalidScope(lastResponse.body)) break;
      debugPrint('IoTec auth: scope="$scope" rejected — retrying without scope');
    }

    final response = lastResponse!;
    throw Exception(
      'IoTec auth failed (${response.statusCode}): ${_short(response.body)} '
      '[clientId=${_mask(clientId)} secretLen=${clientSecret.length}]',
    );
  }

  static Future<http.Response> _authenticate({
    required String clientId,
    required String clientSecret,
    required String scope,
  }) async {
    // 1) Form body (official / Go SDK style)
    var response = await _requestToken(
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'client_id': clientId,
        'client_secret': clientSecret,
        'grant_type': IoTecPayConfig.grantType,
        if (scope.isNotEmpty) 'scope': scope,
      },
      scopeLabel: scope,
    );

    // 2) HTTP Basic (IdentityServer alternative)
    if (response.statusCode == 401 || response.statusCode == 400) {
      final basic = base64Encode(utf8.encode('$clientId:$clientSecret'));
      response = await _requestToken(
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
          'Authorization': 'Basic $basic',
        },
        body: {
          'grant_type': IoTecPayConfig.grantType,
          if (scope.isNotEmpty) 'scope': scope,
        },
        scopeLabel: scope,
      );
    }
    return response;
  }

  static String _cacheToken(http.Response response) {
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final token = data['access_token'] as String?;
    if (token == null || token.isEmpty) {
      throw Exception('IoTec auth returned no access_token');
    }
    final expiresIn = (data['expires_in'] as num?)?.toInt() ?? 300;
    _accessToken = token;
    _tokenExpiry = DateTime.now().add(Duration(seconds: expiresIn - 60));
    return token;
  }

  static bool _isInvalidScope(String body) {
    final lower = body.toLowerCase();
    return lower.contains('invalid_scope') ||
        lower.contains('invalid scopes');
  }

  static Future<http.Response> _requestToken({
    required Map<String, String> headers,
    required Map<String, String> body,
    required String scopeLabel,
  }) {
    debugPrint(
      'IoTec auth → ${IoTecPayConfig.authUrl} '
      '(scope=${scopeLabel.isEmpty ? "(none)" : scopeLabel})',
    );
    return http
        .post(
          Uri.parse(IoTecPayConfig.authUrl),
          headers: headers,
          body: body,
        )
        .timeout(_timeout);
  }

  static String _mask(String id) {
    if (id.length <= 10) return id;
    return '${id.substring(0, 8)}…${id.substring(id.length - 4)}';
  }

  static String _short(String body) {
    final t = body.trim();
    if (t.isEmpty) return 'empty response';
    if (t.length <= 280) return t;
    return '${t.substring(0, 280)}…';
  }
}
