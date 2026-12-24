import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intirasolusi_app/core/utils/formatters.dart';
import 'package:intirasolusi_app/core/utils/pdf_download_helper.dart';
import 'package:intirasolusi_app/data/models/pawn_request_model.dart';
import 'package:intirasolusi_app/data/models/transaction_model.dart';
import 'package:intirasolusi_app/data/repositories/dashboard_repository.dart';
import 'package:intirasolusi_app/data/repositories/pawn_request_repository.dart';
import 'package:intirasolusi_app/presentation/blocs/pawn_request/pawn_request_bloc.dart';
import 'package:intirasolusi_app/presentation/screens/pawn_request/pawn_request_detail_screen.dart';

class _AutoRefreshFakeRepo extends PawnRequestRepository {
  int detailCallCount = 0;

  @override
  Future<PawnRequestModel> getPawnRequestDetail(String code) async {
    detailCallCount++;
    final isSecondOrLater = detailCallCount >= 2;
    return PawnRequestModel(
      id: 1,
      code: code,
      productName: 'Gadai 15 Hari',
      categoryName: 'ANDROID',
      collateralName: 'Samsung S',
      estimatedValue: 6000000,
      loanAmount: 4000000,
      branchName: 'KC CEMPAKA RAYA',
      serviceMethod: 'HOME_PICKUP',
      serviceMethodLabel: 'Jemput ke Rumah',
      visitStatus: 'ARRIVED',
      visitStatusLabel: 'Petugas Tiba di Lokasi',
      status: isSecondOrLater ? 'APPROVED' : 'REVIEWING',
      statusLabel: isSecondOrLater ? 'Disetujui' : 'Sedang Direview',
      createdAt: DateTime(2026, 12, 24, 13, 50),
      approvedAt: isSecondOrLater ? DateTime(2026, 12, 24, 13, 55) : null,
    );
  }

  @override
  Future<PawnRequestTrackingModel> getPawnRequestTracking(String code) async {
    return PawnRequestTrackingModel(
      requestCode: code,
      status: detailCallCount >= 2 ? 'APPROVED' : 'REVIEWING',
      serviceMethod: 'HOME_PICKUP',
      serviceMethodLabel: 'Jemput ke Rumah',
      visitStatus: 'ARRIVED',
      visitStatusLabel: 'Petugas Tiba di Lokasi',
      officerName: 'ANDINI FITRIANI',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  test('Formatters.calendarDaysUntil counts full calendar days regardless of current time', () {
    final afternoon = DateTime(2026, 12, 24, 14, 8, 36);
    expect(Formatters.calendarDaysUntil('2027-01-07', referenceDate: afternoon), 14);
    expect(Formatters.calendarDaysUntil('2026-12-24', referenceDate: afternoon), 0);
    expect(Formatters.calendarDaysUntil('2026-12-23', referenceDate: afternoon), -1);
  });

  test('Transaction models compute 14 days remaining for dueDate 14 calendar days ahead', () {
    final today = DateTime.now();
    final target = DateTime(today.year, today.month, today.day).add(const Duration(days: 14));
    final dueDateStr =
        '${target.year.toString().padLeft(4, '0')}-${target.month.toString().padLeft(2, '0')}-${target.day.toString().padLeft(2, '0')}';

    final tx = TransactionModel.fromJson({
      'id': 1,
      'transaction_code': 'BJM-001-26-0006',
      'status': 'ACTIVE',
      'loan_amount': 4000000,
      'due_date': dueDateStr,
      'days_until_due': 13, // stale truncated value
    });

    final detail = TransactionDetailModel.fromJson({
      'id': 1,
      'transaction_code': 'BJM-001-26-0006',
      'status': 'ACTIVE',
      'loan_amount': 4000000,
      'due_date': dueDateStr,
      'days_until_due': 13,
    });

    final active = ActiveTransaction.fromJson({
      'transaction_code': 'BJM-001-26-0006',
      'collateral_name': 'Samsung s',
      'loan_amount': 4000000,
      'status': 'ACTIVE',
      'due_date': dueDateStr,
      'days_until_due': 13,
    });

    expect(tx.daysUntilDue, 14);
    expect(detail.daysUntilDue, 14);
    expect(active.daysUntilDue, 14);
    expect(tx.isOverdue, isFalse);
  });

  testWidgets('PawnRequestDetailScreen auto-refreshes status silently without showing loading spinner', (tester) async {
    final repo = _AutoRefreshFakeRepo();
    final bloc = PawnRequestBloc(repository: repo);

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<PawnRequestBloc>.value(
          value: bloc,
          child: PawnRequestDetailScreen(
            requestCode: 'REQ-20261224-FTGI',
            trackingRepository: repo,
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Sedang Direview'), findsOneWidget);
    expect(repo.detailCallCount, 1);

    // Advance 8 seconds so the periodic auto-refresh timer triggers silently
    await tester.pump(const Duration(seconds: 8));
    await tester.pump(const Duration(milliseconds: 200));

    expect(repo.detailCallCount, greaterThanOrEqualTo(2));
    expect(find.text('Disetujui'), findsOneWidget);
  });

  test('PdfDownloadHelper writes PDF locally on desktop/test fallback and handles Android channel', () async {
    final result = await PdfDownloadHelper.saveAndOpenPdf(
      fileName: 'Akad_Gadai_Digital_BJM-001-26-0006.pdf',
      bytes: Uint8List.fromList([0x25, 0x50, 0x44, 0x46]),
    );
    expect(result.fileName, 'Akad_Gadai_Digital_BJM-001-26-0006.pdf');
    expect(result.displayPath, contains('Akad_Gadai_Digital_BJM-001-26-0006.pdf'));
  });
}
