import 'package:http/http.dart' as http;
import 'dart:convert';
import '../config/iotec_pay_config.dart';
import '../utils/phone_launcher.dart';
import 'iotec_auth.dart';

class IoTecService {
  /// Initiate mobile money withdrawal (Disbursement)
  Future<Map<String, dynamic>?> initiateWithdrawal({
    required String phoneNumber,
    required double amount,
    required String reference,
  }) async {
    try {
      print('=== IoTec Pay Disbursement Request ===');
      print('Phone: $phoneNumber');
      print('Amount: $amount');
      print('Reference: $reference');

      final token = await IoTecAuth.getAccessToken();

      final payer = PhoneLauncher.normalizeForMobileMoney(
        phoneNumber,
        sandboxTestPhone:
            IoTecPayConfig.useSandbox ? IoTecPayConfig.testPhone : null,
      );

      final response = await http.post(
        Uri.parse('${IoTecPayConfig.baseUrl}/disbursements/disburse'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'category': 'MobileMoney',
          'currency': 'UGX',
          'walletId': IoTecPayConfig.walletId,
          'externalId': reference,
          'payee': payer,
          'amount': amount,
          'payerNote': 'China Shop Sourcing Withdrawal',
          'payeeNote': 'Withdrawal from China Shop Sourcing',
        }),
      );

      print('Disbursement response status: ${response.statusCode}');
      print('Disbursement response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {
          'success': true,
          'id': data['id'],
          'status': data['status'],
          'externalId': data['externalId'],
        };
      } else {
        print('ERROR: Disbursement failed with status ${response.statusCode}');
        return {'success': false, 'message': 'Disbursement failed'};
      }
    } catch (e, stackTrace) {
      print('ERROR initiating disbursement: $e');
      print('Stack trace: $stackTrace');
      return {'success': false, 'message': 'Error: ${e.toString()}'};
    }
  }

  /// Check disbursement status
  Future<Map<String, dynamic>?> checkWithdrawalStatus(String transactionId) async {
    try {
      final token = await IoTecAuth.getAccessToken();

      final response = await http.get(
        Uri.parse('${IoTecPayConfig.baseUrl}/disbursements/status/$transactionId'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return null;
    } catch (e) {
      print('Error checking withdrawal status: $e');
      return null;
    }
  }

  /// Initiate payment collection (for delivery guy to collect from customer)
  Future<Map<String, dynamic>?> initiatePaymentCollection({
    required String phoneNumber,
    required double amount,
    required String reference,
    required String customerName,
  }) async {
    try {
      print('=== IoTec Pay Collection Request (Delivery Guy) ===');
      print('Phone: $phoneNumber');
      print('Amount: $amount');
      print('Reference: $reference');

      final token = await IoTecAuth.getAccessToken();

      final payer = PhoneLauncher.normalizeForMobileMoney(
        phoneNumber,
        sandboxTestPhone:
            IoTecPayConfig.useSandbox ? IoTecPayConfig.testPhone : null,
      );

      final response = await http.post(
        Uri.parse('${IoTecPayConfig.baseUrl}/collections/collect'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'category': 'MobileMoney',
          'currency': 'UGX',
          'walletId': IoTecPayConfig.walletId,
          'externalId': reference,
          'payer': payer,
          'payerName': customerName,
          'payerNote': 'Payment for Order #$reference',
          'amount': amount,
          'payeeNote': 'China Shop Sourcing Order Payment',
          'transactionChargesCategory': 'ChargeWallet',
        }),
      );

      print('Collection response status: ${response.statusCode}');
      print('Collection response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {
          'success': true,
          'id': data['id'],
          'status': data['status'],
          'externalId': data['externalId'],
        };
      } else {
        return {'success': false, 'message': 'Payment collection failed'};
      }
    } catch (e) {
      print('IoTec collection exception: $e');
      return {'success': false, 'message': 'Error: ${e.toString()}'};
    }
  }

  /// Check collection status by transaction ID.
  Future<Map<String, dynamic>?> checkCollectionStatus(String transactionId) async {
    try {
      final token = await IoTecAuth.getAccessToken();

      final response = await http.get(
        Uri.parse('${IoTecPayConfig.baseUrl}/collections/status/$transactionId'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      print('Error checking collection status: $e');
      return null;
    }
  }

  /// Returns true only after the customer completes payment (enters MoMo PIN).
  Future<bool> isCollectionSuccessful(String transactionId) async {
    final result = await checkCollectionStatus(transactionId);
    if (result == null) return false;
    return result['status']?.toString().toLowerCase() == 'success';
  }

  /// Poll until collection succeeds, fails, or times out.
  Future<bool> waitForCollectionSuccess(
    String transactionId, {
    Duration pollInterval = const Duration(seconds: 3),
    Duration timeout = const Duration(minutes: 3),
    bool Function()? shouldCancel,
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (shouldCancel?.call() == true) return false;

      final result = await checkCollectionStatus(transactionId);
      final status = result?['status']?.toString().toLowerCase();
      if (status == 'success') return true;
      if (status == 'failed' || status == 'failure' || status == 'cancelled') {
        return false;
      }

      await Future.delayed(pollInterval);
    }
    return false;
  }
}
