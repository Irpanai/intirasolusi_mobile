import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../../../config/theme/app_colors.dart';
import '../../../core/widgets/loading_widget.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../data/models/branch_model.dart';
import '../../../data/repositories/branch_repository.dart';

class BranchListScreen extends StatefulWidget {
  const BranchListScreen({super.key});

  @override
  State<BranchListScreen> createState() => _BranchListScreenState();
}

class _BranchListScreenState extends State<BranchListScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  final BranchRepository _branchRepository = BranchRepository();
  
  late TabController _tabController;
  
  List<BranchModel> _allBranches = [];
  List<BranchModel> _nearbyBranches = [];
  List<BranchModel> _filteredBranches = [];
  String _selectedTypeFilter = 'ALL'; // ALL | HEAD_OFFICE | BRANCH
  
  bool _isLoading = true;
  bool _isLoadingNearby = false;
  String? _error;
  String? _nearbyError;
  
  Position? _currentPosition;
  bool _locationPermissionDenied = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabChanged);
    _loadBranches();
    _checkLocationAndLoadNearby();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (_tabController.index == 1 && _nearbyBranches.isEmpty && !_isLoadingNearby) {
      _checkLocationAndLoadNearby();
    }
    setState(() {
      _applySearch(_searchController.text);
    });
  }

  Future<void> _loadBranches() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final branches = await _branchRepository.getBranches();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _allBranches = branches;
        _applySearch(_searchController.text);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _checkLocationAndLoadNearby() async {
    if (!mounted) return;
    setState(() {
      _isLoadingNearby = true;
      _nearbyError = null;
      _locationPermissionDenied = false;
    });

    try {
      // Check if location services are enabled
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        setState(() {
          _isLoadingNearby = false;
          _nearbyError = 'Layanan lokasi tidak aktif. Aktifkan GPS untuk melihat cabang terdekat.';
        });
        return;
      }

      // Check permission
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (!mounted) return;
          setState(() {
            _isLoadingNearby = false;
            _locationPermissionDenied = true;
            _nearbyError = 'Izin lokasi ditolak. Izinkan akses lokasi untuk melihat cabang terdekat.';
          });
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() {
          _isLoadingNearby = false;
          _locationPermissionDenied = true;
          _nearbyError = 'Izin lokasi ditolak permanen. Buka pengaturan untuk mengizinkan akses lokasi.';
        });
        return;
      }

      // Get current position
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );

      _currentPosition = position;
      await _loadNearbyBranches();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingNearby = false;
        _nearbyError = 'Gagal mendapatkan lokasi: $e';
      });
    }
  }

  Future<void> _loadNearbyBranches() async {
    if (_currentPosition == null) return;

    if (!mounted) return;
    setState(() {
      _isLoadingNearby = true;
      _nearbyError = null;
    });

    try {
      final branches = await _branchRepository.getNearbyBranches(
        latitude: _currentPosition!.latitude,
        longitude: _currentPosition!.longitude,
        radius: 50, // 50 km radius
      );
      if (!mounted) return;
      setState(() {
        _isLoadingNearby = false;
        _nearbyBranches = branches;
        _applySearch(_searchController.text);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingNearby = false;
        _nearbyError = e.toString();
      });
    }
  }

  void _onSearch(String query) {
    _applySearch(query);
  }

  void _applySearch(String query) {
    final sourceList = _tabController.index == 0 ? _allBranches : _nearbyBranches;

    setState(() {
      _filteredBranches = sourceList.where((branch) {
        if (_selectedTypeFilter == 'HEAD_OFFICE' && !branch.isHeadOffice) {
          return false;
        }
        if (_selectedTypeFilter == 'BRANCH' && branch.isHeadOffice) {
          return false;
        }
        if (query.isEmpty) return true;
        final searchStr =
            '${branch.name} ${branch.address ?? ''} ${branch.code} ${branch.city ?? ''} ${branch.parentBranch?.name ?? ''}'
                .toLowerCase();
        return searchStr.contains(query.toLowerCase());
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          // Header with Search and Tabs
          _buildHeader(),

          // Filter Cabang & Kantor Induk
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                _buildTypeChip('ALL', 'Semua'),
                const SizedBox(width: 8),
                _buildTypeChip('HEAD_OFFICE', 'Kantor Induk'),
                const SizedBox(width: 8),
                _buildTypeChip('BRANCH', 'Cabang'),
              ],
            ),
          ),

          // Content with TabBarView
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // All Branches Tab
                _buildAllBranchesTab(),
                // Nearby Branches Tab
                _buildNearbyBranchesTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAllBranchesTab() {
    if (_isLoading) {
      return const LoadingWidget(message: 'Memuat cabang...');
    }
    if (_error != null) {
      return _buildErrorState(_error!, _loadBranches);
    }
    if (_filteredBranches.isEmpty) {
      return const EmptyState(
        icon: Icons.location_off,
        title: 'Tidak Ada Cabang',
        subtitle: 'Cabang tidak ditemukan.',
      );
    }
    return RefreshIndicator(
      onRefresh: _loadBranches,
      child: _buildBranchList(),
    );
  }

  Widget _buildNearbyBranchesTab() {
    if (_isLoadingNearby) {
      return const LoadingWidget(message: 'Mencari cabang terdekat...');
    }
    if (_nearbyError != null) {
      return _buildLocationErrorState();
    }
    if (_filteredBranches.isEmpty) {
      return const EmptyState(
        icon: Icons.location_off,
        title: 'Tidak Ada Cabang Terdekat',
        subtitle: 'Tidak ditemukan cabang dalam radius 50 km.',
      );
    }
    return RefreshIndicator(
      onRefresh: _loadNearbyBranches,
      child: _buildBranchList(showDistance: true),
    );
  }

  Widget _buildErrorState(String error, VoidCallback onRetry) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 48, color: AppColors.error),
            const SizedBox(height: 16),
            Text(
              error,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onRetry,
              child: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocationErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _locationPermissionDenied ? Icons.location_disabled : Icons.location_off,
              size: 48,
              color: AppColors.warning,
            ),
            const SizedBox(height: 16),
            Text(
              _nearbyError!,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            if (_locationPermissionDenied)
              ElevatedButton(
                onPressed: () => Geolocator.openAppSettings(),
                child: const Text('Buka Pengaturan'),
              )
            else
              ElevatedButton(
                onPressed: _checkLocationAndLoadNearby,
                child: const Text('Coba Lagi'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Back button and title
                  Row(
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
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Lokasi Cabang',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Temukan kantor layanan Intira terdekat',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Search Bar
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: TextField(
                      controller: _searchController,
                      onChanged: _onSearch,
                      cursorColor: AppColors.primary,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Cari nama kota, jalan, atau cabang...',
                        hintStyle: TextStyle(
                          color: Colors.grey.shade400,
                          fontSize: 13,
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: Colors.grey.shade500,
                          size: 20,
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Tab Bar
            TabBar(
              controller: _tabController,
              indicatorColor: const Color(0xFF4ADE80),
              indicatorWeight: 3,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white.withValues(alpha: 0.65),
              labelStyle: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
              tabs: const [
                Tab(
                  icon: Icon(Icons.storefront_outlined, size: 18),
                  text: 'Semua Cabang',
                ),
                Tab(
                  icon: Icon(Icons.near_me_outlined, size: 18),
                  text: 'Cabang Terdekat',
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  Widget _buildBranchList({bool showDistance = false}) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _filteredBranches.length,
      itemBuilder: (context, index) {
        final branch = _filteredBranches[index];
        return _buildBranchCard(branch, showDistance: showDistance);
      },
    );
  }

  Widget _buildTypeChip(String value, String label) {
    final selected = _selectedTypeFilter == value;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: selected ? Colors.white : AppColors.textSecondary,
        ),
      ),
      selected: selected,
      selectedColor: AppColors.primary,
      backgroundColor: Colors.white,
      side: BorderSide(color: selected ? AppColors.primary : Colors.grey.shade300),
      onSelected: (_) {
        _selectedTypeFilter = value;
        _applySearch(_searchController.text);
      },
    );
  }

  Widget _buildBranchCard(BranchModel branch, {bool showDistance = false}) {
    return GestureDetector(
      onTap: () => Navigator.pushNamed(context, '/branches/${branch.code}'),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Title and Status
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                branch.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: branch.isHeadOffice
                                    ? const Color(0xFFEDE9FE)
                                    : const Color(0xFFE0F2FE),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                branch.displayTypeLabel,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: branch.isHeadOffice
                                      ? const Color(0xFF6D28D9)
                                      : const Color(0xFF0369A1),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          branch.parentBranch != null
                              ? '${branch.code} • Induk: ${branch.parentBranch!.name}'
                              : branch.code,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: branch.isActive
                          ? AppColors.success.withValues(alpha: 0.1)
                          : AppColors.error.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      branch.isActive ? 'Buka' : 'Tutup',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: branch.isActive ? AppColors.success : AppColors.error,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Address
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    size: 16,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      branch.address ?? '-',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Phone and Detail button
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.phone_outlined,
                        size: 14,
                        color: AppColors.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        branch.phone ?? '-',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      // Show distance if available
                      if (showDistance && branch.distance != null) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.info.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.near_me,
                                size: 12,
                                color: AppColors.info,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                branch.distanceText,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.info,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        'Detail',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.primary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_right,
                        size: 16,
                        color: AppColors.primary,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
