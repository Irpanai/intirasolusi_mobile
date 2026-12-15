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
      status: 'APPROVED',
      statusLabel: 'Disetujui',
      createdAt: DateTime(2026, 12, 15, 14, 22),
      approvedAt: DateTime(2026, 12, 15, 14, 25),
    );
  }

  @override
  Future<PawnRequestTrackingModel> getPawnRequestTracking(String code) async {
    return PawnRequestTrackingModel(
      requestCode: code,
      status: 'APPROVED',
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

  testWidgets('PawnRequestDetailScreen renders all sections and map for HOME_PICKUP without Duplicate GlobalKey', (tester) async {
    final repo = _FakePawnRequestRepository();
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
    expect(find.text('Informasi Barang'), findsOneWidget);
    expect(find.text('Tracking Petugas & Lokasi'), findsOneWidget);
    expect(find.text('Informasi Pinjaman'), findsOneWidget);
    expect(find.text('Riwayat'), findsOneWidget);
    expect(find.text('Jarak petugas ke lokasi Anda: 0.4 km'), findsOneWidget);
    expect(find.byType(OsmMapWidget), findsOneWidget);
  });
}
