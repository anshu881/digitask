import 'order.dart';

enum SyncOpType { updateStatus }

enum SyncOpState { queued, syncing, failed, conflict, done }

class SyncOperation {
  const SyncOperation({
    required this.id,
    required this.orderId,
    required this.type,
    required this.payload,
    required this.baseVersion,
    required this.createdAt,
    this.state = SyncOpState.queued,
    this.errorMessage,
  });

  final String id;
  final String orderId;
  final SyncOpType type;
  final Map<String, dynamic> payload;
  final int baseVersion;
  final DateTime createdAt;
  final SyncOpState state;
  final String? errorMessage;

  OrderStatus get targetStatus =>
      OrderStatus.fromName(payload['status'] as String);

  String get notes => payload['notes'] as String? ?? '';

  SyncOperation copyWith({
    SyncOpState? state,
    String? errorMessage,
  }) {
    return SyncOperation(
      id: id,
      orderId: orderId,
      type: type,
      payload: payload,
      baseVersion: baseVersion,
      createdAt: createdAt,
      state: state ?? this.state,
      errorMessage: errorMessage,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'orderId': orderId,
        'type': type.name,
        'payload': payload,
        'baseVersion': baseVersion,
        'createdAt': createdAt.toIso8601String(),
        'state': state.name,
        'errorMessage': errorMessage,
      };

  factory SyncOperation.fromJson(Map<String, dynamic> json) => SyncOperation(
        id: json['id'] as String,
        orderId: json['orderId'] as String,
        type: SyncOpType.values.firstWhere(
          (t) => t.name == json['type'],
          orElse: () => SyncOpType.updateStatus,
        ),
        payload: Map<String, dynamic>.from(json['payload'] as Map),
        baseVersion: json['baseVersion'] as int,
        createdAt: DateTime.parse(json['createdAt'] as String),
        state: SyncOpState.values.firstWhere(
          (s) => s.name == json['state'],
          orElse: () => SyncOpState.queued,
        ),
        errorMessage: json['errorMessage'] as String?,
      );
}

enum ConflictResolution { keepLocal, keepRemote }

class SyncConflict {
  const SyncConflict({
    required this.operation,
    required this.localOrder,
    required this.remoteOrder,
  });

  final SyncOperation operation;
  final Order localOrder;
  final Order remoteOrder;
}
