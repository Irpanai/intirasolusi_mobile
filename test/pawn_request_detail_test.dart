import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intirasolusi_app/data/models/pawn_request_model.dart';
import 'package:intirasolusi_app/data/repositories/pawn_request_repository.dart';
import 'package:intirasolusi_app/presentation/blocs/pawn_request/pawn_request_bloc.dart';
import 'package:intirasolusi_app/presentation/screens/pawn_request/pawn_request_detail_screen.dart';
import 'package:intirasolusi_app/core/widgets/osm_map_widget.dart';

class _FakePawnRequestRepository extends PawnRequestRepository {
  final String status;

  _FakePawnRequestRepository({this.status = 'APPROVED'});

  @override
  Future<PawnRequestModel> getPawnRequestDetail(String code) async {
    return PawnRequestModel(
      id: 1,
      code: code,
      productName: 'Gadai 30 Hari',
      categoryName: 'HANDPHONE',
      collateralName: 'Infinix GT 30 Pro',
      collateralDescription: 'Fullset mulus',
      estimatedValue: 2500000,
      loanAmount: 1500000,
      branchName: 'KC ANTASARI',
      serviceMethod: 'HOME_PICKUP',
      serviceMethodLabel: 'Jemput ke Rumah',
      pickupAddress: 'Jl. A. Yani Km 5, Banjarmasin',
      pickupLatitude: -3.3186,
      pickupLongitude: 114.5944,
      pickupDistanceKm: 1.2,
      visitStatus: 'ON_THE_WAY',
      visitStatusLabel: 'Petugas Dalam Perjalanan',
      assignedOfficerName: 'Budi Petugas',
      branchLatitude: -3.3250,
      branchLongitude: 114.5900,
      status: status,
      statusLabel: status == 'PENDING' ? 'Menunggu Review' : 'Disetujui',
      createdAt: DateTime(2026, 12, 15, 14, 22),
      approvedAt: status == 'APPROVED' ? DateTime(2026, 12, 15, 14, 25) : null,
    );
  }

  @override
  Future<PawnRequestTrackingModel> getPawnRequestTracking(String code) async {
    return PawnRequestTrackingModel(
      requestCode: code,
      status: status,
      serviceMethod: 'HOME_PICKUP',
      serviceMethodLabel: 'Jemput ke Rumah',
      visitStatus: 'ON_THE_WAY',
      visitStatusLabel: 'Petugas Dalam Perjalanan',
      pickupAddress: 'Jl. A. Yani Km 5, Banjarmasin',
      pickupLatitude: -3.3186,
      pickupLongitude: 114.5944,
      pickupDistanceKm: 1.2,
      branchName: 'KC ANTASARI',
      branchLatitude: -3.3250,
      branchLongitude: 114.5900,
      officerName: 'Budi Petugas',
      officerLatitude: -3.3210,
      officerLongitude: 114.5920,
      officerUpdatedAgo: '1 menit yang lalu',
      distanceToCustomerKm: 0.4,
      trail: [
        TrackingPoint(latitude: -3.3250, longitude: 114.5900),
        TrackingPoint(latitude: -3.3210, longitude: 114.5920),
      ],
    );
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  testWidgets('PawnRequestDetailScreen renders officer pin, omits Kantor Induk, and hides cancel when APPROVED', (tester) async {
    final repo = _FakePawnRequestRepository(status: 'APPROVED');
    final bloc = PawnRequestBloc(repository: repo);

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<PawnRequestBloc>.value(
          value: bloc,
          child: PawnRequestDetailScreen(
            requestCode: 'REQ-20261215-TEST',
            trackingRepository: repo,
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Status'), findsOneWidget);
    expect(find.text('Di Mana Petugas?'), findsOneWidget);
    expect(find.text('Tracking Petugas & Lokasi'), findsOneWidget);
    expect(find.text('LIVE'), findsOneWidget);
    expect(find.byIcon(Icons.refresh), findsNothing);
    expect(find.text('Petugas: Budi Petugas'), findsOneWidget);
    expect(find.textContaining('Posisi petugas:'), findsNothing);
    expect(find.byIcon(Icons.directions_bike_rounded), findsAtLeastNWidgets(1));
    expect(find.byIcon(Icons.location_on_rounded), findsOneWidget);
    expect(find.text('Kantor Induk'), findsNothing);
    expect(find.text('Batalkan Pengajuan'), findsNothing);
    expect(find.text('Jarak petugas ke lokasi Anda: 0.4 km'), findsOneWidget);
    final mapWidget = tester.widget<OsmMapWidget>(find.byType(OsmMapWidget));
    expect(mapWidget.guideLinePoints, isEmpty);
    expect(mapWidget.trailPoints, isEmpty);
  });

  testWidgets('PawnRequestDetailScreen allows cancel on PENDING and hides cancel on REVIEWING', (tester) async {
    final pendingRepo = _FakePawnRequestRepository(status: 'PENDING');
    final pendingBloc = PawnRequestBloc(repository: pendingRepo);

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<PawnRequestBloc>.value(
          value: pendingBloc,
          child: PawnRequestDetailScreen(
            requestCode: 'REQ-20261215-PEND',
            trackingRepository: pendingRepo,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Batalkan Pengajuan'), findsOneWidget);

    final reviewRepo = _FakePawnRequestRepository(status: 'REVIEWING');
    final reviewBloc = PawnRequestBloc(repository: reviewRepo);

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<PawnRequestBloc>.value(
          value: reviewBloc,
          child: PawnRequestDetailScreen(
            requestCode: 'REQ-20261215-REV',
            trackingRepository: reviewRepo,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Batalkan Pengajuan'), findsNothing);
  });
}
