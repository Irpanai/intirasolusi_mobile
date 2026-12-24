import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../config/theme/app_colors.dart';
import '../../../core/widgets/loading_widget.dart';
import '../../../core/widgets/error_widget.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/osm_map_widget.dart';
import '../../../data/models/pawn_request_model.dart';
import '../../../data/repositories/pawn_request_repository.dart';
import '../../blocs/pawn_request/pawn_request_bloc.dart';

class PawnRequestDetailScreen extends StatefulWidget {
  final String requestCode;
  final bool focusTracking;
  final PawnRequestRepository? trackingRepository;

  const PawnRequestDetailScreen({
    super.key,
    required this.requestCode,
    this.focusTracking = false,
    this.trackingRepository,
  });

  @override
  State<PawnRequestDetailScreen> createState() => _PawnRequestDetailScreenState();
}

class _PawnRequestDetailScreenState extends State<PawnRequestDetailScreen>
    with WidgetsBindingObserver {
  late final PawnRequestRepository _trackingRepo =
      widget.trackingRepository ?? PawnRequestRepository();
  final GlobalKey _trackingSectionKey = GlobalKey();
  PawnRequestTrackingModel? _tracking;
  Timer? _autoRefreshTimer;
  bool _isRefreshingTracking = false;
  bool _didAutoScrollTracking = false;
  bool _canAutoRefresh = false;
  bool _isActiveHomePickup = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    context.read<PawnRequestBloc>().add(PawnRequestLoadDetail(code: widget.requestCode));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoRefreshTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted && _canAutoRefresh) {
      _refreshNow();
    }
  }

  void _refreshNow() {
    if (!mounted) return;
    context.read<PawnRequestBloc>().add(
          PawnRequestLoadDetail(code: widget.requestCode, silent: true),
        );
    if (_isActiveHomePickup) {
      _fetchTracking(widget.requestCode);
    }
  }

  void _ensureAutoRefresh(PawnRequestModel request) {
    final st = request.status.toUpperCase();
    final isActiveStatus = st == 'APPROVED' ||
        st == 'REVIEWING' ||
        st == 'PENDING' ||
        st == 'DOCUMENT_REQUIRED';

    _canAutoRefresh = isActiveStatus;
    _isActiveHomePickup = request.isHomePickup;

    if (request.isHomePickup && _tracking == null && !_isRefreshingTracking) {
      _fetchTracking(request.code);
    }

    if (!isActiveStatus) {
      _autoRefreshTimer?.cancel();
      _autoRefreshTimer = null;
      return;
    }

    _autoRefreshTimer ??= Timer.periodic(const Duration(seconds: 8), (_) {
      if (mounted) _refreshNow();
    });
  }

  Future<void> _fetchTracking(String code) async {
    if (_isRefreshingTracking) return;
    setState(() => _isRefreshingTracking = true);
    try {
      final result = await _trackingRepo.getPawnRequestTracking(code);
      if (mounted) {
        setState(() {
          _tracking = result;
        });
      }
    } catch (_) {
      // Abaikan error polling sementara agar UI tetap halus
    } finally {
      if (mounted) {
        setState(() => _isRefreshingTracking = false);
      }
    }
  }

  void _scrollToTrackingSection() {
    final ctx = _trackingSectionKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _onWhereIsOfficerTap(PawnRequestModel request) async {
    _scrollToTrackingSection();
    await _fetchTracking(request.code);
    if (!mounted) return;
    final t = _tracking;
    final officerName = t?.officerName ?? request.assignedOfficerName;
    final dist = t?.distanceToCustomerKm;
    String msg;
    if (t?.officerLatitude != null && t?.officerLongitude != null) {
      msg = '${officerName ?? 'Petugas'} (${t?.visitStatusLabel ?? 'Sedang menuju lokasi'})'
          '${dist != null ? ' • Jarak ${dist.toStringAsFixed(1)} km dari Anda' : ''}'
          '${t?.officerUpdatedAgo != null ? ' (${t!.officerUpdatedAgo})' : ''}';
    } else if (officerName != null) {
      msg = '$officerName ditugaskan • Menunggu petugas mengaktifkan GPS live.';
    } else {
      msg = t?.visitStatusLabel ?? 'Menunggu cabang menugaskan petugas lapangan.';
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: const Color(0xFF15803D),
          duration: const Duration(seconds: 3),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: BlocConsumer<PawnRequestBloc, PawnRequestState>(
        listener: (context, state) {
          if (state is PawnRequestCancelSuccess) {
            Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Pengajuan berhasil dibatalkan'),
                backgroundColor: AppColors.success,
              ),
            );
          } else if (state is PawnRequestError) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.message),
                backgroundColor: Colors.red,
              ),
            );
          }
        },
        builder: (context, state) {
          if (state is PawnRequestLoading) {
            return const LoadingWidget(message: 'Memuat detail...');
          }

          if (state is PawnRequestError) {
            return AppErrorWidget(
              message: state.message,
              onRetry: () => context.read<PawnRequestBloc>().add(
                    PawnRequestLoadDetail(code: widget.requestCode),
                  ),
            );
          }

          if (state is PawnRequestDetailLoaded) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              _ensureAutoRefresh(state.request);
              if (widget.focusTracking && !_didAutoScrollTracking && state.request.isHomePickup) {
                _didAutoScrollTracking = true;
                _scrollToTrackingSection();
              }
            });
            return _buildContent(context, state.request);
          }

          return const LoadingWidget(message: 'Memuat...');
        },
      ),
    );
  }

  Widget _buildContent(BuildContext context, PawnRequestModel request) {
    return Column(
      children: [
        _buildHeader(context),
        Expanded(
          child: SingleChildScrollView(
            child: _buildBody(context, request),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF14532D), // Deep green 900
            Color(0xFF15803D), // Emerald 700
          ],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(30),
          bottomRight: Radius.circular(30),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          child: Row(
            children: [
              GestureDetector(
                onTap: () => Navigator.pop(context),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.25),
                      width: 1,
                    ),
                  ),
                  child: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Detail Pengajuan',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Informasi pengajuan & status verifikasi',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTicketSummaryCard(BuildContext context, PawnRequestModel request) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.confirmation_number_outlined,
                  color: Color(0xFF15803D),
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'NO. TIKET PENGAJUAN',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textMuted,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      request.code,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: request.code));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Kode tiket disalin'),
                      duration: Duration(seconds: 1),
                    ),
                  );
                },
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.copy_rounded, size: 13, color: AppColors.textSecondary),
                      SizedBox(width: 4),
                      Text(
                        'Salin',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: Colors.grey.shade200),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Nama Barang Jaminan',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      request.collateralName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: request.isHomePickup
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      request.isHomePickup
                          ? Icons.two_wheeler_rounded
                          : Icons.storefront_outlined,
                      size: 13,
                      color: request.isHomePickup
                          ? const Color(0xFF15803D)
                          : AppColors.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      request.isHomePickup ? 'Jemput' : 'Datang Cabang',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: request.isHomePickup
                            ? const Color(0xFF15803D)
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, PawnRequestModel request) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 28 + bottomInset),
      child: Column(
        children: [
          // Ticket & Collateral Header Card
          _buildTicketSummaryCard(context, request),
          const SizedBox(height: 14),

          // Status Card
          _buildStatusCard(request),
          const SizedBox(height: 16),

          // Admin Notes (if any)
          if (request.adminNotes != null && request.adminNotes!.isNotEmpty) ...[
            _buildAdminNotesCard(request.adminNotes!),
            const SizedBox(height: 16),
          ],

          // Rejection Reason (if rejected)
          if (request.status.toUpperCase() == 'REJECTED' &&
              request.rejectionReason != null) ...[
            _buildRejectionCard(request.rejectionReason!),
            const SizedBox(height: 16),
          ],

          // Collateral Info Card
          _buildCollateralCard(request),
          const SizedBox(height: 16),

          // Live Tracking Petugas & Peta Lokasi (TKT-023 / TKT-024)
          if (request.isHomePickup) ...[
            _buildLiveTrackingCard(request),
            if (request.status.toUpperCase() != 'CANCELLED' &&
                request.status.toUpperCase() != 'REJECTED') ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isRefreshingTracking ? null : () => _onWhereIsOfficerTap(request),
                  icon: _isRefreshingTracking
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.my_location, size: 19),
                  label: Text(
                    _isRefreshingTracking ? 'Mencari Posisi Petugas...' : 'Di Mana Petugas?',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF15803D),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 0,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
          ],

          // Loan Info Card
          _buildLoanCard(request),
          const SizedBox(height: 16),

          // Verification Selfie Card (Nasabah & Barang)
          if (request.verificationSelfieUrl != null &&
              request.verificationSelfieUrl!.isNotEmpty) ...[
            _buildVerificationSelfieCard(context, request.verificationSelfieUrl!),
            const SizedBox(height: 16),
          ],

          // Photos Card
          if (request.photos != null && request.photos!.isNotEmpty) ...[
            _buildPhotosCard(request.photos!),
            const SizedBox(height: 16),
          ],

          // Timeline Card
          _buildTimelineCard(request),
          const SizedBox(height: 16),

          // Action Buttons
          if (_canCancel(request.status)) ...[
            _buildActionButtons(context, request),
            const SizedBox(height: 16),
          ],

          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildStatusCard(PawnRequestModel request) {
    final statusInfo = _getStatusInfo(request.status);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Status',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 14,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: statusInfo.color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      statusInfo.icon,
                      size: 16,
                      color: statusInfo.color,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      request.statusLabel ?? _getStatusLabel(request.status),
                      style: TextStyle(
                        color: statusInfo.color,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          // Progress Tracker
          _buildProgressTracker(request.status),
        ],
      ),
    );
  }

  Widget _buildProgressTracker(String status) {
    final currentStep = _getProgressStep(status);
    
    return Row(
      children: [
        _buildProgressStep(1, 'Dikirim', currentStep >= 1),
        _buildProgressLine(currentStep >= 2),
        _buildProgressStep(2, 'Review', currentStep >= 2),
        _buildProgressLine(currentStep >= 3),
        _buildProgressStep(3, 'Keputusan', currentStep >= 3),
        _buildProgressLine(currentStep >= 4),
        _buildProgressStep(4, 'Selesai', currentStep >= 4),
      ],
    );
  }

  Widget _buildProgressStep(int step, String label, bool isActive) {
    return Column(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: isActive ? AppColors.primary : Colors.grey.shade200,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: isActive
                ? const Icon(Icons.check, color: Colors.white, size: 16)
                : Text(
                    '$step',
                    style: TextStyle(
                      color: Colors.grey.shade500,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: isActive ? AppColors.textPrimary : AppColors.textMuted,
            fontWeight: isActive ? FontWeight.w500 : FontWeight.normal,
          ),
        ),
      ],
    );
  }

  Widget _buildProgressLine(bool isActive) {
    return Expanded(
      child: Container(
        height: 2,
        margin: const EdgeInsets.only(bottom: 20),
        color: isActive ? AppColors.primary : Colors.grey.shade200,
      ),
    );
  }

  Widget _buildAdminNotesCard(String notes) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amber.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: Colors.amber.shade700, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Catatan dari Admin',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.amber.shade800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  notes,
                  style: TextStyle(
                    color: Colors.amber.shade700,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRejectionCard(String reason) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.cancel_outlined, color: Colors.red.shade700, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Alasan Penolakan',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.red.shade800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  reason,
                  style: TextStyle(
                    color: Colors.red.shade700,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCollateralCard(PawnRequestModel request) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.diamond, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Informasi Barang',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildInfoRow('Nama Barang', request.collateralName),
          if (request.collateralDescription != null)
            _buildInfoRow('Deskripsi', request.collateralDescription!),
          if (request.categoryName != null)
            _buildInfoRow('Kategori', request.categoryName!),
          if (request.estimatedValue != null)
            _buildInfoRow(
              'Estimasi Nilai',
              Formatters.formatCurrency(request.estimatedValue!),
            ),
        ],
      ),
    );
  }

  Widget _buildLoanCard(PawnRequestModel request) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_balance_wallet, color: AppColors.success, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Informasi Pinjaman',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (request.productName != null)
            _buildInfoRow('Produk', request.productName!),
          _buildInfoRow(
            'Metode Layanan',
            request.isHomePickup ? 'Jemput ke Rumah (Gratis)' : 'Datang ke Cabang',
            valueColor: request.isHomePickup ? const Color(0xFF15803D) : null,
            isBold: request.isHomePickup,
          ),
          if (request.isHomePickup && request.pickupAddress != null)
            _buildInfoRow('Alamat Jemput', request.pickupAddress!),
          if (request.isHomePickup && request.pickupScheduleFormatted != null)
            _buildInfoRow('Jadwal Jemput', request.pickupScheduleFormatted!),
          if (request.isHomePickup && request.pickupNotes != null)
            _buildInfoRow('Patokan Rumah', request.pickupNotes!),
          _buildInfoRow(
            'Pinjaman Diajukan',
            Formatters.formatCurrency(request.loanAmount),
            valueColor: AppColors.primary,
            isBold: true,
          ),
          if (request.branchName != null)
            _buildInfoRow('Cabang Layanan', request.branchName!),
          if (request.notes != null && request.notes!.isNotEmpty)
            _buildInfoRow('Catatan', request.notes!),
        ],
      ),
    );
  }

  Widget _buildLiveTrackingCard(PawnRequestModel request) {
    final t = _tracking;
    final visitStatus = t?.visitStatus ?? request.visitStatus ?? 'WAITING_ASSIGNMENT';
    final visitLabel = t?.visitStatusLabel ?? request.visitStatusLabel ?? 'Menunggu Penugasan Petugas';
    final officerName = t?.officerName ?? request.assignedOfficerName;
    final officerPhotoUrl = t?.officerPhotoUrl ?? request.assignedOfficerPhotoUrl;
    final arrivalPhotoUrl = t?.officerArrivalPhotoUrl ?? request.officerArrivalPhotoUrl;
    final arrivalNotes = t?.visitArrivalNotes ?? request.visitArrivalNotes;
    final custLat = t?.pickupLatitude ?? request.pickupLatitude;
    final custLng = t?.pickupLongitude ?? request.pickupLongitude;
    final brLat = t?.branchLatitude ?? request.branchLatitude;
    final brLng = t?.branchLongitude ?? request.branchLongitude;
    final offLat = t?.officerLatitude ?? request.officerLatitude;
    final offLng = t?.officerLongitude ?? request.officerLongitude;
    final offAgo = t?.officerUpdatedAgo ?? request.officerUpdatedAgo;

    final customerPin = (custLat != null && custLng != null)
        ? OsmMapPin(
            latitude: custLat,
            longitude: custLng,
            label: 'Lokasi Anda',
            icon: Icons.home,
            color: const Color(0xFFDC2626),
          )
        : null;
    final officerPin = (offLat != null && offLng != null)
        ? OsmMapPin(
            latitude: offLat,
            longitude: offLng,
            label: officerName != null ? 'Petugas: $officerName' : 'Lokasi Petugas',
            icon: Icons.delivery_dining,
            color: const Color(0xFF15803D),
          )
        : null;

    final pins = <OsmMapPin>[
      if (customerPin != null) customerPin,
      if (officerPin != null) officerPin,
      if (brLat != null && brLng != null)
        OsmMapPin(
          latitude: brLat,
          longitude: brLng,
          label: t?.branchName ?? request.branchName ?? 'Cabang',
          icon: Icons.storefront,
          color: const Color(0xFF2563EB),
        ),
    ];

    // Fokuskan kamera pada Nasabah & Petugas (agar keduanya terlihat jelas di map)
    final focusPins = <OsmMapPin>[
      if (customerPin != null) customerPin,
      if (officerPin != null) officerPin,
    ];

    final stepIndex = switch (visitStatus) {
      'ASSIGNED' => 1,
      'ON_THE_WAY' => 2,
      'ARRIVED' => 3,
      'COMPLETED' => 4,
      _ => 0,
    };

    return Container(
      key: _trackingSectionKey,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFBBF7D0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.my_location, color: Color(0xFF15803D), size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Tracking Petugas & Lokasi',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              _LiveStatusPulseBadge(
                isCompleted: visitStatus == 'COMPLETED',
                isRefreshing: _isRefreshingTracking,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                if (officerName != null) ...[
                  GestureDetector(
                    onTap: officerPhotoUrl != null && officerPhotoUrl.isNotEmpty
                        ? () => _showPhotoViewer(context, [officerPhotoUrl], 0)
                        : null,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFDCFCE7),
                        border: Border.all(color: const Color(0xFF16A34A), width: 1.5),
                      ),
                      child: ClipOval(
                        child: (officerPhotoUrl != null && officerPhotoUrl.isNotEmpty)
                            ? AppNetworkImage(
                                imageUrl: officerPhotoUrl,
                                fit: BoxFit.cover,
                                placeholderIcon: Icons.person_outline_rounded,
                              )
                            : const Icon(
                                Icons.person_rounded,
                                color: Color(0xFF15803D),
                                size: 22,
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        visitLabel,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF14532D),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        officerName != null
                            ? 'Petugas: $officerName${offAgo != null ? " • Update $offAgo" : ""}'
                            : 'Menunggu petugas mengambil order jemput',
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                      if ((offLat == null || offLng == null) && officerName != null)
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Text(
                            'Menunggu petugas mengaktifkan GPS live saat berangkat.',
                            style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                          ),
                        ),
                      if (t?.distanceToCustomerKm != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            'Jarak petugas ke lokasi Anda: ${t!.distanceToCustomerKm!.toStringAsFixed(1)} km',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF15803D),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                _AnimatedRiderAvatar(visitStatus: visitStatus),
              ],
            ),
          ),
          if (arrivalPhotoUrl != null && arrivalPhotoUrl.isNotEmpty) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () => _showPhotoViewer(context, [arrivalPhotoUrl], 0),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 56,
                        height: 56,
                        child: AppNetworkImage(
                          imageUrl: arrivalPhotoUrl,
                          fit: BoxFit.cover,
                          placeholderIcon: Icons.verified_user_outlined,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.verified_rounded, size: 15, color: Color(0xFF15803D)),
                              SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  'Foto Verifikasi Petugas Tiba',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF14532D),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            arrivalNotes != null && arrivalNotes.isNotEmpty
                                ? arrivalNotes
                                : 'Ketuk foto untuk melihat bukti kedatangan petugas FO.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.zoom_in_rounded, color: Color(0xFF15803D), size: 20),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          // ShopeeFood-style animated progress stepper
          _AnimatedVisitProgressBar(
            stepIndex: stepIndex,
            statusCaption: offAgo != null
                ? '$visitLabel • $offAgo'
                : visitLabel,
          ),
          if (pins.isNotEmpty) ...[
            const SizedBox(height: 14),
            OsmMapWidget(
              pins: pins,
              focusPins: focusPins.isNotEmpty ? focusPins : null,
              height: 240,
            ),
            const SizedBox(height: 8),
            const Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                _MapLegendChip(color: Color(0xFFDC2626), label: 'Lokasi Anda'),
                _MapLegendChip(color: Color(0xFF15803D), label: 'Petugas'),
                _MapLegendChip(color: Color(0xFF2563EB), label: 'Cabang'),
              ],
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Peta akan tampil otomatis setelah titik koordinat kunjungan atau posisi petugas tersedia.',
                style: TextStyle(fontSize: 12, color: AppColors.textMuted),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(
    String label,
    String value, {
    Color? valueColor,
    bool isBold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: valueColor ?? AppColors.textPrimary,
                fontWeight: isBold ? FontWeight.w600 : FontWeight.w500,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerificationSelfieCard(BuildContext context, String selfieUrl) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFBBF7D0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.verified_user_outlined, color: Color(0xFF15803D), size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Foto Verifikasi Selfie & Barang',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'Kamera Langsung',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF15803D),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () => _showPhotoViewer(context, [selfieUrl], 0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: double.infinity,
                height: 190,
                child: AppNetworkImage(
                  imageUrl: selfieUrl,
                  fit: BoxFit.cover,
                  placeholderIcon: Icons.person_outline_rounded,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotosCard(List<String> photos) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.photo_library, color: Colors.purple, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Foto Barang',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: photos.length,
            itemBuilder: (context, index) {
              return GestureDetector(
                onTap: () => _showPhotoViewer(context, photos, index),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: AppNetworkImage(
                    imageUrl: photos[index],
                    fit: BoxFit.cover,
                    placeholderIcon: Icons.image_outlined,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineCard(PawnRequestModel request) {
    final timeline = _buildTimelineData(request);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.history, color: AppColors.textSecondary, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Riwayat',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...timeline.map((item) => _buildTimelineItem(item)),
        ],
      ),
    );
  }

  Widget _buildTimelineItem(_TimelineItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: item.color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.date,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons(BuildContext context, PawnRequestModel request) {
    return Container(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: () => _showCancelConfirmation(context, request.code),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.red,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.cancel, size: 18),
            SizedBox(width: 8),
            Text(
              'Batalkan Pengajuan',
              style: TextStyle(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCancelConfirmation(BuildContext context, String code) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Batalkan Pengajuan?'),
        content: const Text(
          'Pengajuan yang dibatalkan tidak dapat dikembalikan. Anda yakin ingin membatalkan pengajuan ini?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tidak'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              context.read<PawnRequestBloc>().add(CancelPawnRequest(code: code));
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            child: const Text('Ya, Batalkan'),
          ),
        ],
      ),
    );
  }

  void _showPhotoViewer(BuildContext context, List<String> photos, int initialIndex) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => _PhotoViewerScreen(
          photos: photos,
          initialIndex: initialIndex,
        ),
      ),
    );
  }

  // Helper methods
  ({IconData icon, Color color}) _getStatusInfo(String status) {
    final statusUpper = status.toUpperCase();
    switch (statusUpper) {
      case 'PENDING':
        return (icon: Icons.hourglass_empty, color: Colors.amber);
      case 'REVIEWING':
      case 'UNDER_REVIEW':
        return (icon: Icons.rate_review, color: Colors.orange);
      case 'DOCUMENT_REQUIRED':
        return (icon: Icons.description, color: Colors.blue);
      case 'APPROVED':
        return (icon: Icons.check_circle, color: AppColors.success);
      case 'REJECTED':
        return (icon: Icons.cancel, color: Colors.red);
      case 'CANCELLED':
        return (icon: Icons.block, color: Colors.grey);
      case 'CONVERTED':
        return (icon: Icons.swap_horiz, color: Colors.blue);
      default:
        return (icon: Icons.help_outline, color: AppColors.textMuted);
    }
  }

  String _getStatusLabel(String status) {
    final statusUpper = status.toUpperCase();
    switch (statusUpper) {
      case 'PENDING':
        return 'Menunggu';
      case 'REVIEWING':
      case 'UNDER_REVIEW':
        return 'Sedang Direview';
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
      default:
        return status;
    }
  }

  int _getProgressStep(String status) {
    final statusUpper = status.toUpperCase();
    switch (statusUpper) {
      case 'PENDING':
        return 1;
      case 'REVIEWING':
      case 'UNDER_REVIEW':
      case 'DOCUMENT_REQUIRED':
        return 2;
      case 'APPROVED':
      case 'REJECTED':
        return 3;
      case 'CONVERTED':
      case 'CANCELLED':
        return 4;
      default:
        return 1;
    }
  }

  bool _canCancel(String status) {
    return status.toUpperCase() == 'PENDING';
  }

  List<_TimelineItem> _buildTimelineData(PawnRequestModel request) {
    final timeline = <_TimelineItem>[];

    if (request.createdAt != null) {
      timeline.add(_TimelineItem(
        title: 'Pengajuan Dibuat',
        date: Formatters.formatDateTime(request.createdAt!),
        color: AppColors.primary,
      ));
    }

    if (request.approvedAt != null) {
      timeline.add(_TimelineItem(
        title: 'Pengajuan Disetujui',
        date: Formatters.formatDateTime(request.approvedAt!),
        color: AppColors.success,
      ));
    }

    if (request.rejectedAt != null) {
      timeline.add(_TimelineItem(
        title: 'Pengajuan Ditolak',
        date: Formatters.formatDateTime(request.rejectedAt!),
        color: Colors.red,
      ));
    }

    return timeline;
  }
}

class _TimelineItem {
  final String title;
  final String date;
  final Color color;

  _TimelineItem({
    required this.title,
    required this.date,
    required this.color,
  });
}

// Photo Viewer Screen
class _PhotoViewerScreen extends StatefulWidget {
  final List<String> photos;
  final int initialIndex;

  const _PhotoViewerScreen({
    required this.photos,
    required this.initialIndex,
  });

  @override
  State<_PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<_PhotoViewerScreen> {
  late PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_currentIndex + 1} / ${widget.photos.length}'),
        centerTitle: true,
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: widget.photos.length,
        onPageChanged: (index) {
          setState(() => _currentIndex = index);
        },
        itemBuilder: (context, index) {
          return InteractiveViewer(
            minScale: 0.5,
            maxScale: 4.0,
            child: Center(
              child: AppNetworkImage(
                imageUrl: widget.photos[index],
                fit: BoxFit.contain,
                placeholder: const Center(
                  child: Icon(
                    Icons.broken_image,
                    color: Colors.white54,
                    size: 64,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LiveStatusPulseBadge extends StatefulWidget {
  final bool isCompleted;
  final bool isRefreshing;

  const _LiveStatusPulseBadge({
    required this.isCompleted,
    required this.isRefreshing,
  });

  @override
  State<_LiveStatusPulseBadge> createState() => _LiveStatusPulseBadgeState();
}

class _LiveStatusPulseBadgeState extends State<_LiveStatusPulseBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void initState() {
    super.initState();
    if (!widget.isCompleted) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _LiveStatusPulseBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isCompleted && _controller.isAnimating) {
      _controller.stop();
    } else if (!widget.isCompleted && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: widget.isCompleted
            ? const Color(0xFFDCFCE7)
            : const Color(0xFF15803D).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (_, __) {
              final opacity = widget.isCompleted ? 1.0 : (0.35 + 0.65 * _controller.value);
              return Opacity(
                opacity: opacity,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.isRefreshing
                        ? const Color(0xFF16A34A)
                        : const Color(0xFF15803D),
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 5),
          Text(
            widget.isCompleted ? 'SELESAI' : 'LIVE',
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF14532D),
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedRiderAvatar extends StatefulWidget {
  final String visitStatus;

  const _AnimatedRiderAvatar({required this.visitStatus});

  @override
  State<_AnimatedRiderAvatar> createState() => _AnimatedRiderAvatarState();
}

class _AnimatedRiderAvatarState extends State<_AnimatedRiderAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void initState() {
    super.initState();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _AnimatedRiderAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visitStatus != widget.visitStatus) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    if (widget.visitStatus == 'COMPLETED') {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final iconData = switch (widget.visitStatus) {
      'ON_THE_WAY' => Icons.two_wheeler_rounded,
      'ARRIVED' => Icons.location_on_rounded,
      'COMPLETED' => Icons.verified_rounded,
      'ASSIGNED' => Icons.assignment_ind_rounded,
      _ => Icons.schedule_rounded,
    };

    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF16A34A), Color(0xFF14532D)],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF15803D).withValues(alpha: 0.25),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipOval(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (_, child) {
            final t = _controller.value;
            switch (widget.visitStatus) {
              case 'ON_THE_WAY':
                // Motor melaju mulus dari kiri ke kanan dengan sedikit getaran jalan
                final dx = -7.0 + 14.0 * t;
                final dy = math.sin(t * 6 * math.pi) * 0.9;
                return Transform.translate(offset: Offset(dx, dy), child: child);
              case 'ARRIVED':
                // Pin lokasi memantul lembut ke bawah menandai titik tiba
                final dy = -3.5 * math.sin(t * math.pi);
                return Transform.translate(offset: Offset(0, dy), child: child);
              case 'ASSIGNED':
                // Ikon tugas berayun halus menandakan petugas siap bersiap
                final tilt = math.sin(t * 2 * math.pi) * 0.09;
                return Transform.rotate(angle: tilt, child: child);
              case 'COMPLETED':
                return child!;
              default:
                // Ikon jam berputar halus searah jarum jam saat menunggu
                return Transform.rotate(angle: t * 2 * math.pi, child: child);
            }
          },
          child: Center(
            child: Icon(iconData, color: Colors.white, size: 25),
          ),
        ),
      ),
    );
  }
}

class _AnimatedVisitProgressBar extends StatefulWidget {
  final int stepIndex;
  final String statusCaption;

  const _AnimatedVisitProgressBar({
    required this.stepIndex,
    required this.statusCaption,
  });

  @override
  State<_AnimatedVisitProgressBar> createState() =>
      _AnimatedVisitProgressBarState();
}

class _AnimatedVisitProgressBarState extends State<_AnimatedVisitProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _AnimatedVisitProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stepIndex != widget.stepIndex) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    if (widget.stepIndex >= 4) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF334155),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              widget.statusCaption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _buildStepNode(
              label: 'Tugas',
              icon: Icons.assignment_ind_rounded,
              reached: widget.stepIndex >= 1,
              isCurrent: widget.stepIndex <= 1,
            ),
            _buildSegment(segmentIndex: 1),
            _buildStepNode(
              label: 'Jalan',
              icon: Icons.directions_bike_rounded,
              reached: widget.stepIndex >= 2,
              isCurrent: widget.stepIndex == 2,
            ),
            _buildSegment(segmentIndex: 2),
            _buildStepNode(
              label: 'Tiba',
              icon: Icons.location_on_rounded,
              reached: widget.stepIndex >= 3,
              isCurrent: widget.stepIndex == 3,
            ),
            _buildSegment(segmentIndex: 3),
            _buildStepNode(
              label: 'Selesai',
              icon: Icons.verified_rounded,
              reached: widget.stepIndex >= 4,
              isCurrent: widget.stepIndex >= 4,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSegment({required int segmentIndex}) {
    final isCompleted = widget.stepIndex > segmentIndex;
    final isInFlight = widget.stepIndex == segmentIndex;

    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16, left: 3, right: 3),
        child: SizedBox(
          height: 5,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final trackWidth = constraints.maxWidth;
              return Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Container(
                    height: 3.5,
                    decoration: BoxDecoration(
                      color: isCompleted
                          ? const Color(0xFF15803D)
                          : Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  if (isInFlight && trackWidth > 0)
                    AnimatedBuilder(
                      animation: _controller,
                      builder: (_, __) {
                        final progress = _controller.value;
                        final runnerWidth = (trackWidth * 0.42).clamp(12.0, trackWidth);
                        final left = (trackWidth - runnerWidth) * progress;
                        return Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.centerLeft,
                          children: [
                            Container(
                              width: left + runnerWidth * 0.5,
                              height: 3.5,
                              decoration: BoxDecoration(
                                color: const Color(0xFF16A34A).withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            Positioned(
                              left: left,
                              child: Container(
                                width: runnerWidth,
                                height: 4.5,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFF4ADE80),
                                      Color(0xFF15803D),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildStepNode({
    required String label,
    required IconData icon,
    required bool reached,
    required bool isCurrent,
  }) {
    return Column(
      children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: reached ? const Color(0xFF15803D) : Colors.grey.shade300,
          child: Icon(
            icon,
            size: 15,
            color: reached ? Colors.white : Colors.grey.shade600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: reached ? FontWeight.w700 : FontWeight.normal,
            color: reached ? const Color(0xFF14532D) : AppColors.textMuted,
          ),
        ),
      ],
    );
  }
}

class _MapLegendChip extends StatelessWidget {
  final Color color;
  final String label;

  const _MapLegendChip({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
      ],
    );
  }
}
