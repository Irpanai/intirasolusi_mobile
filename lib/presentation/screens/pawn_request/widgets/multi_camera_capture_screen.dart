import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../../config/theme/app_colors.dart';

/// Layar kamera langsung untuk mengambil beberapa foto barang sekaligus (multi-foto).
class MultiCameraCaptureScreen extends StatefulWidget {
  final int maxPhotos;
  final int existingCount;

  const MultiCameraCaptureScreen({
    super.key,
    this.maxPhotos = 5,
    this.existingCount = 0,
  });

  @override
  State<MultiCameraCaptureScreen> createState() => _MultiCameraCaptureScreenState();
}

class _MultiCameraCaptureScreenState extends State<MultiCameraCaptureScreen> {
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isInitializing = true;
  bool _isCapturing = false;
  FlashMode _flashMode = FlashMode.off;
  String? _errorMessage;

  final List<XFile> _captured = [];
  final ImagePicker _fallbackPicker = ImagePicker();

  int get _remainingSlots => widget.maxPhotos - widget.existingCount - _captured.length;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    super.dispose();
  }

  Future<void> _initCamera() async {
    if (kIsWeb) {
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _errorMessage = 'Kamera multi-shot tersedia di perangkat mobile. Gunakan tombol kamera sistem di bawah.';
        });
      }
      return;
    }

    try {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        if (mounted) {
          setState(() {
            _isInitializing = false;
            _errorMessage = 'Izin kamera diperlukan untuk memfoto barang.';
          });
        }
        return;
      }

      _cameras = await availableCameras();
      if (_cameras == null || _cameras!.isEmpty) {
        if (mounted) {
          setState(() {
            _isInitializing = false;
            _errorMessage = 'Kamera tidak ditemukan pada perangkat ini.';
          });
        }
        return;
      }

      final backCamera = _cameras!.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => _cameras!.first,
      );

      final controller = CameraController(
        backCamera,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      await controller.setFlashMode(_flashMode);

      if (mounted) {
        setState(() {
          _cameraController = controller;
          _isInitializing = false;
        });
      } else {
        await controller.dispose();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _errorMessage = 'Gagal membuka kamera: $e';
        });
      }
    }
  }

  Future<void> _toggleFlash() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    final next = _flashMode == FlashMode.off ? FlashMode.torch : FlashMode.off;
    try {
      await controller.setFlashMode(next);
      if (mounted) setState(() => _flashMode = next);
    } catch (_) {}
  }

  Future<void> _captureShot() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized || _isCapturing) return;

    if (_remainingSlots <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Maksimal ${widget.maxPhotos} foto tercapai')),
      );
      return;
    }

    setState(() => _isCapturing = true);
    try {
      final file = await controller.takePicture();
      if (mounted) {
        setState(() {
          _captured.add(file);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengambil foto: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isCapturing = false);
    }
  }

  Future<void> _captureViaSystemCamera() async {
    if (_remainingSlots <= 0) return;
    final photo = await _fallbackPicker.pickImage(
      source: ImageSource.camera,
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 85,
    );
    if (photo != null && mounted) {
      setState(() => _captured.add(photo));
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalNow = widget.existingCount + _captured.length;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          'Foto Barang ($totalNow/${widget.maxPhotos})',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        actions: [
          if (_cameraController != null && _cameraController!.value.isInitialized)
            IconButton(
              onPressed: _toggleFlash,
              icon: Icon(
                _flashMode == FlashMode.torch ? Icons.flash_on : Icons.flash_off,
                color: _flashMode == FlashMode.torch ? Colors.amber : Colors.white,
              ),
              tooltip: 'Flash',
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _isInitializing
                ? const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  )
                : _cameraController != null && _cameraController!.value.isInitialized
                    ? Stack(
                        fit: StackFit.expand,
                        children: [
                          Center(child: CameraPreview(_cameraController!)),
                          Positioned(
                            top: 12,
                            left: 16,
                            right: 16,
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  _remainingSlots > 0
                                      ? 'Ambil beberapa foto langsung • Sisa $_remainingSlots slot'
                                      : 'Batas maksimal ${widget.maxPhotos} foto tercapai',
                                  style: const TextStyle(color: Colors.white, fontSize: 12),
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    : Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.camera_alt_outlined, color: Colors.white54, size: 52),
                              const SizedBox(height: 12),
                              Text(
                                _errorMessage ?? 'Kamera tidak tersedia',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white70, fontSize: 13),
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                onPressed: _remainingSlots > 0 ? _captureViaSystemCamera : null,
                                icon: const Icon(Icons.camera_alt),
                                label: const Text('Buka Kamera Sistem'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
          ),

          // Strip thumbnail hasil jepretan + tombol shutter & selesai
          Container(
            color: const Color(0xFF0F172A),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_captured.isNotEmpty) ...[
                    SizedBox(
                      height: 66,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _captured.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          return Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: kIsWeb
                                    ? Image.network(
                                        _captured[index].path,
                                        width: 66,
                                        height: 66,
                                        fit: BoxFit.cover,
                                      )
                                    : Image.file(
                                        File(_captured[index].path),
                                        width: 66,
                                        height: 66,
                                        fit: BoxFit.cover,
                                      ),
                              ),
                              Positioned(
                                top: 2,
                                right: 2,
                                child: GestureDetector(
                                  onTap: () => setState(() => _captured.removeAt(index)),
                                  child: Container(
                                    padding: const EdgeInsets.all(2),
                                    decoration: const BoxDecoration(
                                      color: Colors.black87,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.close, color: Colors.white, size: 13),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Batal', style: TextStyle(color: Colors.white70)),
                      ),
                      GestureDetector(
                        onTap: (_isCapturing || _remainingSlots <= 0)
                            ? null
                            : (_cameraController != null && _cameraController!.value.isInitialized
                                ? _captureShot
                                : _captureViaSystemCamera),
                        child: Container(
                          width: 66,
                          height: 66,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _remainingSlots > 0 ? Colors.white : Colors.white24,
                              width: 3,
                            ),
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _remainingSlots > 0
                                  ? (_isCapturing ? Colors.grey : Colors.white)
                                  : Colors.white24,
                            ),
                            child: _isCapturing
                                ? const Center(
                                    child: SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    ),
                                  )
                                : const Icon(Icons.camera_alt, color: Color(0xFF14532D), size: 28),
                          ),
                        ),
                      ),
                      ElevatedButton(
                        onPressed: _captured.isEmpty
                            ? null
                            : () => Navigator.pop(context, List<XFile>.from(_captured)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          disabledBackgroundColor: Colors.white12,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: Text('Selesai (${_captured.length})'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
