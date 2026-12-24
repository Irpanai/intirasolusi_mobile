import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../../../core/network/api_client.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/errors/exceptions.dart';
import '../../models/transaction_model.dart';

abstract class TransactionRemoteDataSource {
  Future<List<TransactionModel>> getTransactions({
    int? page,
    int? perPage,
    String? status,
  });

  Future<TransactionDetailModel> getTransactionDetail(String code);

  Future<List<TransactionHistoryModel>> getTransactionHistory(String code);

  Future<TransactionDetailModel> signAkad(
    String code, {
    required String signatureBase64,
  });

  Future<String> getAkadPdfSignedUrl(String code);

  Future<Uint8List> downloadAkadPdfBytes(String code);
}

class TransactionRemoteDataSourceImpl implements TransactionRemoteDataSource {
  final ApiClient _apiClient;

  TransactionRemoteDataSourceImpl({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  @override
  Future<List<TransactionModel>> getTransactions({
    int? page,
    int? perPage,
    String? status,
  }) async {
    try {
      final response = await _apiClient.get(
        ApiEndpoints.transactions,
        queryParams: {
          if (page != null) 'page': page,
          if (perPage != null) 'per_page': perPage,
          if (status != null) 'status': status,
        },
      );

      print('Transaction API Response Status: ${response.statusCode}');
      print('Transaction API Response Data: ${response.data}');

      if (response.statusCode == 200) {
        // Handle Laravel paginated response: {data: {data: [...], current_page: 1, ...}}
        final responseData = response.data['data'];
        print('Response data type: ${responseData.runtimeType}');
        print('Response data content: $responseData');
        
        final List<dynamic> data;
        if (responseData is Map<String, dynamic> && responseData.containsKey('data')) {
          // Paginated response
          data = responseData['data'] as List<dynamic>;
        } else if (responseData is List) {
          // Non-paginated response
          data = responseData;
        } else {
          data = [];
        }
        print('Parsed transactions count: ${data.length}');
        return data.map((e) => TransactionModel.fromJson(e)).toList();
      } else {
        throw ServerException(
          message: 'Gagal mengambil data transaksi',
          statusCode: response.statusCode,
        );
      }
    } catch (e, stackTrace) {
      print('Transaction Datasource Error: $e');
      print('StackTrace: $stackTrace');
      if (e is ServerException) rethrow;
      if (e is DioException) {
        final statusCode = e.response?.statusCode;
        final message = e.response?.data?['message'] ?? e.message;
        print('Dio Error: statusCode=$statusCode, message=$message');
        if (statusCode == 401) {
          throw ServerException(message: 'Sesi habis, silakan login ulang', statusCode: 401);
        } else if (statusCode == 403) {
          throw ServerException(message: 'Akses ditolak', statusCode: 403);
        } else if (statusCode == 404) {
          throw ServerException(message: 'Data tidak ditemukan', statusCode: 404);
        } else if (statusCode == 500) {
          throw ServerException(message: 'Server error, coba lagi nanti', statusCode: 500);
        }
        throw ServerException(message: 'Gagal memuat: $message', statusCode: statusCode);
      }
      throw ServerException(message: 'Terjadi kesalahan: $e');
    }
  }

  @override
  Future<TransactionDetailModel> getTransactionDetail(String code) async {
    try {
      print('Loading transaction detail for code: $code');
      final response = await _apiClient.get(
        ApiEndpoints.transactionDetail(code),
      );

      print('Transaction Detail API Response Status: ${response.statusCode}');
      print('Transaction Detail API Response Data: ${response.data}');

      if (response.statusCode == 200) {
        final data = response.data['data'];
        print('Detail data type: ${data.runtimeType}');
        print('Detail data content: $data');
        return TransactionDetailModel.fromJson(data);
      } else {
        throw ServerException(
          message: 'Gagal mengambil detail transaksi',
          statusCode: response.statusCode,
        );
      }
    } catch (e, stackTrace) {
      print('Transaction Detail Datasource Error: $e');
      print('StackTrace: $stackTrace');
      if (e is ServerException) rethrow;
      if (e is DioException) {
        final statusCode = e.response?.statusCode;
        final message = e.response?.data?['message'] ?? e.message;
        print('Dio Error: statusCode=$statusCode, message=$message');
        print('Response Data: ${e.response?.data}');
        if (statusCode == 401) {
          throw ServerException(message: 'Sesi habis, silakan login ulang', statusCode: 401);
        } else if (statusCode == 404) {
          throw ServerException(message: 'Transaksi tidak ditemukan', statusCode: 404);
        } else if (statusCode == 500) {
          throw ServerException(message: 'Server error. Coba beberapa saat lagi', statusCode: 500);
        }
        throw ServerException(message: 'Gagal memuat detail: $message', statusCode: statusCode);
      }
      throw ServerException(message: 'Terjadi kesalahan: $e');
    }
  }

  @override
  Future<List<TransactionHistoryModel>> getTransactionHistory(
      String code) async {
    try {
      final response = await _apiClient.get(
        ApiEndpoints.transactionHistory(code),
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = response.data['data'];
        return data.map((e) => TransactionHistoryModel.fromJson(e)).toList();
      } else {
        throw ServerException(
          message: 'Gagal mengambil riwayat transaksi',
          statusCode: response.statusCode,
        );
      }
    } catch (e) {
      if (e is ServerException) rethrow;
      throw ServerException(message: 'Terjadi kesalahan');
    }
  }

  @override
  Future<TransactionDetailModel> signAkad(
    String code, {
    required String signatureBase64,
  }) async {
    try {
      final response = await _apiClient.post(
        ApiEndpoints.transactionSignAkad(code),
        data: {'signature_base64': signatureBase64},
      );

      if (response.statusCode == 200) {
        return TransactionDetailModel.fromJson(response.data['data']);
      } else {
        throw ServerException(
          message: response.data?['message']?.toString() ?? 'Gagal menandatangani akad',
          statusCode: response.statusCode,
        );
      }
    } catch (e) {
      if (e is ServerException) rethrow;
      if (e is DioException) {
        final msg = e.response?.data?['message']?.toString() ?? e.message ?? 'Gagal menyimpan tanda tangan';
        throw ServerException(message: msg, statusCode: e.response?.statusCode);
      }
      throw ServerException(message: 'Gagal menyimpan tanda tangan');
    }
  }

  @override
  Future<String> getAkadPdfSignedUrl(String code) async {
    try {
      final response = await _apiClient.get(
        ApiEndpoints.transactionAkadPdfUrl(code),
      );
      if (response.statusCode == 200 && response.data['data']?['url'] != null) {
        return response.data['data']['url'].toString();
      }
      throw ServerException(
        message: 'Gagal membuat tautan PDF akad',
        statusCode: response.statusCode,
      );
    } catch (e) {
      if (e is ServerException) rethrow;
      throw ServerException(message: 'Gagal mengunduh PDF akad');
    }
  }

  @override
  Future<Uint8List> downloadAkadPdfBytes(String code) async {
    try {
      final response = await _apiClient.dio.get<List<int>>(
        ApiEndpoints.transactionAkadPdf(code),
        options: Options(
          responseType: ResponseType.bytes,
          headers: {'Accept': 'application/pdf'},
        ),
      );

      final raw = response.data;
      if (response.statusCode == 200 && raw != null && raw.isNotEmpty) {
        final bytes = Uint8List.fromList(raw);
        // Pastikan payload benar-benar berkas PDF (%PDF)
        final isPdfHeader = bytes.length >= 4 &&
            bytes[0] == 0x25 &&
            bytes[1] == 0x50 &&
            bytes[2] == 0x44 &&
            bytes[3] == 0x46;
        if (isPdfHeader) {
          return bytes;
        }
      }

      throw ServerException(
        message: 'File PDF akad tidak valid atau kosong',
        statusCode: response.statusCode,
      );
    } catch (e) {
      if (e is ServerException) rethrow;
      if (e is DioException) {
        throw ServerException(
          message: 'Gagal mengunduh PDF akad (HTTP ${e.response?.statusCode ?? '-'})',
          statusCode: e.response?.statusCode,
        );
      }
      throw ServerException(message: 'Gagal mengunduh PDF akad');
    }
  }
}
