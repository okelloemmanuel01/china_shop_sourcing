class Wallet {
  final int? id;
  final int userId;
  final double balance;
  final double totalEarned;
  final double totalWithdrawn;
  final DateTime updatedAt;

  Wallet({
    this.id,
    required this.userId,
    required this.balance,
    required this.totalEarned,
    required this.totalWithdrawn,
    required this.updatedAt,
  });

  factory Wallet.fromMap(Map<String, dynamic> map) {
    return Wallet(
      id: map['id'],
      userId: map['user_id'],
      balance: (map['balance'] ?? 0).toDouble(),
      totalEarned: (map['total_earned'] ?? 0).toDouble(),
      totalWithdrawn: (map['total_withdrawn'] ?? 0).toDouble(),
      updatedAt: DateTime.parse(map['updated_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'balance': balance,
      'total_earned': totalEarned,
      'total_withdrawn': totalWithdrawn,
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  double get availableForWithdrawal => balance;
}

class Transaction {
  final int? id;
  final int userId;
  final int? orderId;
  final String type; // 'earning', 'withdrawal', 'commission'
  final double amount;
  final double fee;
  final String status; // 'pending', 'completed', 'failed'
  final String? reference;
  final String? description;
  final DateTime createdAt;

  Transaction({
    this.id,
    required this.userId,
    this.orderId,
    required this.type,
    required this.amount,
    this.fee = 0,
    this.status = 'pending',
    this.reference,
    this.description,
    required this.createdAt,
  });

  factory Transaction.fromMap(Map<String, dynamic> map) {
    return Transaction(
      id: map['id'],
      userId: map['user_id'],
      orderId: map['order_id'],
      type: map['type'],
      amount: (map['amount'] ?? 0).toDouble(),
      fee: (map['fee'] ?? 0).toDouble(),
      status: map['status'] ?? 'pending',
      reference: map['reference'],
      description: map['description'],
      createdAt: DateTime.parse(map['created_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'order_id': orderId,
      'type': type,
      'amount': amount,
      'fee': fee,
      'status': status,
      'reference': reference,
      'description': description,
      'created_at': createdAt.toIso8601String(),
    };
  }
}

class Withdrawal {
  final int? id;
  final int userId;
  final double amount;
  final double fee;
  final double netAmount;
  final String phone;
  final String status; // 'pending', 'processing', 'completed', 'failed'
  final String? reference;
  final String? iotecResponse;
  final DateTime createdAt;
  final DateTime? processedAt;

  Withdrawal({
    this.id,
    required this.userId,
    required this.amount,
    required this.fee,
    required this.netAmount,
    required this.phone,
    this.status = 'pending',
    this.reference,
    this.iotecResponse,
    required this.createdAt,
    this.processedAt,
  });

  factory Withdrawal.fromMap(Map<String, dynamic> map) {
    return Withdrawal(
      id: map['id'],
      userId: map['user_id'],
      amount: (map['amount'] ?? 0).toDouble(),
      fee: (map['fee'] ?? 0).toDouble(),
      netAmount: (map['net_amount'] ?? 0).toDouble(),
      phone: map['phone'],
      status: map['status'] ?? 'pending',
      reference: map['reference'],
      iotecResponse: map['iotec_response'],
      createdAt: DateTime.parse(map['created_at']),
      processedAt: map['processed_at'] != null ? DateTime.parse(map['processed_at']) : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'amount': amount,
      'fee': fee,
      'net_amount': netAmount,
      'phone': phone,
      'status': status,
      'reference': reference,
      'iotec_response': iotecResponse,
      'created_at': createdAt.toIso8601String(),
      'processed_at': processedAt?.toIso8601String(),
    };
  }
}
