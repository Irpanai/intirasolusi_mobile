import '../../core/constants/api_endpoints.dart';
import '../../core/network/api_client.dart';

class AppNotificationModel {
  final int id;
  final String type;
  final String title;
  final String body;
  final String? route;
  final Map<String, dynamic>? data;
  final bool isRead;
  final DateTime? readAt;
  final DateTime? createdAt;

  const AppNotificationModel({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    this.route,
    this.data,
    required this.isRead,
    this.readAt,
    this.createdAt,
  });

  factory AppNotificationModel.fromJson(Map<String, dynamic> json) {
    return AppNotificationModel(
      id: (json['id'] as num).toInt(),
      type: json['type']?.toString() ?? 'info',
      title: json['title']?.toString() ?? '',
      body: json['body']?.toString() ?? '',
      route: json['route']?.toString(),
      data: json['data'] is Map
          ? Map<String, dynamic>.from(json['data'] as Map)
          : null,
      isRead: json['is_read'] == true,
      readAt: json['read_at'] != null
          ? DateTime.tryParse(json['read_at'].toString())
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }
}

class NotificationListResponse {
  final List<AppNotificationModel> items;
  final int unreadCount;

  const NotificationListResponse({
    required this.items,
    required this.unreadCount,
  });
}

class NotificationRepository {
  final ApiClient _apiClient;

  NotificationRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  Future<void> saveFcmToken(String token) async {
    await _apiClient.post(
      ApiEndpoints.fcmToken,
      data: {'fcm_token': token},
    );
  }

  Future<void> deleteFcmToken([String? token]) async {
    await _apiClient.delete(
      ApiEndpoints.fcmToken,
      data: token != null ? {'fcm_token': token} : null,
    );
  }

  Future<NotificationListResponse> getNotifications({
    int page = 1,
    int perPage = 30,
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.notifications,
      queryParams: {
        'page': page,
        'per_page': perPage,
      },
    );

    final data = response.data['data'] as Map<String, dynamic>? ?? {};
    final rawItems = data['items'] as List<dynamic>? ?? [];

    return NotificationListResponse(
      items: rawItems
          .whereType<Map>()
          .map((e) =>
              AppNotificationModel.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      unreadCount: (data['unread_count'] as num?)?.toInt() ?? 0,
    );
  }

  Future<void> markAsRead(int id) async {
    await _apiClient.post(ApiEndpoints.notificationRead(id));
  }

  Future<void> markAllAsRead() async {
    await _apiClient.post(ApiEndpoints.notificationsReadAll);
  }
}
