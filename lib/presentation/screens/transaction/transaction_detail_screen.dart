import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:barcode_widget/barcode_widget.dart';
import '../../blocs/transaction/transaction_bloc.dart';
import '../../../config/theme/app_colors.dart';
import '../../../core/widgets/loading_widget.dart';
import '../../../core/widgets/error_widget.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/image_utils.dart';
import '../../../core/utils/pdf_download_helper.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/osm_map_widget.dart';
import '../../../data/models/transaction_model.dart';
import '../../../data/repositories/transaction_repository.dart';

class TransactionDetailScreen extends StatefulWidget {
  final String transactionCode;

  const TransactionDetailScreen({
    super.key,
    required this.transactionCode,
  });

  @override
  State<TransactionDetailScreen> createState() => _TransactionDetailScreenState();
}

class _TransactionDetailScreenState extends State<TransactionDetailScreen> {
  final TransactionRepository _transactionRepository = TransactionRepository();
  bool _isDownloadingPdf = false;

  @override
  void initState() {
    super.initState();
    context.read<TransactionBloc>().add(
      TransactionLoadDetail(code: widget.transactionCode),
    );
  }

  Future<void> _downloadAkadPdf(BuildContext context, TransactionDetailModel tx) async {
    if (_isDownloadingPdf) return;
    setState(() => _isDownloadingPdf = true);
    try {
      final pdfBytes = await _transactionRepository.downloadAkadPdfBytes(tx.transactionCode);
      final safeCode = tx.transactionCode.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      final saved = await PdfDownloadHelper.saveAndOpenPdf(
        fileName: 'Akad_Gadai_Digital_$safeCode.pdf',
        bytes: pdfBytes,
      );

      if (context.mounted) {
        final message = saved.opened
            ? 'PDF disimpan di ${saved.displayPath}'
            : 'PDF tersimpan di ${saved.displayPath}. Buka melalui aplikasi File / PDF viewer di HP Anda.';
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(message),
              backgroundColor: AppColors.success,
              behavior: SnackBarBehavior.floating,
              action: saved.contentUri != null
                  ? SnackBarAction(
                      label: 'Buka',
                      textColor: Colors.white,
                      onPressed: () {
                        PdfDownloadHelper.openSavedPdf(saved.contentUri!);
                      },
                    )
                  : null,
            ),
          );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengunduh PDF akad: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isDownloadingPdf = false);
    }
  }

  Future<void> _openDigitalSignaturePad(
    BuildContext context,
    TransactionDetailModel tx, {
    VoidCallback? onSignedInSheet,
  }) async {
    final Uint8List? pngBytes = await showDialog<Uint8List>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DigitalSignaturePadDialog(
        akadNumber: tx.akadNumber?.replaceFirst(RegExp(r'^SBG-'), '') ?? tx.transactionCode,
      ),
    );

    if (pngBytes == null || !context.mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final base64Sig = 'data:image/png;base64,${base64Encode(pngBytes)}';
      await _transactionRepository.signAkad(
        tx.transactionCode,
        signatureBase64: base64Sig,
      );
      if (context.mounted) {
        Navigator.pop(context); // Close loading dialog
        onSignedInSheet?.call();
        context.read<TransactionBloc>().add(TransactionLoadDetail(code: widget.transactionCode));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Surat Akad Gadai Digital berhasil ditandatangani & disahkan'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.pop(context); // Close loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyimpan tanda tangan: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: BlocBuilder<TransactionBloc, TransactionState>(
        builder: (context, state) {
          if (state is TransactionLoading) {
            return const LoadingWidget(message: 'Memuat detail transaksi...');
          }

          if (state is TransactionError) {
            return AppErrorWidget(
              message: state.message,
              onRetry: () => context.read<TransactionBloc>().add(
                TransactionLoadDetail(code: widget.transactionCode),
              ),
            );
          }

          if (state is TransactionDetailLoaded) {
            return _buildContent(context, state.transaction);
          }

          return const SizedBox.shrink();
        },
      ),
    );
  }

  Widget _buildContent(BuildContext context, TransactionDetailModel tx) {
    final bool isClosedOrInactive = tx.isClosedOrInactive;

    return Column(
      children: [
        _buildHeader(context),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 16),
            child: _buildBody(context, tx, isClosedOrInactive),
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
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Row(
            children: [
              // Tombol Kembali di kiri (hanya icon agar bersih dan ringkas)
              GestureDetector(
                onTap: () => Navigator.pop(context),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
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
              const SizedBox(width: 8),

              // Judul selalu berada di tengah ruang tersisa dan tidak bertabrakan
              const Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'Detail Transaksi Gadai',
                      maxLines: 1,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 44),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, TransactionDetailModel tx, bool isClosedOrInactive) {
    final bool hasUrgentAlert = !tx.isVoidOrCancelled &&
        (tx.isAuctioned || tx.isAuctionReady || tx.isOverdue || tx.isDueSoonH3);

    return Column(
      children: [
        // Kartu Ringkasan: No. Akad, Status, Nama Barang, Pinjaman & Cabang
        _buildTransactionSummaryCard(tx),
        const SizedBox(height: 14),

        // Info Transaksi Dibatalkan / VOID (tanpa peringatan jatuh tempo palsu)
        if (tx.isVoidOrCancelled) ...[
          _buildVoidStatusBanner(tx),
        ] else if (hasUrgentAlert) ...[
          // Satu banner status jatuh tempo / siap lelang / H-3 terpadu (tidak ganda)
          _buildUrgentStatusBanner(tx),
        ] else if (!isClosedOrInactive) ...[
          // Kartu jadwal jatuh tempo standar untuk transaksi aktif normal
          _buildDueDateCard(tx),
          const SizedBox(height: 14),
        ],

        // Data Akad Card
        _buildAkadCard(tx),
        const SizedBox(height: 14),

        // Informasi Lokasi Transaksi/Kunjungan & Cabang/Induk (TKT-024)
        _buildLocationAndHierarchyCard(tx),
        const SizedBox(height: 14),

        // Informasi Agunan & Foto
        _buildCollateralAndPhotosSection(context, tx),
        const SizedBox(height: 14),

        // Detail Transaksi & Keuangan
        _buildTransactionAndFinancialSection(tx),
        const SizedBox(height: 14),

        // Barcode
        if (tx.barcode != null && tx.barcode!.isNotEmpty) ...[
          _buildBarcodeSection(tx),
          const SizedBox(height: 14),
        ],

        // Catatan
        if (tx.notes != null && tx.notes!.isNotEmpty) ...[
          _buildNotesSection(tx),
          const SizedBox(height: 14),
        ],

        // Action Buttons (hanya tampil jika transaksi masih aktif / belum selesai/void)
        if (!isClosedOrInactive) _buildActions(tx),

        SizedBox(height: 32 + MediaQuery.paddingOf(context).bottom),
      ],
    );
  }

  Widget _buildVoidStatusBanner(TransactionDetailModel tx) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: const BoxDecoration(
              color: Color(0xFFE2E8F0),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.cancel_outlined, color: Color(0xFF475569), size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TRANSAKSI ${tx.displayStatusLabel.toUpperCase()}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 3),
                const Text(
                  'Transaksi gadai ini telah dibatalkan (VOID) dan tidak memiliki kewajiban pelunasan maupun jatuh tempo.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionSummaryCard(TransactionDetailModel tx) {
    final String akadNumber = tx.akadNumber?.replaceFirst(RegExp(r'^SBG-'), '') ?? tx.transactionCode;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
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
          // Row 1: Nomor Akad Pill (dengan tombol salin) & Status
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: akadNumber));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Nomor Akad disalin'),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            'No. Akad: $akadNumber',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF334155),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.copy_rounded,
                          size: 13,
                          color: Color(0xFF64748B),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge.fromString(tx.status),
            ],
          ),
          const SizedBox(height: 12),

          // Row 2: Nama Barang Agunan (Heading utama dalam kartu)
          Text(
            tx.collateralName,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 12),

          // Row 3: Pinjaman Pokok & Informasi Kantor Cabang
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Pinjaman Pokok',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    tx.loanAmountFormatted ?? Formatters.formatCurrency(tx.loanAmount),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF15803D), // Emerald 700
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
              if (tx.branchName != null && tx.branchName!.isNotEmpty) ...[
                const SizedBox(width: 12),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.storefront_outlined,
                          size: 14,
                          color: Color(0xFF64748B),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            tx.branchName!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF475569),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLocationAndHierarchyCard(TransactionDetailModel tx) {
    final pins = <OsmMapPin>[
      if (tx.visitLatitude != null && tx.visitLongitude != null)
        OsmMapPin(
          latitude: tx.visitLatitude!,
          longitude: tx.visitLongitude!,
          label: 'Lokasi Kunjungan',
          icon: Icons.home,
          color: const Color(0xFFDC2626),
        ),
      if (tx.branch?.latitude != null && tx.branch?.longitude != null)
        OsmMapPin(
          latitude: tx.branch!.latitude!,
          longitude: tx.branch!.longitude!,
          label: tx.branch?.name ?? 'Cabang',
          icon: Icons.storefront,
          color: const Color(0xFF15803D),
        ),
    ];

    return _buildSectionCard(
      title: 'Lokasi Layanan & Cabang',
      icon: Icons.location_on_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildInfoRow(
            'Metode Layanan',
            tx.serviceMethodLabel ??
                (tx.serviceMethod == 'HOME_PICKUP' ? 'Jemput ke Rumah' : 'Datang ke Cabang'),
            isBold: true,
          ),
          if (tx.visitAddress != null && tx.visitAddress!.isNotEmpty)
            _buildInfoRow('Lokasi Kunjungan', tx.visitAddress!),
          if (tx.branch?.name != null)
            _buildInfoRow(
              'Cabang Pelaksana',
              '${tx.branch!.name}${tx.branch?.code != null ? " (${tx.branch!.code})" : ""}',
            ),
          if (tx.branch?.address != null && tx.branch!.address!.isNotEmpty)
            _buildInfoRow('Alamat Cabang', tx.branch!.address!),
          if (pins.isNotEmpty) ...[
            const SizedBox(height: 8),
            OsmMapWidget(pins: pins, height: 170),
          ],
        ],
      ),
    );
  }

  Widget _buildCollateralAndPhotosSection(BuildContext context, TransactionDetailModel tx) {
    return _buildSectionCard(
      title: 'Informasi & Foto Agunan',
      icon: Icons.inventory_2_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildInfoRow('Nama Agunan', tx.collateralName, isBold: true),
          if (tx.collateralDescription != null && tx.collateralDescription!.isNotEmpty)
            _buildInfoRow('Deskripsi', tx.collateralDescription!),
          if (tx.appraisedValueFormatted != null)
            _buildInfoRow(
              'Nilai Taksir',
              tx.appraisedValueFormatted!,
              valueColor: AppColors.primary,
              isBold: true,
            ),

          // Foto Barang Agunan
          if (tx.collateralPhotos != null && tx.collateralPhotos!.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              'Foto Barang Agunan',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 100,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: tx.collateralPhotos!.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final photo = tx.collateralPhotos![index];
                  final displayUrl = photo.url.isNotEmpty ? photo.url : (photo.thumbUrl ?? '');
                  return GestureDetector(
                    onTap: () => _showFullImage(
                      context, 
                      displayUrl,
                      tx.collateralPhotos!,
                      index,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: AppNetworkImage(
                          imageUrl: displayUrl,
                          width: 100,
                          height: 100,
                          fit: BoxFit.cover,
                          placeholderIcon: Icons.image_outlined,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],

          // Dokumen Foto Akad (Foto Nasabah & KTP)
          if (tx.customerPhotoUrl != null || tx.idCardPhotoUrl != null) ...[
            const SizedBox(height: 14),
            const Text(
              'Dokumen Foto Akad (Nasabah & KTP)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (tx.customerPhotoUrl != null)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _showSingleImage(context, tx.customerPhotoUrl!, 'Foto Nasabah'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Foto Nasabah',
                            style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              decoration: BoxDecoration(
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: AppNetworkImage(
                                imageUrl: tx.customerPhotoUrl,
                                height: 105,
                                width: double.infinity,
                                fit: BoxFit.cover,
                                placeholderIcon: Icons.person_outline_rounded,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (tx.customerPhotoUrl != null && tx.idCardPhotoUrl != null)
                  const SizedBox(width: 12),
                if (tx.idCardPhotoUrl != null)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _showSingleImage(context, tx.idCardPhotoUrl!, 'Foto KTP Nasabah'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Foto KTP',
                            style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              decoration: BoxDecoration(
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: AppNetworkImage(
                                imageUrl: tx.idCardPhotoUrl,
                                height: 105,
                                width: double.infinity,
                                fit: BoxFit.cover,
                                placeholderIcon: Icons.badge_outlined,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTransactionAndFinancialSection(TransactionDetailModel tx) {
    return _buildSectionCard(
      title: 'Detail Transaksi & Keuangan',
      icon: Icons.receipt_long_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildInfoRow('Produk', tx.productName ?? '-'),
          _buildInfoRow('Kantor Cabang', tx.branchName ?? '-'),
          _buildInfoRow(
            'Tanggal Gadai',
            tx.transactionDateFormatted ?? tx.transactionDate ?? '-',
          ),
          if (tx.initialDueDateFormatted != null)
            _buildInfoRow('Jatuh Tempo Awal', tx.initialDueDateFormatted!),
          _buildInfoRow(
            'Jatuh Tempo Saat Ini',
            tx.dueDateFormatted ?? tx.dueDate ?? '-',
            valueColor: tx.isOverdue ? AppColors.error : null,
            isBold: tx.isOverdue,
          ),
          _buildInfoRow(
            'Perpanjangan',
            '${tx.extensionCount}x${tx.maxExtensions != null ? ' / Max ${tx.maxExtensions}x' : ''}',
          ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 12),
          _buildInfoRow(
            'Pinjaman Pokok',
            tx.loanAmountFormatted ?? Formatters.formatCurrency(tx.loanAmount),
            valueColor: AppColors.primary,
            isBold: true,
          ),
          if (tx.adminFeeFormatted != null)
            _buildInfoRow('Biaya Admin', tx.adminFeeFormatted!),
          if (tx.initialFeeFormatted != null)
            _buildInfoRow('Biaya Sewa Modal / Ujroh', tx.initialFeeFormatted!),
          if (tx.cashDisbursedFormatted != null)
            _buildInfoRow(
              'Uang Diterima Nasabah',
              tx.cashDisbursedFormatted!,
              valueColor: const Color(0xFF15803D),
              isBold: true,
            ),
        ],
      ),
    );
  }

  Widget _buildBarcodeSection(TransactionDetailModel tx) {
    return _buildSectionCard(
      title: 'Barcode Stiker Barang',
      icon: Icons.qr_code_2_rounded,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: BarcodeWidget(
              barcode: Barcode.code128(),
              data: tx.barcode!,
              width: double.infinity,
              height: 70,
              drawText: false,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: Text(
              tx.barcode!,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing: 2,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotesSection(TransactionDetailModel tx) {
    return _buildSectionCard(
      title: 'Catatan Transaksi',
      icon: Icons.notes_rounded,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Text(
          tx.notes!,
          style: const TextStyle(
            color: Color(0xFF475569),
            fontSize: 13,
            height: 1.5,
          ),
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, color: const Color(0xFF15803D), size: 18),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _buildUrgentStatusBanner(TransactionDetailModel tx) {
    if (tx.isVoidOrCancelled ||
        (!tx.isAuctioned && !tx.isAuctionReady && !tx.isOverdue && !tx.isDueSoonH3)) {
      return const SizedBox.shrink();
    }

    Color bgColor;
    Color borderColor;
    Color iconColor;
    IconData icon;
    String title;
    String message;
    String badgeLabel;

    if (tx.isAuctioned) {
      bgColor = const Color(0xFF1E293B);
      borderColor = const Color(0xFF475569);
      iconColor = const Color(0xFFF87171);
      icon = Icons.gavel_rounded;
      title = 'BARANG AGUNAN MASUK LELANG';
      badgeLabel = 'DILELANG';
      message =
          'Masa toleransi pelunasan telah berakhir. Barang agunan ${tx.collateralName} telah diproses ke tahap lelang resmi perusahaan.';
    } else if (tx.isAuctionReady) {
      bgColor = const Color(0xFFFEF2F2);
      borderColor = const Color(0xFFDC2626);
      iconColor = const Color(0xFFDC2626);
      icon = Icons.error_rounded;
      title = 'STATUS: SIAP LELANG';
      badgeLabel = 'SIAP LELANG';
      message =
          'Masa tenggang perpanjangan telah habis (${tx.auctionDateFormatted ?? '-'}). Segera hubungi kantor cabang ${tx.branchName ?? ''} sebelum lelang dilaksanakan.';
    } else if (tx.isOverdue) {
      bgColor = const Color(0xFFFFF1F2);
      borderColor = const Color(0xFFF43F5E);
      iconColor = const Color(0xFFE11D48);
      icon = Icons.alarm_on_rounded;
      final days = tx.daysOverdue ?? (tx.daysUntilDue != null ? tx.daysUntilDue!.abs() : 1);
      title = 'LEWAT JATUH TEMPO';
      badgeLabel = '$days hari lewat';
      message =
          'Jatuh tempo pada ${tx.dueDateFormatted ?? tx.dueDate ?? '-'}. Batas toleransi sebelum lelang: ${tx.auctionDateFormatted ?? 'Segera'}. Segera lakukan perpanjangan atau pelunasan.';
    } else {
      bgColor = const Color(0xFFFFFBEB);
      borderColor = const Color(0xFFF59E0B);
      iconColor = const Color(0xFFD97706);
      icon = Icons.notifications_active_rounded;
      final days = tx.daysUntilDue ?? 3;
      title = 'PENGINGAT JATUH TEMPO';
      badgeLabel = 'H-$days';
      message =
          'Akad gadai akan jatuh tempo pada ${tx.dueDateFormatted ?? tx.dueDate ?? '-'} ($days hari lagi). Silakan lakukan pelunasan atau perpanjangan tepat waktu.';
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.3,
                          color: tx.isAuctioned ? Colors.white : iconColor,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: iconColor,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        badgeLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  message,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: tx.isAuctioned
                        ? Colors.white.withValues(alpha: 0.85)
                        : const Color(0xFF334155),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAkadCard(TransactionDetailModel tx) {
    final bool isSharia = tx.isSharia == true;
    final String defaultAkadType = isSharia ? 'Akad Rahn & Akad Ijarah' : 'Perjanjian Gadai Konvensional';
    final String akadType = tx.akadType ?? defaultAkadType;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF16A34A).withValues(alpha: 0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF16A34A).withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Card Akad
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.assignment_outlined,
                  color: Color(0xFF15803D),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Surat Bukti Gadai (SBG)',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(
                          Icons.verified_rounded,
                          size: 13,
                          color: Color(0xFF16A34A),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isSharia ? 'Akad Gadai Resmi' : 'Gadai Resmi & Aman',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF15803D),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isSharia
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFE0F2FE),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSharia
                        ? const Color(0xFF86EFAC)
                        : const Color(0xFFBAE6FD),
                  ),
                ),
                child: Text(
                  isSharia ? 'AKAD TIER' : 'REGULER',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: isSharia
                        ? const Color(0xFF166534)
                        : const Color(0xFF0369A1),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 12),

          // Detail rows akad (hanya info inti akad tanpa pengulangan)
          _buildAkadRow('Jenis Akad', akadType),
          _buildAkadRow(
            'Pemberi Pinjaman',
            'PT. Gadai Intira Nusantara\n(${tx.branchName ?? "Cabang"})',
          ),
          if (tx.customerName != null && tx.customerName!.isNotEmpty)
            _buildAkadRow(
              'Nasabah (Peminjam)',
              '${tx.customerName!}${tx.customerNik != null ? "\nNIK: ${tx.customerNik}" : ""}',
            ),
          _buildAkadRow(
            'Tanggal Akad',
            tx.transactionDateFormatted ?? tx.transactionDate ?? '-',
          ),
          _buildAkadRow(
            'Jatuh Tempo',
            tx.dueDateFormatted ?? tx.dueDate ?? '-',
            valueColor: (!tx.isVoidOrCancelled && tx.isOverdue)
                ? AppColors.error
                : AppColors.textPrimary,
          ),
          if (!tx.isVoidOrCancelled && tx.auctionDateFormatted != null)
            _buildAkadRow(
              'Toleransi Lelang s.d',
              tx.auctionDateFormatted!,
              valueColor: Colors.deepOrange.shade700,
              isBold: true,
            ),
          _buildAkadRow(
            'Pengesahan Digital',
            tx.digitalAkad?.isSigned == true
                ? 'Sudah TTD Digital (${tx.digitalAkad?.signedAt ?? "-"})'
                : 'Belum Ditandatangani Digital',
            valueColor: tx.digitalAkad?.isSigned == true
                ? const Color(0xFF15803D)
                : const Color(0xFFB45309),
            isBold: true,
          ),

          const SizedBox(height: 12),

          // Tombol Buka Lembar Akad Digital & Unduh PDF
          Row(
            children: [
              Expanded(
                flex: 3,
                child: ElevatedButton.icon(
                  onPressed: () => _showDigitalAkadSheet(context, tx),
                  icon: Icon(
                    tx.digitalAkad?.isSigned == true
                        ? Icons.verified_outlined
                        : Icons.draw_rounded,
                    size: 17,
                  ),
                  label: Text(
                    tx.digitalAkad?.isSigned == true
                        ? 'Lihat Akad Digital'
                        : 'Lihat & TTD Akad',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF15803D),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  onPressed: _isDownloadingPdf ? null : () => _downloadAkadPdf(context, tx),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                  label: Text(
                    _isDownloadingPdf ? '...' : 'PDF',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF15803D),
                    side: const BorderSide(color: Color(0xFF16A34A), width: 1.2),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAkadRow(
    String label,
    String value, {
    Color? valueColor,
    bool isBold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
                color: valueColor ?? AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showDigitalAkadSheet(BuildContext context, TransactionDetailModel tx) {
    final String akadNumber = tx.akadNumber?.replaceFirst(RegExp(r'^SBG-'), '') ?? tx.transactionCode;
    final String branchLabel = (tx.branchName != null && tx.branchName!.isNotEmpty)
        ? tx.branchName!
        : 'PT. Gadai Intira Nusantara';
    final String branchAddr = (tx.branchAddress != null && tx.branchAddress!.isNotEmpty)
        ? tx.branchAddress!
        : '-';
    final String foName = (tx.foName != null && tx.foName!.isNotEmpty) ? tx.foName! : 'Staff Admin';
    final String customerName = (tx.customerName != null && tx.customerName!.isNotEmpty)
        ? tx.customerName!.toUpperCase()
        : 'NASABAH TERDAFTAR';
    final String customerPhone = (tx.customerPhone != null && tx.customerPhone!.isNotEmpty)
        ? tx.customerPhone!
        : '-';
    final String customerAddr = (tx.customerAddress != null && tx.customerAddress!.isNotEmpty)
        ? tx.customerAddress!
        : '-';
    final String customerNo = (tx.customerCode != null && tx.customerCode!.isNotEmpty)
        ? tx.customerCode!
        : (tx.customerNik ?? '-');
    final String tglAkadShort = tx.transactionDateShort ?? tx.transactionDateFormatted ?? tx.transactionDate ?? '-';
    final String pelunasanShort = tx.initialDueDateShort ?? tx.dueDateShort ?? tx.dueDateFormatted ?? '-';
    final String pinjamanFormatted = tx.loanAmountFormatted ?? Formatters.formatCurrency(tx.loanAmount);
    final String bungaFormatted = tx.initialFeeFormatted ?? Formatters.formatCurrency(tx.initialFee ?? 0);
    final String adminFormatted = tx.adminFeeFormatted ?? Formatters.formatCurrency(tx.adminFee ?? 0);
    final String diterimaFormatted = tx.cashDisbursedFormatted ??
        Formatters.formatCurrency(
          (tx.loanAmount - (tx.adminFee ?? 0) - (tx.initialFee ?? 0)).clamp(0, tx.loanAmount),
        );
    final List<CollateralChecklistItemModel> checklist = tx.collateralChecklist ?? [];
    final String cityCourt = (tx.branchCityName != null && tx.branchCityName!.isNotEmpty)
        ? tx.branchCityName!.toUpperCase()
        : 'PENGADILAN NEGERI SETEMPAT';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          height: MediaQuery.of(ctx).size.height * 0.92,
          decoration: const BoxDecoration(
            color: Color(0xFFF1F5F9),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Drag Handle
              Container(
                margin: const EdgeInsets.only(top: 10, bottom: 4),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade400,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // Modal Title Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
                child: Row(
                  children: [
                    const Icon(Icons.description_outlined, size: 19, color: Color(0xFF14532D)),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Lembar Perjanjian Gadai (SBG)',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              // Scrollable Letter matching Official PDF ("PERJANJIAN GADAI")
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.grey.shade300),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Copy Header Label
                        Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            'Lembar Nasabah / $branchLabel (DOKUMEN DIGITAL)',
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF475569),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),

                        // Kop Surat Resmi
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.asset(
                                'assets/images/logo.png',
                                width: 42,
                                height: 42,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Text(
                                    branchLabel.toUpperCase(),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                  if (branchAddr != '-') ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      branchAddr,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: Color(0xFF475569),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 42),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Divider(thickness: 1.5, color: Color(0xFF0F172A), height: 1),
                        const SizedBox(height: 10),

                        // Judul Surat: PERJANJIAN GADAI
                        const Center(
                          child: Text(
                            'PERJANJIAN GADAI',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              decoration: TextDecoration.underline,
                              letterSpacing: 0.6,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Meta Rows: No Bukti Gadai, Tanggal, No Nasabah
                        _buildLetterRow('No Bukti Gadai', akadNumber, isBold: true, isMonospace: true),
                        _buildLetterRow('Tanggal', tglAkadShort),
                        _buildLetterRow('No Nasabah', customerNo),
                        const SizedBox(height: 6),
                        const Text(
                          'Kuitansi ini dibuat dan ditanda-tangani oleh dan antara:',
                          style: TextStyle(fontSize: 11.5, color: Color(0xFF334155)),
                        ),
                        const SizedBox(height: 10),

                        // I. PIHAK PERTAMA
                        const Text(
                          'I. PIHAK PERTAMA',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                        ),
                        const SizedBox(height: 4),
                        _buildLetterRow('Nama', foName, isBold: true),
                        _buildLetterRow('Jabatan', 'Front Office / Staff Admin'),
                        const Text(
                          'Bertindak untuk dan atas nama serta kepentingan PT. Gadai Intira Nusantara,',
                          style: TextStyle(fontSize: 11.5, height: 1.35, color: Color(0xFF334155)),
                        ),
                        const SizedBox(height: 10),

                        // II. PIHAK KEDUA
                        const Text(
                          'II. PIHAK KEDUA',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                        ),
                        const SizedBox(height: 4),
                        _buildLetterRow('Nama', customerName, isBold: true),
                        _buildLetterRow('No. Telp / HP', customerPhone),
                        _buildLetterRow('Alamat', customerAddr),
                        const Text(
                          'Bertindak untuk dan atas nama diri sendiri, sebagai Nasabah,',
                          style: TextStyle(fontSize: 11.5, height: 1.35, color: Color(0xFF334155)),
                        ),
                        const SizedBox(height: 12),

                        // III. DATA BARANG
                        _buildPaperSectionHeader(
                          'III. DATA BARANG : ${(tx.collateralCategoryName ?? "AGUNAN").toUpperCase()}',
                        ),
                        _buildLetterRow('NAMA BARANG', tx.collateralName, isBold: true),
                        _buildLetterRow('DESKRIPSI / TIPE', tx.collateralDescription ?? '-'),
                        _buildLetterRow('GRADE KONDISI', tx.collateralGrade ?? '-'),
                        _buildLetterRow('KODE BARANG', tx.barcode ?? '-', isMonospace: true),
                        _buildLetterRow('KETERANGAN KHUSUS', tx.notes ?? '-'),
                        const SizedBox(height: 8),

                        // IV. KELENGKAPAN & V. CHECKLIST KONDISI
                        if (checklist.isNotEmpty) ...[
                          _buildPaperSectionHeader('IV. KELENGKAPAN'),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.grey.shade300),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Wrap(
                              spacing: 10,
                              runSpacing: 6,
                              children: checklist.map((item) {
                                return Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 14,
                                      height: 14,
                                      decoration: BoxDecoration(
                                        border: Border.all(color: Colors.black87, width: 1),
                                      ),
                                      child: item.checked
                                          ? const Icon(Icons.check, size: 11, color: Color(0xFF14532D))
                                          : null,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      item.name.toUpperCase(),
                                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500),
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          _buildPaperSectionHeader('V. CHECKLIST KONDISI'),
                          Table(
                            border: TableBorder.all(color: Colors.grey.shade400, width: 0.8),
                            columnWidths: const {
                              0: FlexColumnWidth(5),
                              1: FixedColumnWidth(32),
                              2: FixedColumnWidth(32),
                            },
                            children: [
                              TableRow(
                                decoration: BoxDecoration(color: Colors.grey.shade200),
                                children: const [
                                  Padding(
                                    padding: EdgeInsets.all(5),
                                    child: Text('Item Pemeriksaan', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                                  ),
                                  Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(5),
                                      child: Text('N', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                                    ),
                                  ),
                                  Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(5),
                                      child: Text('M', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                                    ),
                                  ),
                                ],
                              ),
                              ...checklist.map((item) {
                                final weightText = item.weight != null ? ' (${item.weight}%)' : '';
                                return TableRow(
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                                      child: Text(
                                        '${item.name}$weightText',
                                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500),
                                      ),
                                    ),
                                    Center(
                                      child: Padding(
                                        padding: const EdgeInsets.all(4),
                                        child: Text(item.normal ? '✓' : '', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                      ),
                                    ),
                                    Center(
                                      child: Padding(
                                        padding: const EdgeInsets.all(4),
                                        child: Text(!item.normal ? '✓' : '', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                      ),
                                    ),
                                  ],
                                );
                              }),
                            ],
                          ),
                          const SizedBox(height: 10),
                        ],

                        // VI. JAMINAN KEPEMILIKAN & TANGGUNG JAWAB
                        _buildPaperSectionHeader('VI. JAMINAN KEPEMILIKAN & TANGGUNG JAWAB'),
                        const Text(
                          '+) PIHAK KEDUA menyatakan dan menjamin bahwa Benda Jaminan yang diserahkan kepada Perusahaan merupakan barang yang dimiliki secara sah oleh PIHAK KEDUA atau PIHAK KEDUA mempunyai hak yang sah untuk menyerahkan Benda Jaminan tersebut sebagai jaminan atas Pinjaman berdasarkan Perjanjian ini.\n'
                          '+) PIHAK KEDUA bertanggung jawab penuh atas segala risiko, dan kerugian yang timbul akibat Barang yang dijadikan jaminan ternyata merupakan barang curian atau bukan milik sah Pihak Kedua serta membebaskan PIHAK PERTAMA dari segala tuntutan hukum.\n'
                          '+) PIHAK PERTAMA berhak untuk membatalkan perjanjian ini dan meminta pengembalian uang sepenuhnya apabila terbukti bahwa Barang yang dijadikan jaminan merupakan barang curian atau bukan milik sah PIHAK KEDUA.',
                          style: TextStyle(fontSize: 11, height: 1.4, color: Color(0xFF1E293B)),
                        ),
                        const SizedBox(height: 10),

                        // VII. OPSI BELI KEMBALI / RINCIAN PINJAMAN
                        _buildPaperSectionHeader('VII. OPSI BELI KEMBALI (RINCIAN PINJAMAN)'),
                        _buildLetterRow('Nilai Pinjaman', pinjamanFormatted, isBold: true),
                        if (tx.loanAmountTerbilang != null && tx.loanAmountTerbilang!.isNotEmpty)
                          _buildLetterRow('TERBILANG', tx.loanAmountTerbilang!, isItalic: true),
                        _buildLetterRow('Bunga / Biaya Titip', bungaFormatted),
                        _buildLetterRow('Biaya Administrasi', adminFormatted),
                        _buildLetterRow('Total Diterima', diterimaFormatted, isBold: true),
                        if (tx.extensionFeeFormatted != null)
                          _buildLetterRow(
                            tx.isSharia == true
                                ? 'Biaya Titip ${tx.extensionCount + 2}'
                                : 'Biaya Tenor ${tx.extensionCount + 2}',
                            '${tx.extensionFeeFormatted!} (${tx.extensionDueDateFormatted ?? "-"})',
                          ),
                        _buildLetterRow('Pelunasan Pinjaman', pelunasanShort, isBold: true),
                        const SizedBox(height: 4),
                        const Text(
                          'Apabila dalam jangka waktu yang ditentukan Pihak Kedua tidak melunasi pinjaman, maka barang jaminan akan dilelang sesuai dengan ketentuan dan kesepakatan kedua belah pihak dan peraturan perundang-undangan yang berlaku.',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontStyle: FontStyle.italic,
                            height: 1.35,
                            color: Color(0xFF475569),
                          ),
                        ),
                        const SizedBox(height: 10),

                        // PASAL 1 - 6 (Sesuai Lembar 3 PDF)
                        ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                          collapsedBackgroundColor: const Color(0xFFF8FAFC),
                          backgroundColor: const Color(0xFFF8FAFC),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                            side: BorderSide(color: Colors.grey.shade300),
                          ),
                          collapsedShape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                            side: BorderSide(color: Colors.grey.shade300),
                          ),
                          title: const Text(
                            'Ketentuan Lengkap Perjanjian (Pasal 1 - Pasal 6)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF14532D),
                            ),
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                          children: [
                            _buildPasalItem(
                              'PASAL 1 — Objek Perjanjian',
                              'Pihak Kedua menyerahkan barang jaminan berupa ${tx.collateralName} (Kode: ${tx.barcode ?? "-"}) kepada Pihak Pertama sesuai checklist kondisi barang.',
                            ),
                            _buildPasalItem(
                              'PASAL 2 — Bunga Dan Imbal Jasa',
                              '1. Pinjaman Ditetapkan Sebesar $pinjamanFormatted\n'
                              '2. Dikenakan Bunga/Biaya Titip sebesar $bungaFormatted\n'
                              '3. Biaya Administrasi sebesar $adminFormatted\n'
                              '4. Total Yang Diterima adalah $diterimaFormatted\n'
                              '5. Pembayaran dilakukan secara CASH / TRANSFER saat penandatanganan perjanjian.',
                            ),
                            _buildPasalItem(
                              'PASAL 3 — Jaminan Kepemilikan dan Tanggung Jawab',
                              'Pihak Kedua menjamin benda jaminan adalah milik sah, bertanggung jawab penuh atas risiko apabila terbukti barang bukan milik sah, dan membebaskan Pihak Pertama dari segala tuntutan hukum.',
                            ),
                            _buildPasalItem(
                              'PASAL 4 — Pembayaran Pinjaman',
                              'Nasabah melakukan pelunasan sesuai nilai pinjaman ($pinjamanFormatted) beserta kewajiban sah lainnya. Setelah pembayaran diverifikasi, transaksi berstatus LUNAS dan barang jaminan dikembalikan setelah verifikasi identitas.',
                            ),
                            _buildPasalItem(
                              'PASAL 5 — Penyelesaian Sengketa',
                              'Setiap perselisihan terlebih dahulu diselesaikan secara musyawarah; apabila tidak tercapai kesepakatan, diselesaikan melalui pengadilan yang berwenang di $cityCourt.',
                            ),
                            _buildPasalItem(
                              'PASAL 6 — Hal-hal Lain',
                              'Segala hal yang belum diatur dalam perjanjian ini diselesaikan berdasarkan ketentuan peraturan perundang-undangan yang berlaku.',
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // VIII. PENGESAHAN & QR VALIDASI DIGITAL
                        _buildPaperSectionHeader('VIII. PENGESAHAN DIGITAL & QR VALIDASI'),
                        const Text(
                          'Demikian kuitansi perjanjian ini dibuat dalam rangkap resmi dengan masing-masing mempunyai kekuatan hukum yang sama dan kedua belah pihak sudah membaca, memahami & menyepakati isi dari perjanjiannya.',
                          style: TextStyle(fontSize: 11, height: 1.35, color: Color(0xFF334155)),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                children: [
                                  const Text('PIHAK PERTAMA', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 6),
                                  const Text(
                                    '(Disahkan Sistem)',
                                    style: TextStyle(fontSize: 9.5, fontStyle: FontStyle.italic, color: Color(0xFF64748B)),
                                  ),
                                  const SizedBox(height: 22),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                    decoration: const BoxDecoration(
                                      border: Border(top: BorderSide(color: Colors.black87, width: 0.8)),
                                    ),
                                    child: Text(
                                      foName.toUpperCase(),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                children: [
                                  const Text('PIHAK KEDUA', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 6),
                                  if (tx.digitalAkad?.isSigned == true &&
                                      tx.digitalAkad?.signatureUrl != null) ...[
                                    SizedBox(
                                      height: 48,
                                      child: AppNetworkImage(
                                        imageUrl: tx.digitalAkad!.signatureUrl,
                                        fit: BoxFit.contain,
                                        placeholderIcon: Icons.draw_rounded,
                                      ),
                                    ),
                                  ] else
                                    GestureDetector(
                                      onTap: () => _openDigitalSignaturePad(
                                        ctx,
                                        tx,
                                        onSignedInSheet: () => Navigator.pop(ctx),
                                      ),
                                      child: Container(
                                        height: 44,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF0FDF4),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: const Color(0xFF86EFAC)),
                                        ),
                                        child: const Text(
                                          'Ketuk untuk TTD Digital',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFF15803D),
                                          ),
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                    decoration: const BoxDecoration(
                                      border: Border(top: BorderSide(color: Colors.black87, width: 0.8)),
                                    ),
                                    child: Text(
                                      customerName,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  if (tx.digitalAkad?.isSigned == true) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      'TTD Digital • ${tx.digitalAkad?.signedAt ?? ""}',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF15803D),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // QR Validasi Akad Digital
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: BarcodeWidget(
                                  barcode: Barcode.qrCode(),
                                  data: tx.digitalAkad?.qrPayload ??
                                      'GASPOL-AKAD|${tx.transactionCode}|$akadNumber',
                                  width: 68,
                                  height: 68,
                                  drawText: false,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tx.digitalAkad?.isSigned == true
                                          ? 'AKAD DIGITAL TERVERIFIKASI'
                                          : 'QR VALIDASI DOKUMEN AKAD',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF14532D),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    const Text(
                                      'Pindai QR code ini untuk memverifikasi keaslian dokumen Surat Perjanjian Gadai secara online.',
                                      style: TextStyle(fontSize: 10, color: Color(0xFF334155), height: 1.3),
                                    ),
                                    if (tx.digitalAkad?.verificationToken != null) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        'Token: ${tx.digitalAkad!.verificationToken!.substring(0, tx.digitalAkad!.verificationToken!.length > 16 ? 16 : tx.digitalAkad!.verificationToken!.length)}...',
                                        style: const TextStyle(
                                          fontSize: 9.5,
                                          fontFamily: 'monospace',
                                          color: Color(0xFF475569),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // TANDA BUKTI PEMBAYARAN BOX
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.black87, width: 1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Center(
                                child: Text(
                                  'TANDA BUKTI PEMBAYARAN',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'NAMA BARANG : ${tx.collateralName}${tx.collateralDescription != null && tx.collateralDescription!.isNotEmpty ? " - ${tx.collateralDescription}" : ""}',
                                style: const TextStyle(fontSize: 10.5),
                              ),
                              Text(
                                'Harga : $pinjamanFormatted',
                                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 6),
                              Table(
                                border: TableBorder.all(color: Colors.grey.shade500, width: 0.8),
                                children: [
                                  TableRow(
                                    decoration: BoxDecoration(color: Colors.grey.shade100),
                                    children: [
                                      _buildTableHeaderCell('DP (Uang Muka)'),
                                      if (tx.extensionFeeFormatted != null)
                                        _buildTableHeaderCell(
                                          tx.isSharia == true
                                              ? 'Biaya Titip ${tx.extensionCount + 2}'
                                              : 'Biaya Tenor ${tx.extensionCount + 2}',
                                        ),
                                      _buildTableHeaderCell('PELUNASAN'),
                                    ],
                                  ),
                                  TableRow(
                                    children: [
                                      _buildTableValueCell('($tglAkadShort)', bungaFormatted),
                                      if (tx.extensionFeeFormatted != null)
                                        _buildTableValueCell(
                                          '(${tx.extensionDueDateFormatted ?? pelunasanShort})',
                                          tx.extensionFeeFormatted!,
                                        ),
                                      _buildTableValueCell('($pelunasanShort)', pinjamanFormatted),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Bottom Sheet Actions
              Container(
                padding: EdgeInsets.fromLTRB(
                  16,
                  12,
                  16,
                  16 + MediaQuery.paddingOf(ctx).bottom,
                ),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 4,
                      offset: Offset(0, -2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    if (tx.digitalAkad?.isSigned != true) ...[
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _openDigitalSignaturePad(
                            ctx,
                            tx,
                            onSignedInSheet: () => Navigator.pop(ctx),
                          ),
                          icon: const Icon(Icons.draw_rounded, size: 17),
                          label: const Text(
                            'Tanda Tangani',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF15803D),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                            elevation: 0,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isDownloadingPdf ? null : () => _downloadAkadPdf(ctx, tx),
                        icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                        label: Text(
                          _isDownloadingPdf ? 'Mengunduh...' : 'Unduh PDF',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                          side: const BorderSide(color: AppColors.primary),
                          foregroundColor: AppColors.primary,
                        ),
                      ),
                    ),
                    if (tx.digitalAkad?.isSigned == true) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(ctx),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                            elevation: 0,
                          ),
                          child: const Text('Tutup'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPaperSectionHeader(String title) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF14532D),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: Colors.white,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  Widget _buildLetterRow(
    String label,
    String value, {
    bool isBold = false,
    bool isItalic = false,
    bool isMonospace = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 122,
            child: Text(
              label,
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569)),
            ),
          ),
          const Text(':  ', style: TextStyle(fontSize: 11.5, color: Color(0xFF475569))),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
                fontStyle: isItalic ? FontStyle.italic : FontStyle.normal,
                fontFamily: isMonospace ? 'monospace' : null,
                color: const Color(0xFF0F172A),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPasalItem(String title, String body) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF14532D)),
          ),
          const SizedBox(height: 2),
          Text(
            body,
            style: const TextStyle(fontSize: 11, height: 1.4, color: Color(0xFF334155)),
          ),
        ],
      ),
    );
  }

  Widget _buildTableHeaderCell(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      child: Text(
        title,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
      ),
    );
  }

  Widget _buildTableValueCell(String dateText, String amountText) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
      child: Column(
        children: [
          Text(dateText, textAlign: TextAlign.center, style: const TextStyle(fontSize: 9.5, color: Color(0xFF475569))),
          const SizedBox(height: 2),
          Text(amountText, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
        ],
      ),
    );
  }

  Widget _buildDueDateCard(TransactionDetailModel tx) {
    final bool isOverdue = tx.isOverdue;
    final int? daysUntilDue = tx.daysUntilDue;

    Color cardBg;
    Color borderColor;
    Color iconBg;
    Color iconColor;
    IconData icon;
    String statusTitle;
    String statusSubtitle;
    String badgeText;
    Color badgeBg;

    if (tx.isAuctioned) {
      cardBg = const Color(0xFFF1F5F9);
      borderColor = const Color(0xFFCBD5E1);
      iconBg = const Color(0xFFE2E8F0);
      iconColor = const Color(0xFF475569);
      icon = Icons.gavel_rounded;
      statusTitle = 'Barang Masuk Lelang';
      statusSubtitle = 'Masa toleransi lelang telah berakhir';
      badgeText = 'DILELANG';
      badgeBg = const Color(0xFF64748B);
    } else if (tx.isAuctionReady) {
      cardBg = const Color(0xFFFEF2F2);
      borderColor = const Color(0xFFFCA5A5);
      iconBg = const Color(0xFFFEE2E2);
      iconColor = const Color(0xFFDC2626);
      icon = Icons.error_outline_rounded;
      statusTitle = 'Status: Siap Lelang';
      statusSubtitle = tx.auctionDateFormatted != null
          ? 'Tenggang berakhir: ${tx.auctionDateFormatted}'
          : 'Masa tenggang telah berakhir';
      badgeText = 'SIAP LELANG';
      badgeBg = const Color(0xFFDC2626);
    } else if (isOverdue) {
      cardBg = AppColors.error.withValues(alpha: 0.08);
      borderColor = AppColors.error.withValues(alpha: 0.35);
      iconBg = AppColors.error.withValues(alpha: 0.15);
      iconColor = AppColors.error;
      icon = Icons.warning_rounded;
      final days = tx.daysOverdue ?? (daysUntilDue != null ? daysUntilDue.abs() : 1);
      statusTitle = 'Lewat Jatuh Tempo ($days Hari)';
      statusSubtitle = tx.auctionDateFormatted != null
          ? 'Toleransi lelang s.d: ${tx.auctionDateFormatted}'
          : 'Jatuh tempo: ${tx.dueDateFormatted ?? tx.dueDate ?? '-'}';
      badgeText = '$days hari lewat';
      badgeBg = AppColors.error;
    } else if (daysUntilDue != null && daysUntilDue <= 3) {
      cardBg = const Color(0xFFFFFBEB);
      borderColor = const Color(0xFFFCD34D);
      iconBg = const Color(0xFFFEF3C7);
      iconColor = const Color(0xFFD97706);
      icon = Icons.notifications_active_rounded;
      statusTitle = 'Segera Jatuh Tempo';
      statusSubtitle = tx.dueDateFormatted ?? tx.dueDate ?? '-';
      badgeText = 'H-$daysUntilDue ($daysUntilDue hari lagi)';
      badgeBg = const Color(0xFFD97706);
    } else {
      cardBg = Colors.white;
      borderColor = AppColors.border;
      iconBg = AppColors.primary.withValues(alpha: 0.1);
      iconColor = AppColors.primary;
      icon = Icons.calendar_today_rounded;
      statusTitle = 'Jatuh Tempo';
      statusSubtitle = tx.dueDateFormatted ?? tx.dueDate ?? '-';
      badgeText = daysUntilDue != null ? '$daysUntilDue hari lagi' : 'Aktif';
      badgeBg = AppColors.success;
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  statusTitle,
                  style: TextStyle(
                    color: isOverdue || tx.isAuctionReady
                        ? AppColors.error
                        : AppColors.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  statusSubtitle,
                  style: TextStyle(
                    color: isOverdue || tx.isAuctionReady
                        ? const Color(0xFF991B1B)
                        : AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              badgeText,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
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
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 6,
            child: Text(
              value,
              style: TextStyle(
                color: valueColor ?? AppColors.textPrimary,
                fontSize: 13,
                height: 1.35,
                fontWeight: isBold ? FontWeight.w600 : FontWeight.w500,
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActions(TransactionDetailModel tx) {
    if (tx.isAuctioned) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.blueGrey.shade300),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.gavel_rounded, color: Color(0xFF475569), size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Barang Agunan Telah Masuk Lelang',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 6),
              Text(
                'Masa toleransi pelunasan telah berakhir dan agunan telah dialihkan ke proses lelang resmi. Silakan hubungi kantor cabang terkait untuk informasi lebih lanjut.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (tx.isAuctionReady) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF87171)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626), size: 22),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Status SIAP LELANG: Segera tebus atau hubungi cabang sebelum pelaksanaan lelang.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF991B1B),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _showRedeemModal(tx),
                icon: const Icon(Icons.redeem_rounded),
                label: const Text('Tebus & Ambil Barang Sekarang'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          if (tx.canExtend) ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _showExtendModal(tx),
                icon: const Icon(Icons.refresh),
                label: const Text('Perpanjang Masa Gadai'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _showRedeemModal(tx),
              icon: const Icon(Icons.redeem),
              label: const Text('Tebus & Ambil Barang'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.success,
                side: const BorderSide(color: AppColors.success),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showExtendModal(TransactionDetailModel tx) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          16 + MediaQuery.paddingOf(ctx).bottom,
        ),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.refresh, color: AppColors.primary, size: 24),
                    SizedBox(width: 8),
                    Text(
                      'Perpanjang Gadai',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const Divider(height: 1),
            const SizedBox(height: 16),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      children: [
                        _buildModalRow('Kode Kontrak', tx.transactionCode, isBold: true),
                        const SizedBox(height: 8),
                        _buildModalRow('Barang Jaminan', tx.collateralName),
                        const SizedBox(height: 8),
                        _buildModalRow('Pokok Pinjaman', Formatters.formatCurrency(tx.loanAmount)),
                        const SizedBox(height: 8),
                        _buildModalRow('Jatuh Tempo Saat Ini', tx.dueDateFormatted ?? tx.dueDate ?? '-'),
                        const SizedBox(height: 8),
                        _buildModalRow('Cabang Pengelola', tx.branch?.name ?? 'Kantor Cabang Terdaftar'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.info_outline, color: AppColors.primary, size: 18),
                            SizedBox(width: 6),
                            Text(
                              'Prosedur Perpanjangan:',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.primary),
                            ),
                          ],
                        ),
                        SizedBox(height: 6),
                        Text(
                          '1. Perpanjangan dilakukan dengan membayar biaya sewa modal (bunga) berjalan.\n'
                          '2. Tenor pinjaman akan otomatis diperpanjang sesuai ketentuan produk.\n'
                          '3. Pembayaran dapat dilakukan via transfer bank / kasir cabang resmi Intira.',
                          style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: tx.transactionCode));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Kode transaksi ${tx.transactionCode} disalin'),
                          backgroundColor: AppColors.success,
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy, size: 18),
                    label: const Text('Salin Nomor Transaksi'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.pushNamed(context, '/branches');
                    },
                    icon: const Icon(Icons.store_outlined, size: 18),
                    label: const Text('Lihat Lokasi & Kontak Cabang'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: const BorderSide(color: AppColors.primary),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showRedeemModal(TransactionDetailModel tx) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          16 + MediaQuery.paddingOf(ctx).bottom,
        ),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.redeem, color: AppColors.success, size: 24),
                    SizedBox(width: 8),
                    Text(
                      'Tebus & Ambil Agunan',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const Divider(height: 1),
            const SizedBox(height: 16),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      children: [
                        _buildModalRow('Kode Transaksi', tx.transactionCode, isBold: true),
                        const SizedBox(height: 8),
                        _buildModalRow('Barang Ditebus', tx.collateralName),
                        const SizedBox(height: 8),
                        _buildModalRow('Pokok Pelunasan', Formatters.formatCurrency(tx.loanAmount)),
                        const SizedBox(height: 8),
                        _buildModalRow('Cabang Penyimpanan', tx.branch?.name ?? 'Kantor Cabang Terdaftar'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.checklist_rounded, color: AppColors.success, size: 18),
                            SizedBox(width: 6),
                            Text(
                              'Persyaratan Pengambilan Barang:',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.success),
                            ),
                          ],
                        ),
                        SizedBox(height: 6),
                        Text(
                          '1. Datang langsung ke kantor cabang penyimpanan barang di atas.\n'
                          '2. Bawa identitas KTP Asli sesuai yang terdaftar pada akun ini.\n'
                          '3. Tunjukkan layar Surat Bukti Gadai / Barcode transaksi di aplikasi ini.\n'
                          '4. Pelunasan tagihan pokok dan sewa modal dilakukan di kasir cabang.\n'
                          '5. Periksa fisik agunan sebelum menandatangani bukti serah terima.',
                          style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.pushNamed(context, '/branches');
                    },
                    icon: const Icon(Icons.navigation_outlined, size: 18),
                    label: const Text('Buka Lokasi Cabang & Jam Operasional'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.success,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: tx.transactionCode));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Kode transaksi ${tx.transactionCode} disalin'),
                          backgroundColor: AppColors.success,
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy, size: 18),
                    label: const Text('Salin Nomor Transaksi'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.border),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModalRow(String label, String value, {bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }

  void _showFullImage(
    BuildContext context, 
    String imageUrl,
    List<CollateralPhotoModel> photos,
    int initialIndex,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => _FullImageViewer(
          photos: photos,
          initialIndex: initialIndex,
        ),
      ),
    );
  }

  void _showSingleImage(BuildContext context, String imageUrl, String title) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            leading: IconButton(
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: () => Navigator.pop(context),
            ),
            title: Text(
              title,
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
            centerTitle: true,
          ),
          body: Center(
            child: InteractiveViewer(
              minScale: 0.5,
              maxScale: 4.0,
              child: AppNetworkImage(
                imageUrl: imageUrl,
                fit: BoxFit.contain,
                placeholderIcon: Icons.image_outlined,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FullImageViewer extends StatefulWidget {
  final List<CollateralPhotoModel> photos;
  final int initialIndex;

  const _FullImageViewer({
    required this.photos,
    required this.initialIndex,
  });

  @override
  State<_FullImageViewer> createState() => _FullImageViewerState();
}

class _FullImageViewerState extends State<_FullImageViewer> {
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
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Foto ${_currentIndex + 1} dari ${widget.photos.length}',
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
        centerTitle: true,
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: widget.photos.length,
        onPageChanged: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        itemBuilder: (context, index) {
          final photo = widget.photos[index];
          final resolvedUrl = ImageUtils.resolveImageUrl(photo.url);
          return Center(
            child: InteractiveViewer(
              minScale: 0.5,
              maxScale: 4.0,
              child: AppNetworkImage(
                imageUrl: resolvedUrl,
                fit: BoxFit.contain,
                placeholderIcon: Icons.image_outlined,
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: widget.photos.length > 1
          ? Container(
              color: Colors.black,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      widget.photos.length,
                      (index) => Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _currentIndex == index
                              ? Colors.white
                              : Colors.white24,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

class _DigitalSignaturePadDialog extends StatefulWidget {
  final String akadNumber;

  const _DigitalSignaturePadDialog({required this.akadNumber});

  @override
  State<_DigitalSignaturePadDialog> createState() =>
      _DigitalSignaturePadDialogState();
}

class _DigitalSignaturePadDialogState extends State<_DigitalSignaturePadDialog> {
  final List<List<Offset>> _strokes = [];
  List<Offset> _currentStroke = [];
  bool _agreed = true;
  bool _isExporting = false;
  static const Size _canvasLogicalSize = Size(320, 170);

  Future<void> _saveSignature() async {
    if (_strokes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Silakan goreskan tanda tangan terlebih dahulu')),
      );
      return;
    }
    if (!_agreed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Centang persetujuan isi perjanjian terlebih dahulu')),
      );
      return;
    }

    setState(() => _isExporting = true);
    try {
      const double scale = 2.0;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.scale(scale, scale);

      final paint = Paint()
        ..color = const Color(0xFF0F172A)
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      for (final stroke in _strokes) {
        if (stroke.length == 1) {
          canvas.drawCircle(stroke.first, 1.3, paint..style = PaintingStyle.fill);
          paint.style = PaintingStyle.stroke;
        } else if (stroke.length > 1) {
          final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
          for (int i = 1; i < stroke.length; i++) {
            path.lineTo(stroke[i].dx, stroke[i].dy);
          }
          canvas.drawPath(path, paint);
        }
      }

      final picture = recorder.endRecording();
      final img = await picture.toImage(
        (_canvasLogicalSize.width * scale).toInt(),
        (_canvasLogicalSize.height * scale).toInt(),
      );
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
      if (byteData != null && mounted) {
        Navigator.pop(context, byteData.buffer.asUint8List());
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.draw_rounded, color: Color(0xFF15803D), size: 22),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Tanda Tangan Digital Akad',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: _isExporting ? null : () => Navigator.pop(context),
                ),
              ],
            ),
            Text(
              'No. Akad: ${widget.akadNumber}',
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: _canvasLogicalSize.width,
                height: _canvasLogicalSize.height,
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: GestureDetector(
                    onPanStart: (details) {
                      setState(() {
                        _currentStroke = [details.localPosition];
                        _strokes.add(_currentStroke);
                      });
                    },
                    onPanUpdate: (details) {
                      final pos = details.localPosition;
                      if (pos.dx >= 0 &&
                          pos.dx <= _canvasLogicalSize.width &&
                          pos.dy >= 0 &&
                          pos.dy <= _canvasLogicalSize.height) {
                        setState(() {
                          _currentStroke.add(pos);
                        });
                      }
                    },
                    child: CustomPaint(
                      size: _canvasLogicalSize,
                      painter: _SignatureStrokePainter(strokes: _strokes),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Goreskan tanda tangan di kotak atas',
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
                TextButton.icon(
                  onPressed: _strokes.isEmpty || _isExporting
                      ? null
                      : () => setState(() => _strokes.clear()),
                  icon: const Icon(Icons.refresh_rounded, size: 15),
                  label: const Text('Hapus', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
            CheckboxListTile(
              value: _agreed,
              onChanged: (val) => setState(() => _agreed = val ?? false),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: const Color(0xFF15803D),
              title: const Text(
                'Saya telah membaca, memahami, dan menyetujui seluruh ketentuan Perjanjian Gadai (Pasal 1 - 6).',
                style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isExporting ? null : _saveSignature,
                icon: _isExporting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.verified_rounded, size: 18),
                label: Text(_isExporting ? 'Menyimpan...' : 'Simpan & Sahkan Akad'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF15803D),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SignatureStrokePainter extends CustomPainter {
  final List<List<Offset>> strokes;

  _SignatureStrokePainter({required this.strokes});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF0F172A)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first, 1.3, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
      } else if (stroke.length > 1) {
        final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
        for (int i = 1; i < stroke.length; i++) {
          path.lineTo(stroke[i].dx, stroke[i].dy);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SignatureStrokePainter oldDelegate) => true;
}
