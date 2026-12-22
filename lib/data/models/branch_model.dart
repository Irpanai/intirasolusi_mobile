class BranchSummaryModel {
  final int id;
  final String code;
  final String name;
  final String? phone;
  final String? address;
  final double? latitude;
  final double? longitude;

  BranchSummaryModel({
    required this.id,
    required this.code,
    required this.name,
    this.phone,
    this.address,
    this.latitude,
    this.longitude,
  });

  factory BranchSummaryModel.fromJson(Map<String, dynamic> json) {
    return BranchSummaryModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      code: json['code']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      phone: json['phone']?.toString(),
      address: json['address']?.toString(),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'name': name,
        'phone': phone,
        'address': address,
        'latitude': latitude,
        'longitude': longitude,
      };
}

class BranchModel {
  final int id;
  final String code;
  final String name;
  final String branchType;
  final String? branchTypeLabel;
  final bool isHeadOffice;
  final int? parentId;
  final BranchSummaryModel? parentBranch;
  final List<BranchSummaryModel> childBranches;
  final String? address;
  final String? phone;
  final String? email;
  final String? city;
  final String? province;
  final double? latitude;
  final double? longitude;
  final String? operatingHours;
  final bool isActive;
  final bool supportsHomePickup;
  final double? distance;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  BranchModel({
    required this.id,
    required this.code,
    required this.name,
    this.branchType = 'BRANCH',
    this.branchTypeLabel,
    this.isHeadOffice = false,
    this.parentId,
    this.parentBranch,
    this.childBranches = const [],
    this.address,
    this.phone,
    this.email,
    this.city,
    this.province,
    this.latitude,
    this.longitude,
    this.operatingHours,
    this.isActive = true,
    this.supportsHomePickup = false,
    this.distance,
    this.createdAt,
    this.updatedAt,
  });

  factory BranchModel.fromJson(Map<String, dynamic> json) {
    final branchType = json['branch_type']?.toString() ?? 'BRANCH';
    final code = json['code'] as String;
    final name = json['name'] as String;
    final isHeadOffice = json['is_head_office'] == true || branchType == 'HEAD_OFFICE';
    final isActive = json['is_active'] as bool? ?? true;
    final supportsHomePickup = json['supports_home_pickup'] is bool
        ? json['supports_home_pickup'] as bool
        : (isActive &&
            !isHeadOffice &&
            (code.toUpperCase() == 'BJM-001' || name.toUpperCase().contains('CEMPAKA RAYA')));
    final parentRaw = json['parent_branch'];
    final childrenRaw = json['child_branches'];

    return BranchModel(
      id: json['id'] as int,
      code: code,
      name: name,
      branchType: branchType,
      branchTypeLabel: json['branch_type_label']?.toString(),
      isHeadOffice: isHeadOffice,
      parentId: (json['parent_id'] as num?)?.toInt(),
      parentBranch: parentRaw is Map<String, dynamic>
          ? BranchSummaryModel.fromJson(parentRaw)
          : null,
      childBranches: childrenRaw is List
          ? childrenRaw
              .whereType<Map<String, dynamic>>()
              .map(BranchSummaryModel.fromJson)
              .toList()
          : const [],
      address: json['address'] as String?,
      phone: json['phone'] as String?,
      email: json['email'] as String?,
      city: json['city'] as String?,
      province: json['province'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      operatingHours: json['operating_hours'] as String?,
      isActive: isActive,
      supportsHomePickup: supportsHomePickup,
      distance: (json['distance'] as num?)?.toDouble(),
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'code': code,
      'name': name,
      'branch_type': branchType,
      'branch_type_label': branchTypeLabel,
      'is_head_office': isHeadOffice,
      'parent_id': parentId,
      'parent_branch': parentBranch?.toJson(),
      'child_branches': childBranches.map((c) => c.toJson()).toList(),
      'address': address,
      'phone': phone,
      'email': email,
      'city': city,
      'province': province,
      'latitude': latitude,
      'longitude': longitude,
      'operating_hours': operatingHours,
      'is_active': isActive,
      'supports_home_pickup': supportsHomePickup,
      'distance': distance,
      'created_at': createdAt?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
    };
  }

  String get displayTypeLabel =>
      branchTypeLabel ?? (isHeadOffice ? 'Kantor Induk' : 'Cabang');

  String get distanceText {
    if (distance == null) return '';
    if (distance! < 1) {
      return '${(distance! * 1000).toStringAsFixed(0)} m';
    }
    return '${distance!.toStringAsFixed(1)} km';
  }
}
