import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intirasolusi_app/config/theme/app_theme.dart';
import 'package:intirasolusi_app/core/constants/app_constants.dart';
import 'package:intirasolusi_app/core/widgets/app_button.dart';
import 'package:intirasolusi_app/data/models/branch_model.dart';
import 'package:intirasolusi_app/data/models/pawn_request_model.dart';
import 'package:intirasolusi_app/data/models/product_model.dart';
import 'package:intirasolusi_app/data/models/transaction_model.dart';
import 'package:intirasolusi_app/data/repositories/pawn_request_repository.dart';
import 'package:intirasolusi_app/presentation/blocs/pawn_request/pawn_request_bloc.dart';
import 'package:intirasolusi_app/presentation/screens/pawn_request/pawn_request_create_screen.dart';
import 'package:intirasolusi_app/presentation/screens/pawn_request/pawn_request_detail_screen.dart';

class _FakeVerificationRepository extends PawnRequestRepository {
  @override
  Future<List<ProductModel>> getProducts({bool forceRefresh = false}) async {
    return [
      ProductModel.fromJson({
        'id': 1,
        'name': 'Gadai Reguler 30 Hari',
        'code': 'REG-30',
        'interest_rate': 1.5,
        'tenor_days': 30,
      }),
    ];
  }

  @override
  Future<List<CollateralCategoryModel>> getCategories() async {
    return [
      CollateralCategoryModel.fromJson({
        'id': 1,
        'name': 'Elektronik',
        'code': 'ELK',
      }),
    ];
  }

  @override
  Future<List<BranchModel>> getBranches() async {
    return [
      BranchModel.fromJson({
        'id': 1,
        'name': 'KC PERDAGANGAN',
        'code': 'BJM-002',
        'is_active': true,
        'supports_home_pickup': false,
      }),
      BranchModel.fromJson({
        'id': 2,
        'name': 'KC CEMPAKA RAYA',
        'code': 'BJM-001',
        'is_active': true,
        'supports_home_pickup': true,
      }),
    ];
  }

  @override
  Future<PawnRequestModel> getPawnRequestDetail(String code) async {
    return PawnRequestModel(
      id: 55,
      code: code,
      collateralName: 'Kamera Mirrorless',
      loanAmount: 3500000,
      status: 'APPROVED',
      statusLabel: 'Disetujui',
      serviceMethod: 'HOME_PICKUP',
      serviceMethodLabel: 'Jemput ke Rumah',
      visitStatus: 'ARRIVED',
      visitStatusLabel: 'Petugas Tiba di Lokasi',
      assignedOfficerName: 'Ahmad FO',
      assignedOfficerPhotoUrl: 'https://test.gadaiintira.com/storage/fo/ahmad.jpg',
      officerArrivalPhotoUrl: 'https://test.gadaiintira.com/storage/arrival/fo_arrived.jpg',
      visitArrivalNotes: 'Sudah di depan pagar hitam',
      verificationSelfieUrl: 'https://test.gadaiintira.com/storage/selfie/user_item.jpg',
      createdAt: DateTime(2026, 12, 22, 8, 0),
    );
  }

  @override
  Future<PawnRequestTrackingModel> getPawnRequestTracking(String code) async {
    return PawnRequestTrackingModel(
      requestCode: code,
      status: 'APPROVED',
      serviceMethod: 'HOME_PICKUP',
      serviceMethodLabel: 'Jemput ke Rumah',
      visitStatus: 'ARRIVED',
      visitStatusLabel: 'Petugas Tiba di Lokasi',
      officerName: 'Ahmad FO',
      officerPhotoUrl: 'https://test.gadaiintira.com/storage/fo/ahmad.jpg',
      officerArrivalPhotoUrl: 'https://test.gadaiintira.com/storage/arrival/fo_arrived.jpg',
      visitArrivalNotes: 'Sudah di depan pagar hitam',
    );
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  test('TransactionDetailModel parses digital_akad and fo_photo_url', () {
    final model = TransactionDetailModel.fromJson({
      'id': 10,
      'transaction_code': 'BJM-001-26-0001',
      'status': 'ACTIVE',
      'collateral_name': 'Laptop Pro',
      'loan_amount': 2000000,
      'fo_name': 'Petugas Intira',
      'fo_photo_url': '/storage/fo/avatar.jpg',
      'digital_akad': {
        'is_signed': true,
        'signed_at': '22 December 2026, 08:00',
        'signature_url': '/storage/ttd/1.png',
        'verification_token': 'abcdef1234567890',
        'qr_payload': 'https://test.gadaiintira.com/verify-akad/abcdef1234567890',
      },
    });

    expect(model.foName, equals('Petugas Intira'));
    expect(model.foPhotoUrl, contains('/storage/fo/avatar.jpg'));
    expect(model.digitalAkad, isNotNull);
    expect(model.digitalAkad!.isSigned, isTrue);
    expect(model.digitalAkad!.signedAt, equals('22 December 2026, 08:00'));
    expect(model.digitalAkad!.verificationToken, equals('abcdef1234567890'));
    expect(model.digitalAkad!.qrPayload, contains('/verify-akad/abcdef1234567890'));
  });

  test('PawnRequestModel & TrackingModel parse verification selfie and FO arrival photo', () {
    final req = PawnRequestModel.fromJson({
      'id': 55,
      'request_code': 'REQ-VERIF-001',
      'collateral_name': 'Kamera Mirrorless',
      'requested_loan_amount': 3500000,
      'status': 'APPROVED',
      'service_method': 'HOME_PICKUP',
      'visit_status': 'ARRIVED',
      'visit_status_label': 'Petugas Tiba di Lokasi',
      'verification_selfie_url': '/storage/selfie/user_item.jpg',
      'officer_arrival_photo_url': '/storage/arrival/fo_arrived.jpg',
      'visit_arrival_notes': 'Sudah di depan pagar hitam',
      'assigned_officer': {
        'id': 7,
        'name': 'Ahmad FO',
        'photo_url': '/storage/fo/ahmad.jpg',
        'phone': '08123456789',
      },
    });

    expect(req.verificationSelfieUrl, contains('/storage/selfie/user_item.jpg'));
    expect(req.assignedOfficerPhotoUrl, contains('/storage/fo/ahmad.jpg'));
    expect(req.officerArrivalPhotoUrl, contains('/storage/arrival/fo_arrived.jpg'));
    expect(req.visitArrivalNotes, equals('Sudah di depan pagar hitam'));

    final tracking = PawnRequestTrackingModel.fromJson({
      'request_code': 'REQ-VERIF-001',
      'status': 'APPROVED',
      'service_method': 'HOME_PICKUP',
      'visit_status': 'ARRIVED',
      'visit_status_label': 'Petugas Tiba di Lokasi',
      'officer_arrival_photo_url': '/storage/arrival/fo_arrived.jpg',
      'visit_arrival_notes': 'Sudah di depan pagar hitam',
      'officer': {
        'id': 7,
        'name': 'Ahmad FO',
        'photo_url': '/storage/fo/ahmad.jpg',
      },
    });

    expect(tracking.officerPhotoUrl, contains('/storage/fo/ahmad.jpg'));
    expect(tracking.officerArrivalPhotoUrl, contains('/storage/arrival/fo_arrived.jpg'));
    expect(tracking.visitArrivalNotes, equals('Sudah di depan pagar hitam'));
  });

  testWidgets('PawnRequestDetailScreen shows verification selfie and FO arrival verification card', (tester) async {
    final repo = _FakeVerificationRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<PawnRequestBloc>(
          create: (_) => PawnRequestBloc(repository: repo),
          child: PawnRequestDetailScreen(
            requestCode: 'REQ-VERIF-001',
            trackingRepository: repo,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Foto Verifikasi Petugas Tiba'), findsOneWidget);
    expect(find.text('Sudah di depan pagar hitam'), findsOneWidget);
    expect(find.text('Foto Verifikasi Selfie & Barang'), findsOneWidget);
  });

  testWidgets('PawnRequestCreateScreen step 1 fits compact 320px width and preserves bottom padding without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(bottom: 34);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.resetPadding();
    });

    final repo = _FakeVerificationRepository();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: BlocProvider<PawnRequestBloc>(
          create: (_) => PawnRequestBloc(repository: repo),
          child: const PawnRequestCreateScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Ajukan Gadai Online'), findsOneWidget);
    expect(find.text('Langkah 1/3 • Informasi Barang & Layanan'), findsOneWidget);
    expect(find.text('Lanjut ke Foto Barang'), findsOneWidget);

    // Ensure button and AppButton render with non-clipped height >= 48 under AppTheme.light
    final nextButtonRect = tester.getRect(find.widgetWithText(ElevatedButton, 'Lanjut ke Foto Barang'));
    expect(nextButtonRect.height, greaterThanOrEqualTo(48));
  });

  testWidgets('AppButton expands cleanly without vertical clipping under text scaling', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(1.25)),
          child: Scaffold(
            body: Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: AppButton(
                  text: 'Simpan & Lanjutkan Verifikasi',
                  icon: Icons.check,
                  width: double.infinity,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Simpan & Lanjutkan Verifikasi'), findsOneWidget);
  });

  test('AppConstants enforces min 4 and max 8 photos & BranchModel restricts home pickup to Cempaka Raya', () {
    expect(AppConstants.minPhotos, equals(4));
    expect(AppConstants.maxPhotos, equals(8));

    final cempaka = BranchModel.fromJson({
      'id': 2,
      'code': 'BJM-001',
      'name': 'KC CEMPAKA RAYA',
      'is_active': true,
    });
    final perdag = BranchModel.fromJson({
      'id': 3,
      'code': 'BJM-002',
      'name': 'KC PERDAGANGAN',
      'is_active': true,
    });

    expect(cempaka.supportsHomePickup, isTrue);
    expect(perdag.supportsHomePickup, isFalse);
  });

  testWidgets('PawnRequestCreateScreen selects KC Cempaka Raya when Jemput ke Rumah is chosen', (tester) async {
    final repo = _FakeVerificationRepository();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: BlocProvider<PawnRequestBloc>(
          create: (_) => PawnRequestBloc(repository: repo),
          child: const PawnRequestCreateScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.ensureVisible(find.text('Jemput ke Rumah'));
    await tester.tap(find.text('Jemput ke Rumah'));
    await tester.pump();

    expect(
      find.text('Untuk sementara waktu, layanan Jemput ke Rumah hanya dilayani oleh KC Cempaka Raya (maksimal radius 15 km)'),
      findsOneWidget,
    );
    expect(find.text('KC CEMPAKA RAYA'), findsOneWidget);
  });
}
