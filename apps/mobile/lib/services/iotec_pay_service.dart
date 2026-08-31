import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../config/iotec_pay_config.dart';
import '../utils/phone_launcher.dart';
import 'iotec_auth.dart';

class IoTecPayService {
  static const Duration _timeout = Duration(seconds: 30);

  /// Initiate mobile money collection.
  /// [amount] is sent as an integer (UGX is the base unit, no decimals needed).
  Future<Map<String, dynamic>?> initiateCollection({
    required String orderId,
    required double amount,
    required String customerPhone,
    required String customerName,
  }) async {
    final configError = IoTecPayConfig.validateConfig();
    if (configError != null) {
      throw Exception(configError);
    }

    final token = await IoTecAuth.getAccessToken();

    final intAmount = amount.round();
    final payer = PhoneLauncher.normalizeForMobileMoney(
      customerPhone,
      sandboxTestPhone:
          IoTecPayConfig.useSandbox ? IoTecPayConfig.testPhone : null,
    );

    final requestBody = {
      'category': 'MobileMoney',
      'currency': 'UGX',
      'walletId': IoTecPayConfig.walletId,
      'externalId': orderId,
      'payer': payer,
      'payerName': customerName,
      'payerNote': 'Payment for Order #$orderId',
      'amount': intAmount,
      'payeeNote': 'China Shop Sourcing Order #$orderId',
      'transactionChargesCategory': 'ChargeWallet',
    };

    debugPrint('IoTec collect payer=$payer amount=$intAmount order=$orderId');

    final response = await http.post(
      Uri.parse('${IoTecPayConfig.baseUrl}/collections/collect'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(requestBody),
    ).timeout(_timeout);

    if (response.statusCode == 200 || response.statusCode == 202) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return {
        'id': data['id'],
        'status': data['status'],
        'externalId': data['externalId'],
      };
    }

    throw Exception(
      'Collection failed (${response.statusCode}): ${_shortBody(response.body)}',
    );
  }

  Future<Map<String, dynamic>?> getTransactionStatus(String requestId) async {
    final token = await IoTecAuth.getAccessToken();

    final response = await http.get(
      Uri.parse('${IoTecPayConfig.baseUrl}/collections/status/$requestId'),
      headers: {'Authorization': 'Bearer $token'},
    ).timeout(_timeout);

    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    return null;
  }

  Future<Map<String, dynamic>?> getTransactionByExternalId(
      String externalId) async {
    final token = await IoTecAuth.getAccessToken();

    final response = await http.get(
      Uri.parse('${IoTecPayConfig.baseUrl}/collections/external-id/$externalId'),
      headers: {'Authorization': 'Bearer $token'},
    ).timeout(_timeout);

    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    return null;
  }

  Future<bool> isPaymentSuccessful(String requestId) async {
    final result = await getTransactionStatus(requestId);
    if (result == null) return false;
    return result['status']?.toString().toLowerCase() == 'success';
  }

  Future<bool> waitForPaymentSuccess(
    String requestId, {
    Duration pollInterval = const Duration(seconds: 3),
    Duration timeout = const Duration(minutes: 3),
    bool Function()? shouldCancel,
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (shouldCancel?.call() == true) return false;

      final result = await getTransactionStatus(requestId);
      final status = result?['status']?.toString().toLowerCase();
      if (status == 'success') return true;
      if (status == 'failed' || status == 'failure' || status == 'cancelled') {
        return false;
      }

      await Future.delayed(pollInterval);
    }
    return false;
  }

  Future<Map<String, dynamic>?> getWalletBalance() async {
    final token = await IoTecAuth.getAccessToken();

    final response = await http.get(
      Uri.parse(
          '${IoTecPayConfig.baseUrl}/wallet-balance/${IoTecPayConfig.walletId}'),
      headers: {'Authorization': 'Bearer $token'},
    ).timeout(_timeout);

    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    return null;
  }

  static String _shortBody(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return 'empty response';
    if (trimmed.length <= 280) return trimmed;
    return '${trimmed.substring(0, 280)}…';
  }
}
