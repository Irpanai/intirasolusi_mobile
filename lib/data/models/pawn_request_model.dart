import '../../core/utils/image_utils.dart';

class PawnRequestModel {
  final int id;
  final String code;
  final int? productId;
  final String? productName;
  final bool? isSharia;
  final int? categoryId;
  final String? categoryName;
  final String collateralName;
  final String? collateralDescription;
  final double? estimatedValue;
  final double loanAmount;
  final double? estimatedCashReceived;
  final int? preferredBranchId;
  final String? branchName;
  final String serviceMethod;
  final String? serviceMethodLabel;
  final String? pickupAddress;
  final double? pickupLatitude;
  final double? pickupLongitude;
  final String? pickupSchedule;
  final String? pickupScheduleFormatted;
  final String? pickupNotes;
  final double? pickupDistanceKm;
  final String? visitStatus;
  final String? visitStatusLabel;
  final String? assignedOfficerName;
  final String? assignedOfficerPhotoUrl;
  final String? assignedOfficerPhone;
  final String? officerArrivalPhotoUrl;
  final String? visitArrivalNotes;
  final String? verificationSelfieUrl;
  final double? officerLatitude;
  final double? officerLongitude;
  final String? officerUpdatedAgo;
  final double? branchLatitude;
  final double? branchLongitude;
  final String? branchParentName;
  final String? notes;
  final String status;
  final String? statusLabel;
  final String? adminNotes;
  final String? rejectionReason;
  final DateTime? approvedAt;
  final DateTime? rejectedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final List<String>? photos;

  PawnRequestModel({
    required this.id,
    required this.code,
    this.productId,
    this.productName,
    this.isSharia,
    this.categoryId,
    this.categoryName,
    required this.collateralName,
    this.collateralDescription,
    this.estimatedValue,
    required this.loanAmount,
    this.estimatedCashReceived,
    this.preferredBranchId,
    this.branchName,
    this.serviceMethod = 'BRANCH_VISIT',
    this.serviceMethodLabel,
    this.pickupAddress,
    this.pickupLatitude,
    this.pickupLongitude,
    this.pickupSchedule,
    this.pickupScheduleFormatted,
    this.pickupNotes,
    this.pickupDistanceKm,
    this.visitStatus,
    this.visitStatusLabel,
    this.assignedOfficerName,
    this.assignedOfficerPhotoUrl,
    this.assignedOfficerPhone,
    this.officerArrivalPhotoUrl,
    this.visitArrivalNotes,
    this.verificationSelfieUrl,
    this.officerLatitude,
    this.officerLongitude,
    this.officerUpdatedAgo,
    this.branchLatitude,
    this.branchLongitude,
    this.branchParentName,
    this.notes,
    required this.status,
    this.statusLabel,
    this.adminNotes,
    this.rejectionReason,
    this.approvedAt,
    this.rejectedAt,
    this.createdAt,
    this.updatedAt,
    this.photos,
  });

  factory PawnRequestModel.fromJson(Map<String, dynamic> json) {
    // Handle product as object or separate fields
    int? productId;
    String? productName;
    bool? isSharia;
    
    if (json['product'] != null && json['product'] is Map) {
      final product = json['product'] as Map<String, dynamic>;
      productId = product['id'] as int?;
      productName = product['name'] as String?;
      isSharia = product['is_sharia'] as bool?;
    } else {
      productId = json['product_id'] as int?;
      productName = json['product_name'] as String?;
      isSharia = json['is_sharia'] as bool?;
    }

    // Handle category as object or separate fields
    // API returns 'collateral_category' as string in detailed view
    int? categoryId;
    String? categoryName;
    
    if (json['category'] != null && json['category'] is Map) {
      final category = json['category'] as Map<String, dynamic>;
      categoryId = category['id'] as int?;
      categoryName = category['name'] as String?;
    } else {
      categoryId = json['category_id'] as int?;
      // Support 'collateral_category' from detailed response
      categoryName = json['category_name'] ?? json['collateral_category'] as String?;
    }

    // Handle branch as object or separate fields
    // API returns 'preferred_branch' object
    int? branchId;
    String? branchName;
    double? branchLat;
    double? branchLng;
    String? branchParentName;

    final branchRaw = json['assigned_branch_detail'] ?? json['preferred_branch'] ?? json['branch'];
    if (branchRaw != null && branchRaw is Map) {
      final branch = Map<String, dynamic>.from(branchRaw);
      branchId = (branch['id'] as num?)?.toInt();
      branchName = branch['name']?.toString();
      branchLat = (branch['latitude'] as num?)?.toDouble();
      branchLng = (branch['longitude'] as num?)?.toDouble();
      final parent = branch['parent_branch'];
      if (parent is Map) {
        branchParentName = parent['name']?.toString();
      }
    } else {
      branchId = (json['preferred_branch_id'] as num?)?.toInt();
      branchName = (json['assigned_branch'] ?? json['branch_name'] ?? json['preferred_city'])?.toString();
    }

    final photosList = <String>[];
    if (json['collateral_photos'] is List) {
      for (final item in json['collateral_photos'] as List) {
        if (item is Map && item['url'] != null) {
          photosList.add(item['url'].toString());
        } else if (item is String) {
          photosList.add(item);
        }
      }
    } else if (json['photos'] is List) {
      for (final item in json['photos'] as List) {
        photosList.add(item.toString());
      }
    }

    final officerRaw = json['assigned_officer'];
    final officerLocRaw = json['officer_location'];
    final officerLoc = officerLocRaw is Map ? Map<String, dynamic>.from(officerLocRaw) : null;

    return PawnRequestModel(
      id: json['id'] as int,
      // Support both 'request_code' and 'code'
      code: (json['request_code'] ?? json['code']) as String,
      productId: productId,
      productName: productName,
      isSharia: isSharia,
      categoryId: categoryId,
      categoryName: categoryName,
      collateralName: json['collateral_name'] as String,
      collateralDescription: json['collateral_description'] as String?,
      estimatedValue: (json['estimated_value'] as num?)?.toDouble(),
      // Support both 'requested_loan_amount' and 'loan_amount'
      loanAmount: ((json['requested_loan_amount'] ?? json['loan_amount']) as num).toDouble(),
      estimatedCashReceived: (json['estimated_cash_received'] as num?)?.toDouble(),
      preferredBranchId: branchId,
      branchName: branchName,
      serviceMethod: json['service_method']?.toString() ?? 'BRANCH_VISIT',
      serviceMethodLabel: json['service_method_label']?.toString(),
      pickupAddress: json['pickup_address']?.toString(),
      pickupLatitude: (json['pickup_latitude'] as num?)?.toDouble(),
      pickupLongitude: (json['pickup_longitude'] as num?)?.toDouble(),
      pickupSchedule: json['pickup_schedule']?.toString(),
      pickupScheduleFormatted: json['pickup_schedule_formatted']?.toString(),
      pickupNotes: json['pickup_notes']?.toString(),
      pickupDistanceKm: (json['pickup_distance_km'] as num?)?.toDouble(),
      visitStatus: json['visit_status']?.toString(),
      visitStatusLabel: json['visit_status_label']?.toString(),
      assignedOfficerName: officerRaw is Map ? officerRaw['name']?.toString() : null,
      assignedOfficerPhotoUrl: officerRaw is Map
          ? ImageUtils.resolveImageUrl(officerRaw['photo_url']?.toString())
          : null,
      assignedOfficerPhone: officerRaw is Map ? officerRaw['phone']?.toString() : null,
      officerArrivalPhotoUrl: ImageUtils.resolveImageUrl(json['officer_arrival_photo_url']?.toString()),
      visitArrivalNotes: json['visit_arrival_notes']?.toString(),
      verificationSelfieUrl: ImageUtils.resolveImageUrl(json['verification_selfie_url']?.toString()),
      officerLatitude: (officerLoc?['latitude'] as num?)?.toDouble(),
      officerLongitude: (officerLoc?['longitude'] as num?)?.toDouble(),
      officerUpdatedAgo: officerLoc?['updated_ago']?.toString(),
      branchLatitude: branchLat,
      branchLongitude: branchLng,
      branchParentName: branchParentName,
      // Support both 'notes' and 'customer_notes' from API
      notes: (json['customer_notes'] ?? json['notes']) as String?,
      status: json['status'] as String,
      statusLabel: json['status_label'] as String?,
      adminNotes: json['admin_notes'] as String?,
      rejectionReason: json['rejection_reason'] as String?,
      approvedAt: json['approved_at'] != null
          ? DateTime.parse(json['approved_at'] as String)
          : null,
      rejectedAt: json['rejected_at'] != null
          ? DateTime.parse(json['rejected_at'] as String)
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : null,
      photos: photosList.isNotEmpty ? photosList : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'request_code': code,
      'product_id': productId,
      'product_name': productName,
      'is_sharia': isSharia,
      'category_id': categoryId,
      'category_name': categoryName,
      'collateral_name': collateralName,
      'collateral_description': collateralDescription,
      'estimated_value': estimatedValue,
      'requested_loan_amount': loanAmount,
      'estimated_cash_received': estimatedCashReceived,
      'preferred_branch_id': preferredBranchId,
      'branch_name': branchName,
      'notes': notes,
      'status': status,
      'status_label': statusLabel,
      'admin_notes': adminNotes,
      'rejection_reason': rejectionReason,
      'approved_at': approvedAt?.toIso8601String(),
      'rejected_at': rejectedAt?.toIso8601String(),
      'created_at': createdAt?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
      'photos': photos,
    };
  }

  String get displayStatusLabel {
    // Use backend status_label if available, otherwise derive from status
    if (statusLabel != null && statusLabel!.isNotEmpty) {
      return statusLabel!;
    }
    // Handle uppercase status from backend
    switch (status.toUpperCase()) {
      case 'PENDING':
        return 'Menunggu';
      case 'REVIEWING':
      case 'UNDER_REVIEW':
        return 'Direview';
      case 'DOCUMENT_REQUIRED':
        return 'Dokumen Diperlukan';
      case 'APPROVED':
        return 'Disetujui';
      case 'REJECTED':
        return 'Ditolak';
      case 'CANCELLED':
        return 'Dibatalkan';
      case 'CONVERTED':
        return 'Dikonversi';
      case 'COMPLETED':
        return 'Selesai';
      default:
        return status;
    }
  }

  bool get isHomePickup => serviceMethod == 'HOME_PICKUP';

  String get displayServiceMethod =>
      serviceMethodLabel ?? (isHomePickup ? 'Jemput ke Rumah' : 'Datang ke Cabang');

  bool get canCancel => status.toUpperCase() == 'PENDING';
}

class TrackingPoint {
  final double latitude;
  final double longitude;
  final String? recordedAt;

  TrackingPoint({
    required this.latitude,
    required this.longitude,
    this.recordedAt,
  });

  factory TrackingPoint.fromJson(Map<String, dynamic> json) {
    return TrackingPoint(
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      recordedAt: json['recorded_at']?.toString(),
    );
  }
}

class PawnRequestTrackingModel {
  final String requestCode;
  final String status;
  final String serviceMethod;
  final String serviceMethodLabel;
  final String? visitStatus;
  final String? visitStatusLabel;
  final String? pickupAddress;
  final double? pickupLatitude;
  final double? pickupLongitude;
  final String? pickupScheduleFormatted;
  final String? pickupNotes;
  final double? pickupDistanceKm;
  final String? branchName;
  final String? branchCode;
  final String? branchAddress;
  final double? branchLatitude;
  final double? branchLongitude;
  final String? parentBranchName;
  final String? parentBranchAddress;
  final double? parentBranchLatitude;
  final double? parentBranchLongitude;
  final String? officerName;
  final String? officerPhotoUrl;
  final String? officerPhone;
  final String? officerArrivalPhotoUrl;
  final String? visitArrivalNotes;
  final double? officerLatitude;
  final double? officerLongitude;
  final String? officerUpdatedAgo;
  final double? distanceToCustomerKm;
  final List<TrackingPoint> trail;

  PawnRequestTrackingModel({
    required this.requestCode,
    required this.status,
    required this.serviceMethod,
    required this.serviceMethodLabel,
    this.visitStatus,
    this.visitStatusLabel,
    this.pickupAddress,
    this.pickupLatitude,
    this.pickupLongitude,
    this.pickupScheduleFormatted,
    this.pickupNotes,
    this.pickupDistanceKm,
    this.branchName,
    this.branchCode,
    this.branchAddress,
    this.branchLatitude,
    this.branchLongitude,
    this.parentBranchName,
    this.parentBranchAddress,
    this.parentBranchLatitude,
    this.parentBranchLongitude,
    this.officerName,
    this.officerPhotoUrl,
    this.officerPhone,
    this.officerArrivalPhotoUrl,
    this.visitArrivalNotes,
    this.officerLatitude,
    this.officerLongitude,
    this.officerUpdatedAgo,
    this.distanceToCustomerKm,
    this.trail = const [],
  });

  factory PawnRequestTrackingModel.fromJson(Map<String, dynamic> json) {
    final pickup = json['pickup'] as Map<String, dynamic>? ?? {};
    final branch = json['branch'] as Map<String, dynamic>?;
    final parent = branch?['parent_branch'] as Map<String, dynamic>?;
    final officer = json['officer'] as Map<String, dynamic>?;
    final officerLoc = json['officer_location'] as Map<String, dynamic>?;
    final rawTrail = json['trail'] as List<dynamic>? ?? [];

    return PawnRequestTrackingModel(
      requestCode: json['request_code']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      serviceMethod: json['service_method']?.toString() ?? 'BRANCH_VISIT',
      serviceMethodLabel: json['service_method_label']?.toString() ?? 'Datang ke Cabang',
      visitStatus: json['visit_status']?.toString(),
      visitStatusLabel: json['visit_status_label']?.toString(),
      pickupAddress: pickup['address']?.toString(),
      pickupLatitude: (pickup['latitude'] as num?)?.toDouble(),
      pickupLongitude: (pickup['longitude'] as num?)?.toDouble(),
      pickupScheduleFormatted: pickup['schedule_formatted']?.toString(),
      pickupNotes: pickup['notes']?.toString(),
      pickupDistanceKm: (pickup['distance_km'] as num?)?.toDouble(),
      branchName: branch?['name']?.toString(),
      branchCode: branch?['code']?.toString(),
      branchAddress: branch?['address']?.toString(),
      branchLatitude: (branch?['latitude'] as num?)?.toDouble(),
      branchLongitude: (branch?['longitude'] as num?)?.toDouble(),
      parentBranchName: parent?['name']?.toString(),
      parentBranchAddress: parent?['address']?.toString(),
      parentBranchLatitude: (parent?['latitude'] as num?)?.toDouble(),
      parentBranchLongitude: (parent?['longitude'] as num?)?.toDouble(),
      officerName: officer?['name']?.toString(),
      officerPhotoUrl: officer != null
          ? ImageUtils.resolveImageUrl(officer['photo_url']?.toString())
          : null,
      officerPhone: officer?['phone']?.toString(),
      officerArrivalPhotoUrl: ImageUtils.resolveImageUrl(json['officer_arrival_photo_url']?.toString()),
      visitArrivalNotes: json['visit_arrival_notes']?.toString(),
      officerLatitude: (officerLoc?['latitude'] as num?)?.toDouble(),
      officerLongitude: (officerLoc?['longitude'] as num?)?.toDouble(),
      officerUpdatedAgo: officerLoc?['updated_ago']?.toString(),
      distanceToCustomerKm: (officerLoc?['distance_to_customer_km'] as num?)?.toDouble(),
      trail: rawTrail
          .whereType<Map<String, dynamic>>()
          .map(TrackingPoint.fromJson)
          .toList(),
    );
  }
}
