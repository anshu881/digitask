enum OrderStatus {
  pending,
  confirmed,
  preparing,
  outForDelivery,
  delivered,
  cancelled;

  String get label {
    switch (this) {
      case OrderStatus.pending:
        return 'Pending';
      case OrderStatus.confirmed:
        return 'Confirmed';
      case OrderStatus.preparing:
        return 'Preparing';
      case OrderStatus.outForDelivery:
        return 'Out for delivery';
      case OrderStatus.delivered:
        return 'Delivered';
      case OrderStatus.cancelled:
        return 'Cancelled';
    }
  }

  static OrderStatus fromName(String name) =>
      OrderStatus.values.firstWhere(
        (s) => s.name == name,
        orElse: () => OrderStatus.pending,
      );

  /// Allowed next statuses for the update flow.
  List<OrderStatus> get nextStatuses {
    switch (this) {
      case OrderStatus.pending:
        return [OrderStatus.confirmed, OrderStatus.cancelled];
      case OrderStatus.confirmed:
        return [OrderStatus.preparing, OrderStatus.cancelled];
      case OrderStatus.preparing:
        return [OrderStatus.outForDelivery, OrderStatus.cancelled];
      case OrderStatus.outForDelivery:
        return [OrderStatus.delivered, OrderStatus.cancelled];
      case OrderStatus.delivered:
      case OrderStatus.cancelled:
        return const [];
    }
  }
}

class OrderItem {
  const OrderItem({
    required this.name,
    required this.quantity,
    required this.unitPrice,
  });

  final String name;
  final int quantity;
  final double unitPrice;

  double get lineTotal => quantity * unitPrice;

  Map<String, dynamic> toJson() => {
        'name': name,
        'quantity': quantity,
        'unitPrice': unitPrice,
      };

  factory OrderItem.fromJson(Map<String, dynamic> json) => OrderItem(
        name: json['name'] as String,
        quantity: json['quantity'] as int,
        unitPrice: (json['unitPrice'] as num).toDouble(),
      );
}

class Order {
  const Order({
    required this.id,
    required this.customerName,
    required this.customerEmail,
    required this.items,
    required this.status,
    required this.notes,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
    this.pendingSync = false,
    this.hasConflict = false,
  });

  final String id;
  final String customerName;
  final String customerEmail;
  final List<OrderItem> items;
  final OrderStatus status;
  final String notes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;
  final bool pendingSync;
  final bool hasConflict;

  double get total => items.fold(0, (sum, i) => sum + i.lineTotal);

  Order copyWith({
    String? id,
    String? customerName,
    String? customerEmail,
    List<OrderItem>? items,
    OrderStatus? status,
    String? notes,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? version,
    bool? pendingSync,
    bool? hasConflict,
  }) {
    return Order(
      id: id ?? this.id,
      customerName: customerName ?? this.customerName,
      customerEmail: customerEmail ?? this.customerEmail,
      items: items ?? this.items,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
      pendingSync: pendingSync ?? this.pendingSync,
      hasConflict: hasConflict ?? this.hasConflict,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'customerName': customerName,
        'customerEmail': customerEmail,
        'items': items.map((i) => i.toJson()).toList(),
        'status': status.name,
        'notes': notes,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'version': version,
        'pendingSync': pendingSync,
        'hasConflict': hasConflict,
      };

  factory Order.fromJson(Map<String, dynamic> json) => Order(
        id: json['id'] as String,
        customerName: json['customerName'] as String,
        customerEmail: json['customerEmail'] as String,
        items: (json['items'] as List)
            .map((e) => OrderItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        status: OrderStatus.fromName(json['status'] as String),
        notes: json['notes'] as String? ?? '',
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
        version: json['version'] as int? ?? 1,
        pendingSync: json['pendingSync'] as bool? ?? false,
        hasConflict: json['hasConflict'] as bool? ?? false,
      );
}
