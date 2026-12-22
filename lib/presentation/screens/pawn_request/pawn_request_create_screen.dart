import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../../config/theme/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/widgets/app_input_styles.dart';
import '../../../data/models/product_model.dart';
import '../../../data/models/branch_model.dart';
import '../../../data/repositories/pawn_request_repository.dart';
import '../../blocs/dashboard/dashboard_bloc.dart';
import '../../blocs/pawn_request/pawn_request_bloc.dart';
import '../../../core/widgets/loading_widget.dart';
import '../../../core/widgets/osm_map_widget.dart';
import 'widgets/multi_camera_capture_screen.dart';

class PawnRequestCreateScreen extends StatefulWidget {
  const PawnRequestCreateScreen({super.key});

  @override
  State<PawnRequestCreateScreen> createState() => _PawnRequestCreateScreenState();
}

class _PawnRequestCreateScreenState extends State<PawnRequestCreateScreen> {
  int _currentStep = 1;
  final _formKey = GlobalKey<FormState>();
  final ImagePicker _picker = ImagePicker();
  bool _isSubmitting = false;
  
  // Daily limit
  static const int _maxDailySubmissions = 3;
  int _todaySubmissionCount = 0;
  bool _isCheckingLimit = true;

  // Form controllers
  final _collateralNameController = TextEditingController();
  final _collateralDescriptionController = TextEditingController();
  final _estimatedValueController = TextEditingController();
  final _requestedAmountController = TextEditingController();
  final _notesController = TextEditingController();
  final _pickupAddressController = TextEditingController();
  final _pickupNotesController = TextEditingController();

  // Selected values
  int? _selectedProductId;
  int? _selectedCategoryId;
  int? _selectedBranchId;
  String _serviceMethod = 'BRANCH_VISIT';
  double? _pickupLatitude;
  double? _pickupLongitude;
  DateTime? _pickupSchedule;
  bool _isGettingLocation = false;
  bool _agreeTerms = false;

  // Photos
  final List<XFile> _photos = [];
  XFile? _verificationSelfie;
  Uint8List? _verificationSelfieBytes;

  // API data
  List<ProductModel> _products = [];
  List<CollateralCategoryModel> _categories = [];
  List<BranchModel> _branches = [];

  @override
  void initState() {
    super.initState();
    // Load form data from API
    context.read<PawnRequestBloc>().add(LoadFormData());
    // Check daily submission limit
    _checkDailyLimit();
  }

  Future<void> _checkDailyLimit() async {
    try {
      final repository = PawnRequestRepository();
      final count = await repository.getTodaySubmissionCount();
      setState(() {
        _todaySubmissionCount = count;
        _isCheckingLimit = false;
      });
      
      // Show warning if limit reached
      if (count >= _maxDailySubmissions) {
        _showDailyLimitReachedDialog();
      }
    } catch (e) {
      setState(() => _isCheckingLimit = false);
    }
  }

  void _showDailyLimitReachedDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.warning_amber_rounded,
                color: Colors.orange,
                size: 48,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Batas Harian Tercapai',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Anda sudah mengajukan $_todaySubmissionCount pengajuan hari ini. Batas maksimal adalah $_maxDailySubmissions pengajuan per hari.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 8),
            const Text(
              'Silakan coba lagi besok.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                Navigator.pop(context); // Close dialog
                Navigator.pop(context); // Go back to list
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text('Kembali'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _collateralNameController.dispose();
    _collateralDescriptionController.dispose();
    _estimatedValueController.dispose();
    _requestedAmountController.dispose();
    _notesController.dispose();
    _pickupAddressController.dispose();
    _pickupNotesController.dispose();
    super.dispose();
  }

  double? _distanceToBranchKm(BranchModel branch) {
    if (_pickupLatitude == null ||
        _pickupLongitude == null ||
        branch.latitude == null ||
        branch.longitude == null) {
      return null;
    }
    return Geolocator.distanceBetween(
          _pickupLatitude!,
          _pickupLongitude!,
          branch.latitude!,
          branch.longitude!,
        ) /
        1000.0;
  }

  Future<void> _fetchPickupLocation() async {
    setState(() => _isGettingLocation = true);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Aktifkan GPS perangkat untuk mengambil lokasi jemput')),
          );
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Izin lokasi diperlukan untuk layanan jemput ke rumah')),
          );
        }
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );

      String? resolvedAddress;
      try {
        final placemarks = await placemarkFromCoordinates(position.latitude, position.longitude);
        if (placemarks.isNotEmpty) {
          final p = placemarks.first;
          resolvedAddress = [
            p.street,
            p.subLocality,
            p.locality,
            p.subAdministrativeArea,
          ].where((e) => e != null && e.isNotEmpty).join(', ');
        }
      } catch (_) {}

      // Untuk sementara layanan Jemput ke Rumah hanya dilayani oleh KC Cempaka Raya
      final pickupBranches = _pickupEligibleBranches;
      BranchModel? nearestBranch;
      double? nearestDist;
      for (final b in pickupBranches) {
        if (b.latitude != null && b.longitude != null) {
          final dist = Geolocator.distanceBetween(
                position.latitude,
                position.longitude,
                b.latitude!,
                b.longitude!,
              ) /
              1000.0;
          if (nearestDist == null || dist < nearestDist) {
            nearestDist = dist;
            nearestBranch = b;
          }
        }
      }
      nearestBranch ??= pickupBranches.firstOrNull;

      if (!mounted) return;
      setState(() {
        _pickupLatitude = position.latitude;
        _pickupLongitude = position.longitude;
        if (_pickupAddressController.text.trim().isEmpty &&
            resolvedAddress != null &&
            resolvedAddress.isNotEmpty) {
          _pickupAddressController.text = resolvedAddress;
        }
        if (nearestBranch != null) {
          _selectedBranchId = nearestBranch.id;
        }
      });

      if (nearestDist != null && nearestDist > 15.0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.orange.shade800,
            content: Text(
              'Jarak ke cabang terdekat ${nearestDist.toStringAsFixed(1)} km (maksimal 15 km untuk jemput).',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mendapatkan lokasi: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isGettingLocation = false);
    }
  }

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _pickupSchedule ?? now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 14)),
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_pickupSchedule ?? now.add(const Duration(hours: 2))),
    );
    if (time == null || !mounted) return;

    setState(() {
      _pickupSchedule = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> _nextStep() async {
    if (_currentStep == 1) {
      if (_formKey.currentState?.validate() ?? false) {
        if (_serviceMethod == 'HOME_PICKUP') {
          // Fallback geocode dari alamat jika koordinat GPS belum tersimpan
          if ((_pickupLatitude == null || _pickupLongitude == null) &&
              _pickupAddressController.text.trim().isNotEmpty) {
            try {
              final locations = await locationFromAddress(_pickupAddressController.text.trim());
              if (locations.isNotEmpty && mounted) {
                setState(() {
                  _pickupLatitude = locations.first.latitude;
                  _pickupLongitude = locations.first.longitude;
                });
              }
            } catch (_) {}
          }

          if (!mounted) return;
          if (_pickupLatitude == null || _pickupLongitude == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('Titik lokasi GPS rumah belum terdeteksi. Tekan tombol "Lokasi GPS" agar petugas mengetahui lokasi Anda.'),
                action: SnackBarAction(
                  label: 'Ambil GPS',
                  textColor: Colors.white,
                  onPressed: _fetchPickupLocation,
                ),
              ),
            );
            return;
          }

          if (_selectedBranchId != null) {
            final branch = _branches.where((b) => b.id == _selectedBranchId).firstOrNull;
            if (branch != null && !branch.supportsHomePickup) {
              _showValueLimitAlert(
                'Cabang Belum Melayani Jemput',
                'Untuk sementara waktu, layanan Jemput ke Rumah hanya tersedia melalui KC Cempaka Raya.',
              );
              return;
            }
            final dist = branch != null ? _distanceToBranchKm(branch) : null;
            if (dist != null && dist > 15.0) {
              _showValueLimitAlert(
                'Di Luar Radius Jemput',
                'Lokasi penjemputan berjarak ${dist.toStringAsFixed(1)} km dari ${branch!.name} '
                    '(maksimal radius layanan jemput 15 km). Gunakan metode Datang ke Cabang.',
              );
              return;
            }
          } else {
            _showValueLimitAlert(
              'Cabang Jemput Belum Tersedia',
              'Untuk sementara waktu layanan Jemput ke Rumah hanya dilayani melalui KC Cempaka Raya.',
            );
            return;
          }
        }
        setState(() => _currentStep = 2);
      }
    } else if (_currentStep == 2) {
      if (_verificationSelfie == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Foto selfie verifikasi bersama barang wajib diambil langsung melalui kamera'),
          ),
        );
        return;
      }
      if (_photos.length < AppConstants.minPhotos) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Minimal upload atau ambil ${AppConstants.minPhotos} foto barang dari segala sisi (depan, belakang, kiri, kanan / atas)',
            ),
          ),
        );
        return;
      }
      setState(() => _currentStep = 3);
    }
  }

  Future<void> _takeVerificationSelfie() async {
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (photo != null && mounted) {
        final bytes = await photo.readAsBytes();
        if (!mounted) return;
        setState(() {
          _verificationSelfie = photo;
          _verificationSelfieBytes = bytes;
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membuka kamera selfie: $e')),
      );
    }
  }

  void _prevStep() {
    if (_currentStep > 1) {
      setState(() => _currentStep--);
    }
  }

  Future<void> _pickPhotos() async {
    if (_photos.length >= AppConstants.maxPhotos) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maksimal ${AppConstants.maxPhotos} foto barang')),
      );
      return;
    }

    final List<XFile> images = await _picker.pickMultiImage(
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 85,
    );

    if (images.isNotEmpty && mounted) {
      final remaining = AppConstants.maxPhotos - _photos.length;
      setState(() {
        _photos.addAll(images.take(remaining));
      });
    }
  }

  Future<void> _takePhoto() async {
    if (_photos.length >= AppConstants.maxPhotos) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maksimal ${AppConstants.maxPhotos} foto barang')),
      );
      return;
    }

    final List<XFile>? captured = await Navigator.push<List<XFile>>(
      context,
      MaterialPageRoute(
        builder: (_) => MultiCameraCaptureScreen(
          maxPhotos: AppConstants.maxPhotos,
          existingCount: _photos.length,
        ),
      ),
    );

    if (captured != null && captured.isNotEmpty && mounted) {
      final remaining = AppConstants.maxPhotos - _photos.length;
      setState(() {
        _photos.addAll(captured.take(remaining));
      });
    }
  }

  void _removePhoto(int index) {
    setState(() {
      _photos.removeAt(index);
    });
  }

  void _submitRequest() {
    // Check daily limit before submission
    if (_todaySubmissionCount >= _maxDailySubmissions) {
      _showDailyLimitReachedDialog();
      return;
    }

    if (!_agreeTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Anda harus menyetujui syarat dan ketentuan')),
      );
      return;
    }

    if (_selectedProductId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih produk pinjaman')),
      );
      return;
    }

    // Parse loan amount
    final loanAmountStr = _requestedAmountController.text.replaceAll('.', '');
    final loanAmount = double.tryParse(loanAmountStr) ?? 0;

    if (loanAmount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Masukkan jumlah pinjaman yang valid')),
      );
      return;
    }

    // Parse estimated value - now required
    final estValueStr = _estimatedValueController.text.replaceAll('.', '');
    final estimatedValue = double.tryParse(estValueStr) ?? 0;

    if (estimatedValue <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Masukkan estimasi nilai barang')),
      );
      return;
    }

    // Validate loan amount doesn't exceed estimated value
    if (loanAmount > estimatedValue) {
      _showValueLimitAlert(
        'Jumlah Melebihi Batas',
        'Jumlah pinjaman (Rp ${_requestedAmountController.text}) tidak boleh melebihi estimasi nilai barang (Rp ${_estimatedValueController.text})',
      );
      return;
    }

    // Convert photos to File list
    final photoFiles = _photos.map((xfile) => File(xfile.path)).toList();

    // Submit via BLoC
    context.read<PawnRequestBloc>().add(SubmitPawnRequest(
      productId: _selectedProductId!,
      categoryId: _selectedCategoryId,
      collateralName: _collateralNameController.text,
      collateralDescription: _collateralDescriptionController.text.isNotEmpty
          ? _collateralDescriptionController.text
          : null,
      estimatedValue: estimatedValue,
      loanAmount: loanAmount,
      preferredBranchId: _selectedBranchId,
      serviceMethod: _serviceMethod,
      pickupAddress: _serviceMethod == 'HOME_PICKUP' ? _pickupAddressController.text.trim() : null,
      pickupLatitude: _serviceMethod == 'HOME_PICKUP' ? _pickupLatitude : null,
      pickupLongitude: _serviceMethod == 'HOME_PICKUP' ? _pickupLongitude : null,
      pickupSchedule: _serviceMethod == 'HOME_PICKUP' && _pickupSchedule != null
          ? DateFormat('yyyy-MM-dd HH:mm:ss').format(_pickupSchedule!)
          : null,
      pickupNotes: _serviceMethod == 'HOME_PICKUP' && _pickupNotesController.text.trim().isNotEmpty
          ? _pickupNotesController.text.trim()
          : null,
      notes: _notesController.text.isNotEmpty ? _notesController.text : null,
      verificationSelfie: _verificationSelfie != null ? File(_verificationSelfie!.path) : null,
      photos: photoFiles,
    ));
  }

  void _showValueLimitAlert(String title, String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.warning_amber_rounded,
                color: Colors.orange,
                size: 48,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
              ),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text('Mengerti'),
            ),
          ),
        ],
      ),
    );
  }

  void _validateLoanAgainstEstimate() {
    final estRaw = _estimatedValueController.text.replaceAll('.', '');
    final estimatedValue = double.tryParse(estRaw) ?? 0;
    
    final loanRaw = _requestedAmountController.text.replaceAll('.', '');
    final loanAmount = double.tryParse(loanRaw) ?? 0;
    
    if (estimatedValue > 0 && loanAmount > estimatedValue) {
      _showValueLimitAlert(
        'Jumlah Melebihi Batas',
        'Jumlah pinjaman tidak boleh melebihi estimasi nilai barang (Rp ${_estimatedValueController.text})',
      );
      // Reset to max allowed value (estimated value)
      final formatted = estimatedValue.toInt().toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (Match m) => '${m[1]}.',
      );
      _requestedAmountController.text = formatted;
      _requestedAmountController.selection = TextSelection.collapsed(
        offset: _requestedAmountController.text.length,
      );
    }
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline,
                color: Colors.red,
                size: 48,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Pengajuan Gagal',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
                height: 1.4,
              ),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text('Tutup'),
            ),
          ),
        ],
      ),
    );
  }

  void _showTermsDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Syarat dan Ketentuan',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Dengan mengajukan gadai, saya menyatakan bahwa:',
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 16),
              _buildTermItem('1', 'Barang yang saya gadaikan adalah milik saya sendiri dan bukan hasil dari tindak kejahatan.'),
              _buildTermItem('2', 'Saya bertanggung jawab penuh atas keaslian dan kepemilikan barang yang digadaikan.'),
              _buildTermItem('3', 'Saya bersedia memberikan informasi yang benar dan akurat mengenai barang jaminan.'),
              _buildTermItem('4', 'Saya memahami bahwa barang akan ditahan sebagai jaminan hingga pinjaman dilunasi.'),
              _buildTermItem('5', 'Saya bersedia membayar bunga dan biaya administrasi sesuai ketentuan yang berlaku.'),
              _buildTermItem('6', 'Saya memahami bahwa jika tidak melunasi pinjaman sesuai jangka waktu, barang dapat dilelang.'),
              _buildTermItem('7', 'Saya menyetujui bahwa keputusan penilaian barang sepenuhnya menjadi wewenang pihak Intira Solusi.'),
              const SizedBox(height: 16),
              Text(
                'Dengan mencentang kotak persetujuan, saya menyatakan telah membaca, memahami, dan menyetujui seluruh syarat dan ketentuan di atas.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text('Saya Mengerti'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTermItem(String number, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                number,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _getProductName(int? id) {
    if (id == null) return '-';
    final product = _products.where((p) => p.id == id).firstOrNull;
    return product?.name ?? '-';
  }

  String _getCategoryName(int? id) {
    if (id == null) return '-';
    final category = _categories.where((c) => c.id == id).firstOrNull;
    return category?.name ?? '-';
  }

  List<BranchModel> get _pickupEligibleBranches =>
      _branches.where((b) => b.supportsHomePickup).toList();

  String _getBranchName(int? id) {
    if (id == null) return 'Tidak dipilih';
    final branch = _branches.where((b) => b.id == id).firstOrNull;
    return branch?.name ?? 'Tidak dipilih';
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<PawnRequestBloc, PawnRequestState>(
      listener: (context, state) {
        if (state is PawnRequestFormLoaded) {
          setState(() {
            _products = state.products;
            _categories = state.categories;
            _branches = state.branches;
            if (_serviceMethod == 'HOME_PICKUP') {
              _selectedBranchId = _pickupEligibleBranches.firstOrNull?.id;
            }
          });
        } else if (state is PawnRequestSubmitSuccess) {
          setState(() => _isSubmitting = false);
          try {
            context.read<DashboardBloc>().add(DashboardRefresh());
          } catch (_) {}
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text('Pengajuan ${state.requestCode} berhasil dibuat!'),
                backgroundColor: AppColors.success,
              ),
            );
          Navigator.pushReplacementNamed(
            context,
            '/pawn-requests/${state.requestCode}',
          );
        } else if (state is PawnRequestError) {
          setState(() => _isSubmitting = false);
          _showErrorDialog(state.message);
        } else if (state is PawnRequestLoading) {
          // Only set submitting if we're on step 3
          if (_currentStep == 3) {
            setState(() => _isSubmitting = true);
          }
        }
      },
      builder: (context, state) {
        // Show loading while form data is being loaded
        if (state is PawnRequestFormLoading) {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: Column(
              children: [
                _buildHeader(),
                const Expanded(
                  child: Center(
                    child: LoadingWidget(message: 'Memuat data...'),
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          backgroundColor: AppColors.background,
          body: Column(
            children: [
              _buildHeader(),
              Expanded(
                child: SingleChildScrollView(
                  child: _buildContent(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader() {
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
                      'Ajukan Gadai Online',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Isi formulir berikut untuk taksiran barang agunan',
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

  Widget _buildContent() {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 28 + bottomInset),
      child: Column(
        children: [
          _buildStepIndicator(),
          const SizedBox(height: 14),
          if (_currentStep == 1) _buildStep1(),
          if (_currentStep == 2)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: AppInputStyles.cardDecoration(),
              child: _buildStep2(),
            ),
          if (_currentStep == 3)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: AppInputStyles.cardDecoration(),
              child: _buildStep3(),
            ),
        ],
      ),
    );
  }

  String get _currentStepCaption {
    switch (_currentStep) {
      case 1:
        return 'Langkah 1/3 • Informasi Barang & Layanan';
      case 2:
        return 'Langkah 2/3 • Foto Barang Jaminan';
      default:
        return 'Langkah 3/3 • Konfirmasi & Kirim';
    }
  }

  Widget _buildStepIndicator() {
    final quotaFull = _todaySubmissionCount >= _maxDailySubmissions;
    final remainingQuota = _maxDailySubmissions - _todaySubmissionCount;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: AppInputStyles.cardDecoration(),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _currentStepCaption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              if (!_isCheckingLimit) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: quotaFull
                        ? const Color(0xFFFEE2E2)
                        : const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$remainingQuota/$_maxDailySubmissions kuota',
                    style: TextStyle(
                      color: quotaFull
                          ? const Color(0xFFDC2626)
                          : const Color(0xFF15803D),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _buildStepNode(
                step: 1,
                label: 'Info',
                icon: Icons.description_outlined,
              ),
              _buildStepTrack(afterStep: 1),
              _buildStepNode(
                step: 2,
                label: 'Foto',
                icon: Icons.camera_alt_outlined,
              ),
              _buildStepTrack(afterStep: 2),
              _buildStepNode(
                step: 3,
                label: 'Kirim',
                icon: Icons.send_rounded,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStepNode({
    required int step,
    required String label,
    required IconData icon,
  }) {
    final isReached = _currentStep >= step;
    final isCurrent = _currentStep == step;
    final isDone = _currentStep > step;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: isCurrent ? 34 : 30,
          height: isCurrent ? 34 : 30,
          decoration: BoxDecoration(
            color: isReached ? const Color(0xFF15803D) : Colors.grey.shade200,
            shape: BoxShape.circle,
            border: isCurrent
                ? Border.all(
                    color: const Color(0xFF86EFAC),
                    width: 2.5,
                  )
                : null,
            boxShadow: isCurrent
                ? [
                    BoxShadow(
                      color: const Color(0xFF15803D).withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Icon(
            isDone ? Icons.check_rounded : icon,
            size: 16,
            color: isReached ? Colors.white : Colors.grey.shade500,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isReached ? FontWeight.w700 : FontWeight.w500,
            color: isReached ? const Color(0xFF14532D) : AppColors.textMuted,
          ),
        ),
      ],
    );
  }

  Widget _buildStepTrack({required int afterStep}) {
    final isPassed = _currentStep > afterStep;
    final isActiveSegment = _currentStep == afterStep;

    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 18, left: 6, right: 6),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            height: 4,
            decoration: BoxDecoration(
              gradient: isPassed
                  ? const LinearGradient(
                      colors: [Color(0xFF15803D), Color(0xFF16A34A)],
                    )
                  : isActiveSegment
                      ? LinearGradient(
                          colors: [
                            const Color(0xFF15803D),
                            const Color(0xFF86EFAC).withValues(alpha: 0.55),
                            Colors.grey.shade200,
                          ],
                        )
                      : null,
              color: isPassed || isActiveSegment ? null : Colors.grey.shade200,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFormSectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: AppInputStyles.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 16, color: AppColors.primary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: Colors.grey.shade200),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  // Step 1: Product & Collateral Info
  Widget _buildStep1() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildFormSectionCard(
            title: 'Informasi Barang',
            icon: Icons.inventory_2_outlined,
            children: [
              _buildLabel('Produk Pinjaman', required: true),
              const SizedBox(height: 6),
              DropdownButtonFormField<int>(
                key: ValueKey('product_$_selectedProductId'),
                initialValue: _selectedProductId,
                decoration: _inputDecoration('Pilih Produk'),
                isExpanded: true,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13.5,
                ),
                items: _products.map((p) {
                  return DropdownMenuItem(
                    value: p.id,
                    child: Text(
                      p.name,
                      style: const TextStyle(color: AppColors.textPrimary),
                    ),
                  );
                }).toList(),
                onChanged: (value) => setState(() => _selectedProductId = value),
                validator: (value) => value == null ? 'Pilih produk pinjaman' : null,
              ),
              const SizedBox(height: 12),

              _buildLabel('Kategori Barang', required: true),
              const SizedBox(height: 6),
              DropdownButtonFormField<int>(
                key: ValueKey('category_$_selectedCategoryId'),
                initialValue: _selectedCategoryId,
                decoration: _inputDecoration('Pilih Kategori'),
                isExpanded: true,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13.5,
                ),
                items: _categories.map((c) {
                  return DropdownMenuItem(
                    value: c.id,
                    child: Text(
                      c.name,
                      style: const TextStyle(color: AppColors.textPrimary),
                    ),
                  );
                }).toList(),
                onChanged: (value) => setState(() => _selectedCategoryId = value),
                validator: (value) => value == null ? 'Pilih kategori barang' : null,
              ),
              const SizedBox(height: 12),

              _buildLabel('Nama Barang Jaminan', required: true),
              const SizedBox(height: 6),
              TextFormField(
                controller: _collateralNameController,
                decoration: _inputDecoration('Contoh: Cincin Emas 5 gram'),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Nama barang wajib diisi';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),

              _buildLabel('Deskripsi Barang'),
              const SizedBox(height: 6),
              TextFormField(
                controller: _collateralDescriptionController,
                decoration: _inputDecoration('Warna, kelengkapan, kondisi barang (opsional)'),
                maxLines: 2,
              ),
            ],
          ),
          const SizedBox(height: 12),

          _buildFormSectionCard(
            title: 'Estimasi & Pinjaman',
            icon: Icons.payments_outlined,
            children: [
              _buildLabel('Estimasi Nilai Barang', required: true),
              const SizedBox(height: 6),
              TextFormField(
                controller: _estimatedValueController,
                decoration: _inputDecoration('0').copyWith(
                  prefixText: 'Rp ',
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  _ThousandsSeparatorFormatter(),
                ],
                textAlign: TextAlign.right,
                onChanged: (value) {
                  final rawValue = value.replaceAll('.', '');
                  final numValue = double.tryParse(rawValue) ?? 0;
                  if (numValue > 25000000) {
                    _showValueLimitAlert(
                      'Batas Maksimal',
                      'Estimasi nilai barang maksimal Rp 25.000.000',
                    );
                    _estimatedValueController.text = '25.000.000';
                    _estimatedValueController.selection = TextSelection.collapsed(
                      offset: _estimatedValueController.text.length,
                    );
                  }
                  _validateLoanAgainstEstimate();
                },
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Estimasi nilai barang wajib diisi';
                  }
                  final rawValue = value.replaceAll('.', '');
                  final numValue = double.tryParse(rawValue) ?? 0;
                  if (numValue <= 0) {
                    return 'Masukkan estimasi nilai yang valid';
                  }
                  if (numValue > 25000000) {
                    return 'Maksimal Rp 25.000.000';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 4),
              const Text(
                'Maksimal Rp 25.000.000',
                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
              const SizedBox(height: 12),

              _buildLabel('Jumlah Pinjaman yang Diinginkan', required: true),
              const SizedBox(height: 6),
              TextFormField(
                controller: _requestedAmountController,
                decoration: _inputDecoration('0').copyWith(
                  prefixText: 'Rp ',
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  _ThousandsSeparatorFormatter(),
                ],
                textAlign: TextAlign.right,
                style: const TextStyle(fontWeight: FontWeight.w600),
                onChanged: (value) => _validateLoanAgainstEstimate(),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Jumlah pinjaman wajib diisi';
                  }
                  final rawValue = value.replaceAll('.', '');
                  final loanAmount = double.tryParse(rawValue) ?? 0;
                  if (loanAmount <= 0) {
                    return 'Masukkan jumlah pinjaman yang valid';
                  }
                  final estRaw = _estimatedValueController.text.replaceAll('.', '');
                  final estimatedValue = double.tryParse(estRaw) ?? 0;
                  if (estimatedValue > 0 && loanAmount > estimatedValue) {
                    return 'Tidak boleh melebihi estimasi nilai barang';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 4),
              const Text(
                'Maksimal sesuai estimasi nilai barang',
                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 12),

          _buildFormSectionCard(
            title: 'Metode & Lokasi Layanan',
            icon: Icons.storefront_outlined,
            children: [
              _buildLabel('Metode Layanan', required: true),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildServiceOptionCard(
                      value: 'BRANCH_VISIT',
                      title: 'Datang ke Cabang',
                      subtitle: 'Kunjungi cabang langsung',
                      icon: Icons.storefront_outlined,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildServiceOptionCard(
                      value: 'HOME_PICKUP',
                      title: 'Jemput ke Rumah',
                      subtitle: 'KC Cempaka Raya • ≤15 km',
                      icon: Icons.delivery_dining_outlined,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              if (_serviceMethod == 'HOME_PICKUP') ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFBBF7D0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.location_on, size: 18, color: Color(0xFF15803D)),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Text(
                              'Detail Penjemputan Petugas (Gratis)',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF14532D),
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _isGettingLocation ? null : _fetchPickupLocation,
                            icon: _isGettingLocation
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.my_location, size: 15),
                            label: Text(
                              _isGettingLocation ? 'Mencari...' : 'Lokasi GPS',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ],
                      ),
                      if (_pickupLatitude != null && _pickupLongitude != null) ...[
                        Builder(
                          builder: (context) {
                            final selectedBranch = _selectedBranchId != null
                                ? _branches.where((b) => b.id == _selectedBranchId).firstOrNull
                                : null;
                            final dist = selectedBranch != null ? _distanceToBranchKm(selectedBranch) : null;
                            final outOfRange = dist != null && dist > 15.0;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                OsmMapWidget(
                                  pins: [
                                    OsmMapPin(
                                      latitude: _pickupLatitude!,
                                      longitude: _pickupLongitude!,
                                      label: 'Lokasi Jemput Anda',
                                      icon: Icons.home,
                                      color: const Color(0xFFDC2626),
                                    ),
                                    if (selectedBranch != null &&
                                        selectedBranch.latitude != null &&
                                        selectedBranch.longitude != null)
                                      OsmMapPin(
                                        latitude: selectedBranch.latitude!,
                                        longitude: selectedBranch.longitude!,
                                        label: selectedBranch.name,
                                        icon: Icons.storefront,
                                        color: const Color(0xFF2563EB),
                                      ),
                                  ],
                                  height: 150,
                                  borderRadius: 10,
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: outOfRange ? const Color(0xFFFEF2F2) : Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: outOfRange ? const Color(0xFFFECACA) : const Color(0xFFBBF7D0),
                                    ),
                                  ),
                                  child: Text(
                                    dist != null
                                        ? 'Titik GPS tersimpan • Jarak ke ${selectedBranch!.name}: ${dist.toStringAsFixed(1)} km ${outOfRange ? "(Melebihi maks. 15 km!)" : "(Dalam jangkauan)"}'
                                        : 'Titik GPS tersimpan: ${_pickupLatitude!.toStringAsFixed(5)}, ${_pickupLongitude!.toStringAsFixed(5)}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: outOfRange ? const Color(0xFFB91C1C) : const Color(0xFF15803D),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ] else if (!_isGettingLocation) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFBEB),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFFDE68A)),
                          ),
                          child: const Text(
                            'Tekan "Lokasi GPS" agar titik lokasi rumah Anda tampil di peta petugas penjemput.',
                            style: TextStyle(fontSize: 11.5, color: Color(0xFF92400E)),
                          ),
                        ),
                      ],
                      TextFormField(
                        controller: _pickupAddressController,
                        decoration: _inputDecoration('Alamat lengkap penjemputan barang *'),
                        maxLines: 2,
                        validator: (value) {
                          if (_serviceMethod == 'HOME_PICKUP' && (value == null || value.trim().isEmpty)) {
                            return 'Alamat penjemputan wajib diisi';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      InkWell(
                        onTap: _pickSchedule,
                        borderRadius: BorderRadius.circular(10),
                        child: InputDecorator(
                          decoration: _inputDecoration('Jadwal Jemput Diinginkan (Opsional)'),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _pickupSchedule != null
                                    ? DateFormat('dd MMM yyyy, HH:mm').format(_pickupSchedule!)
                                    : 'Pilih tanggal & jam jemput',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: _pickupSchedule != null ? AppColors.textPrimary : AppColors.textMuted,
                                ),
                              ),
                              const Icon(Icons.calendar_today_outlined, size: 17, color: AppColors.textSecondary),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _pickupNotesController,
                        decoration: _inputDecoration('Patokan rumah / warna pagar (opsional)'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              _buildLabel(
                _serviceMethod == 'HOME_PICKUP' ? 'Cabang Pelaksana Jemput' : 'Cabang Preferensi',
                required: _serviceMethod == 'HOME_PICKUP',
              ),
              const SizedBox(height: 6),
              Builder(
                builder: (context) {
                  final branchOptions = _serviceMethod == 'HOME_PICKUP'
                      ? _pickupEligibleBranches
                      : _branches;
                  final validBranchId = branchOptions.any((b) => b.id == _selectedBranchId)
                      ? _selectedBranchId
                      : (_serviceMethod == 'HOME_PICKUP' ? branchOptions.firstOrNull?.id : null);

                  return DropdownButtonFormField<int>(
                    key: ValueKey('branch_${_serviceMethod}_$validBranchId'),
                    initialValue: validBranchId,
                    decoration: _inputDecoration(
                      _serviceMethod == 'HOME_PICKUP'
                          ? 'KC Cempaka Raya'
                          : 'Pilih Cabang (Opsional)',
                    ),
                    isExpanded: true,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13.5,
                    ),
                    items: branchOptions.map((b) {
                      final dist = _distanceToBranchKm(b);
                      final label = dist != null
                          ? '${b.name} (${dist.toStringAsFixed(1)} km)'
                          : b.name;
                      return DropdownMenuItem(
                        value: b.id,
                        child: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.textPrimary),
                        ),
                      );
                    }).toList(),
                    onChanged: _serviceMethod == 'HOME_PICKUP' && branchOptions.length <= 1
                        ? null
                        : (value) => setState(() => _selectedBranchId = value),
                  );
                },
              ),
              const SizedBox(height: 4),
              Text(
                _serviceMethod == 'HOME_PICKUP'
                    ? 'Untuk sementara waktu, layanan Jemput ke Rumah hanya dilayani oleh KC Cempaka Raya (maksimal radius 15 km)'
                    : 'Cabang yang ingin Anda kunjungi untuk proses gadai',
                style: TextStyle(
                  fontSize: 11,
                  color: _serviceMethod == 'HOME_PICKUP'
                      ? const Color(0xFF15803D)
                      : AppColors.textMuted,
                  fontWeight: _serviceMethod == 'HOME_PICKUP' ? FontWeight.w500 : FontWeight.normal,
                ),
              ),
              const SizedBox(height: 12),

              _buildLabel('Catatan Tambahan'),
              const SizedBox(height: 6),
              TextFormField(
                controller: _notesController,
                decoration: _inputDecoration('Catatan untuk admin (opsional)'),
                maxLines: 2,
              ),
            ],
          ),
          const SizedBox(height: 18),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _nextStep,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                minimumSize: const Size(0, 50),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      'Lanjut ke Foto Barang',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  Icon(Icons.arrow_forward_rounded, size: 18),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Step 2: Photos (Selfie Verifikasi Wajib Kamera + Foto Barang)
  Widget _buildStep2() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Selfie Verifikasi (Wajib Kamera Langsung)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDF4),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _verificationSelfie != null
                  ? const Color(0xFF16A34A)
                  : const Color(0xFFBBF7D0),
              width: _verificationSelfie != null ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: const Color(0xFF15803D),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.verified_user_outlined,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '1. Foto Selfie + Barang *',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF14532D),
                          ),
                        ),
                        SizedBox(height: 1),
                        Text(
                          'Wajib kamera langsung • Anti tiket fiktif',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF15803D),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_verificationSelfie != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCFCE7),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check_circle, size: 13, color: Color(0xFF15803D)),
                          SizedBox(width: 4),
                          Text(
                            'Siap',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF15803D),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'Ambil foto selfie langsung Anda sambil memegang / memperlihatkan barang jaminan dengan jelas.',
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF334155),
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 12),
              if (_verificationSelfieBytes != null) ...[
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(
                        _verificationSelfieBytes!,
                        width: double.infinity,
                        height: 185,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _verificationSelfie = null;
                          _verificationSelfieBytes = null;
                        }),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.close, color: Colors.white, size: 16),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _takeVerificationSelfie,
                    icon: const Icon(Icons.camera_front_rounded, size: 17),
                    label: const Text('Ambil Ulang Selfie (Kamera)'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF15803D),
                      side: const BorderSide(color: Color(0xFF16A34A)),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ] else
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _takeVerificationSelfie,
                    icon: const Icon(Icons.camera_front_rounded, size: 19),
                    label: const Text(
                      'Buka Kamera Selfie Verifikasi',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF15803D),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // 2. Foto Barang Jaminan
        Center(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.camera_alt,
              size: 28,
              color: AppColors.primary,
            ),
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          '2. Foto Barang Jaminan *',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 15.5,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Minimal ${AppConstants.minPhotos} foto dari segala sisi (depan, belakang, kiri, kanan / atas), maks ${AppConstants.maxPhotos}',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12.5,
          ),
        ),
        const SizedBox(height: 18),

        // Photo Preview Grid
        if (_photos.isNotEmpty) ...[
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: _photos.length,
            itemBuilder: (context, index) {
              return Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      File(_photos[index].path),
                      width: double.infinity,
                      height: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: GestureDetector(
                      onTap: () => _removePhoto(index),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close,
                          color: Colors.white,
                          size: 14,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
        ],

        // Upload Galeri + Kamera Multi-Foto
        if (_photos.length < AppConstants.maxPhotos) ...[
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: _pickPhotos,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      border: Border.all(
                        color: const Color(0xFFCBD5E1),
                        width: 1.4,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: const BoxDecoration(
                            color: Color(0xFFF0FDF4),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.photo_library_outlined,
                            size: 26,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Upload Galeri',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF1E293B),
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Pilih multi foto',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: _takePhoto,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      border: Border.all(
                        color: const Color(0xFF86EFAC),
                        width: 1.5,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.camera_alt_rounded,
                            size: 26,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Foto Kamera',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF14532D),
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Jepret multi foto',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],

        Text(
          'Minimal ${AppConstants.minPhotos} foto, maksimal ${AppConstants.maxPhotos} foto (${_photos.length}/${AppConstants.maxPhotos} • JPG/PNG max 5MB)',
          style: TextStyle(
            fontSize: 11,
            color: _photos.length >= AppConstants.minPhotos ? AppColors.success : AppColors.textMuted,
            fontWeight: _photos.length >= AppConstants.minPhotos ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
        const SizedBox(height: 20),

        // Tips
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.blue.shade50,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.lightbulb, color: Colors.blue.shade700, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    'Panduan 4–8 foto barang:',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Colors.blue.shade800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildTip('Foto barang dari segala sisi: depan, belakang, kiri, kanan, dan atas'),
              _buildTip('Pastikan pencahayaan terang dan barang terlihat jelas tanpa blur'),
              _buildTip('Sertakan foto kelengkapan, label/merk, atau nomor seri jika ada'),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Navigation Buttons
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _prevStep,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
                  side: BorderSide(color: Colors.grey.shade300),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.arrow_back, size: 18, color: AppColors.textPrimary),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Kembali',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: _nextStep,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        'Lanjut',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    SizedBox(width: 6),
                    Icon(Icons.arrow_forward, size: 18),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTip(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.check, color: Colors.blue.shade700, size: 14),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: Colors.blue.shade700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Step 3: Confirmation
  Widget _buildStep3() {
    return Column(
      children: [
        // Header
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.success.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.check_circle,
            size: 32,
            color: AppColors.success,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Konfirmasi Pengajuan',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Pastikan data sudah benar sebelum mengirim',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 24),

        // Summary
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.grey.shade50,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              _buildSummaryItem('Produk', _getProductName(_selectedProductId)),
              _buildSummaryItem('Kategori Barang', _getCategoryName(_selectedCategoryId)),
              _buildSummaryItem('Barang Jaminan', _collateralNameController.text),
              _buildSummaryItem(
                'Jumlah Pinjaman',
                'Rp ${_requestedAmountController.text}',
                isHighlighted: true,
              ),
              _buildSummaryItem(
                'Selfie Verifikasi',
                _verificationSelfie != null ? 'Terambil (Kamera Langsung)' : 'Belum diambil',
              ),
              _buildSummaryItem('Jumlah Foto Barang', '${_photos.length} foto'),
              _buildSummaryItem(
                'Metode Layanan',
                _serviceMethod == 'HOME_PICKUP' ? 'Jemput ke Rumah (Gratis)' : 'Datang ke Cabang',
                isHighlighted: true,
              ),
              if (_serviceMethod == 'HOME_PICKUP')
                _buildSummaryItem('Alamat Jemput', _pickupAddressController.text),
              if (_serviceMethod == 'HOME_PICKUP' && _pickupSchedule != null)
                _buildSummaryItem('Jadwal Jemput', DateFormat('dd MMM yyyy, HH:mm').format(_pickupSchedule!)),
              _buildSummaryItem('Cabang Preferensi', _getBranchName(_selectedBranchId)),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Terms Checkbox
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade200),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: Checkbox(
                  value: _agreeTerms,
                  onChanged: (value) => setState(() => _agreeTerms = value ?? false),
                  activeColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _agreeTerms = !_agreeTerms),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Saya menyetujui',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      GestureDetector(
                        onTap: () => _showTermsDialog(),
                        child: const Text(
                          'Syarat dan Ketentuan',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      // const SizedBox(height: 4),
                      Text(
                        'yang berlaku untuk pengajuan gadai',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Navigation Buttons
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _isSubmitting ? null : _prevStep,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
                  side: BorderSide(color: Colors.grey.shade300),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.arrow_back, size: 18, color: _isSubmitting ? Colors.grey : AppColors.textPrimary),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Kembali',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _isSubmitting ? Colors.grey : AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: (_agreeTerms && !_isSubmitting) ? _submitRequest : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  disabledBackgroundColor: Colors.grey.shade300,
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.send, size: 18),
                          SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Kirim',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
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
    );
  }

  Widget _buildSummaryItem(String label, String value, {bool isHighlighted = false}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Colors.grey.shade200),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            textAlign: TextAlign.left,
            style: TextStyle(
              fontSize: 10,
              color: AppColors.textMuted,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value.isEmpty ? '-' : value,
            textAlign: TextAlign.left,
            style: TextStyle(
              fontWeight: isHighlighted ? FontWeight.w600 : FontWeight.w500,
              color: isHighlighted ? AppColors.primary : AppColors.textPrimary,
              fontSize: isHighlighted ? 16 : 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildServiceOptionCard({
    required String value,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final isSelected = _serviceMethod == value;
    return GestureDetector(
      onTap: () {
        setState(() {
          _serviceMethod = value;
          if (value == 'HOME_PICKUP') {
            _selectedBranchId = _pickupEligibleBranches.firstOrNull?.id;
          }
        });
        if (value == 'HOME_PICKUP' && _pickupLatitude == null && !_isGettingLocation) {
          _fetchPickupLocation();
        }
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary.withValues(alpha: 0.08) : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppColors.primary : Colors.grey.shade300,
            width: isSelected ? 1.8 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: isSelected ? AppColors.primary : AppColors.textSecondary,
                ),
                const Spacer(),
                Icon(
                  isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                  size: 18,
                  color: isSelected ? AppColors.primary : Colors.grey.shade400,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isSelected ? AppColors.primaryDark : AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 11,
                color: isSelected ? AppColors.primary : AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabel(String text, {bool required = false}) {
    return AppInputStyles.formLabel(text, required: required);
  }

  InputDecoration _inputDecoration(String hint) {
    return AppInputStyles.inputDecoration(hintText: hint);
  }
}

class _ThousandsSeparatorFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) {
      return newValue;
    }

    final number = int.tryParse(newValue.text.replaceAll('.', ''));
    if (number == null) {
      return oldValue;
    }

    final formatted = number.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]}.',
    );

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
