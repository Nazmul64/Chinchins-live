import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/services/signaling_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../messages/screens/call_history_screen.dart';
import '../models/random_discovery_user.dart';
import '../services/random_discovery_api_service.dart';
import 'random_user_profile_screen.dart';

class AvailableUsersDiscoveryScreen extends StatefulWidget {
  const AvailableUsersDiscoveryScreen({super.key});

  @override
  State<AvailableUsersDiscoveryScreen> createState() => _AvailableUsersDiscoveryScreenState();
}

class _AvailableUsersDiscoveryScreenState extends State<AvailableUsersDiscoveryScreen>
    with SingleTickerProviderStateMixin {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  late AnimationController _shimmerController;

  List<RandomDiscoveryUser> _users = [];
  List<String> _availableCountries = [];
  RandomDiscoveryConfig _config = const RandomDiscoveryConfig();

  bool _isInitialLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  int _currentPage = 1;
  int _seed = 0;
  int _onlineCount = 0;
  String? _errorMessage;

  // Filters
  String _selectedFilter = 'all'; // all, online, available
  String _selectedCountry = 'All';
  String _selectedGender = 'all'; // all, female, male
  bool _isSearchOpen = false;
  String _searchQuery = '';
  Timer? _searchDebounce;

  // My own availability (available / dnd)
  String _myAvailability = 'available';
  bool _isUpdatingAvailability = false;

  // Real-time availability updates
  StreamSubscription<Map<String, dynamic>>? _availabilitySub;
  bool _hasNewOnlineUsersBanner = false;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _scrollController.addListener(_onScroll);
    _loadMyAvailability();
    _loadUsers(refresh: true);
    _subscribeRealtimeAvailability();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    _shimmerController.dispose();
    _searchDebounce?.cancel();
    _availabilitySub?.cancel();
    super.dispose();
  }

  void _subscribeRealtimeAvailability() {
    _availabilitySub?.cancel();
    _availabilitySub = SignalingService().onUserAvailabilityChanged.listen((event) {
      if (!mounted) return;
      final dynamic rawUid = event['user_id'] ?? event['user']?['id'];
      final int? uid = rawUid is int ? rawUid : int.tryParse('${rawUid ?? ''}');
      if (uid == null) return;

      final String evName = (event['event'] ?? '').toString().toLowerCase();
      final String availability = (event['availability'] ?? '').toString().toLowerCase();
      final bool isOnline = event['is_online'] == true;

      final idx = _users.indexWhere((u) => u.id == uid);
      if (evName == 'user.offline' || evName == 'user.busy' || availability == 'offline' || availability == 'busy' || availability == 'dnd') {
        if (idx != -1) {
          setState(() {
            _users.removeAt(idx);
            if (_onlineCount > 0) _onlineCount--;
          });
        }
      } else if (evName == 'user.online' || evName == 'user.available' || (isOnline && availability == 'available')) {
        if (idx == -1) {
          setState(() {
            _hasNewOnlineUsersBanner = true;
            _onlineCount++;
          });
        } else {
          setState(() {
            _users[idx] = _users[idx].copyWith(isOnline: true, availability: 'available');
          });
        }
      }
    });
  }

  Future<void> _loadMyAvailability() async {
    final status = await RandomDiscoveryApiService.getMyAvailability();
    if (mounted) {
      setState(() => _myAvailability = status);
    }
  }

  Future<void> _toggleMyAvailability() async {
    if (_isUpdatingAvailability) return;
    final nextStatus = _myAvailability == 'dnd' ? 'available' : 'dnd';
    setState(() => _isUpdatingAvailability = true);
    final ok = await RandomDiscoveryApiService.updateMyAvailability(nextStatus, isOnline: true);
    if (mounted) {
      setState(() {
        _isUpdatingAvailability = false;
        if (ok) _myAvailability = nextStatus;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            nextStatus == 'dnd'
                ? 'Do Not Disturb enabled — you will not receive call requests'
                : 'You are now Available for calls',
          ),
          backgroundColor: nextStatus == 'dnd' ? Colors.orange.shade800 : const Color(0xFF00C853),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 280) {
      if (!_isLoadingMore && !_isInitialLoading && _hasMore) {
        _loadUsers(loadMore: true);
      }
    }
  }

  Future<void> _loadUsers({bool refresh = false, bool loadMore = false}) async {
    if (loadMore) {
      if (_isLoadingMore || !_hasMore) return;
      setState(() => _isLoadingMore = true);
    } else if (refresh) {
      setState(() {
        _isInitialLoading = _users.isEmpty;
        _errorMessage = null;
        _hasNewOnlineUsersBanner = false;
      });
    }

    final nextPage = loadMore ? _currentPage + 1 : 1;
    final result = await RandomDiscoveryApiService.fetchAvailableUsers(
      page: nextPage,
      seed: loadMore ? _seed : null,
      filter: _selectedFilter,
      country: _selectedCountry != 'All' ? _selectedCountry : null,
      gender: _selectedGender != 'all' ? _selectedGender : null,
      search: _searchQuery,
      refresh: refresh && !loadMore,
    );

    if (!mounted) return;

    setState(() {
      _isInitialLoading = false;
      _isLoadingMore = false;
      _config = result.config;
      _onlineCount = result.onlineCount;
      _currentPage = result.currentPage;
      _hasMore = result.hasMore;
      if (result.seed > 0) _seed = result.seed;
      if (result.availableCountries.isNotEmpty) {
        _availableCountries = result.availableCountries;
      }
      _errorMessage = result.errorMessage;

      if (loadMore) {
        final existingIds = _users.map((u) => u.id).toSet();
        for (final u in result.users) {
          if (!existingIds.contains(u.id)) {
            _users.add(u);
          }
        }
      } else {
        _users = List<RandomDiscoveryUser>.from(result.users);
      }
    });
  }

  void _openProfile(RandomDiscoveryUser user) async {
    // STRICT USER-CONTROLLED FLOW: Never start a video call directly!
    // Always open the User Profile Details Page first.
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => RandomUserProfileScreen(user: user),
      ),
    );
    if (result == 'unavailable' || result == 'blocked') {
      _loadUsers(refresh: true);
    }
  }

  void _showFilterSheet() {
    String tempCountry = _selectedCountry;
    String tempGender = _selectedGender;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.cardDarkElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final countries = ['All', ..._availableCountries];
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Discovery Filters',
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        TextButton(
                          onPressed: () {
                            setModalState(() {
                              tempCountry = 'All';
                              tempGender = 'all';
                            });
                          },
                          child: const Text('Reset', style: TextStyle(color: AppColors.neonPink)),
                        ),
                      ],
                    ),
                    if (_config.genderFilterEnabled) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Gender',
                        style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (final g in [
                            {'key': 'all', 'label': 'All'},
                            {'key': 'female', 'label': 'Female'},
                            {'key': 'male', 'label': 'Male'},
                          ])
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Center(child: Text(g['label']!)),
                                  selected: tempGender == g['key'],
                                  selectedColor: AppColors.neonPink,
                                  backgroundColor: const Color(0xFF1E1A30),
                                  labelStyle: TextStyle(
                                    color: tempGender == g['key'] ? Colors.white : Colors.white70,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  onSelected: (_) => setModalState(() => tempGender = g['key']!),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (_config.countryFilterEnabled) ...[
                      const SizedBox(height: 16),
                      const Text(
                        'Country',
                        style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 44,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: countries.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (_, i) {
                            final c = countries[i];
                            final selected = tempCountry == c;
                            return ChoiceChip(
                              label: Text(c),
                              selected: selected,
                              selectedColor: AppColors.neonPurple,
                              backgroundColor: const Color(0xFF1E1A30),
                              labelStyle: TextStyle(
                                color: selected ? Colors.white : Colors.white70,
                                fontWeight: FontWeight.w600,
                              ),
                              onSelected: (_) => setModalState(() => tempCountry = c),
                            );
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.neonPink,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          setState(() {
                            _selectedCountry = tempCountry;
                            _selectedGender = tempGender;
                          });
                          _loadUsers(refresh: true);
                        },
                        child: const Text('Apply Filters', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0C0A18),
      body: SafeArea(
        child: Column(
          children: [
            _buildTopHeader(),
            if (_isSearchOpen) _buildSearchBar(),
            _buildFilterChipsRow(),
            if (_hasNewOnlineUsersBanner) _buildNewUsersBanner(),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildTopHeader() {
    final isDnd = _myAvailability == 'dnd';
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
      decoration: const BoxDecoration(
        color: Color(0xFF120F24),
        border: Border(bottom: BorderSide(color: Colors.white10, width: 0.8)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Random Match',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.onlineGreen,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '$_onlineCount Online & Available',
                      style: const TextStyle(
                        color: AppColors.onlineGreen,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Availability / DND quick toggle
          GestureDetector(
            onTap: _toggleMyAvailability,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: isDnd
                    ? Colors.orange.withValues(alpha: 0.18)
                    : AppColors.onlineGreen.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDnd ? Colors.orangeAccent : AppColors.onlineGreen,
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isDnd ? Icons.do_not_disturb_on_rounded : Icons.check_circle_rounded,
                    color: isDnd ? Colors.orangeAccent : AppColors.onlineGreen,
                    size: 13,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    isDnd ? 'DND' : 'Available',
                    style: TextStyle(
                      color: isDnd ? Colors.orangeAccent : AppColors.onlineGreen,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'Search users',
            icon: Icon(
              _isSearchOpen ? Icons.close_rounded : Icons.search_rounded,
              color: Colors.white,
              size: 22,
            ),
            onPressed: () {
              setState(() {
                _isSearchOpen = !_isSearchOpen;
                if (!_isSearchOpen && _searchQuery.isNotEmpty) {
                  _searchController.clear();
                  _searchQuery = '';
                  _loadUsers(refresh: true);
                }
              });
            },
          ),
          IconButton(
            tooltip: 'Filter',
            icon: Icon(
              Icons.tune_rounded,
              color: (_selectedCountry != 'All' || _selectedGender != 'all')
                  ? AppColors.neonPink
                  : Colors.white,
              size: 22,
            ),
            onPressed: _showFilterSheet,
          ),
          IconButton(
            tooltip: 'Call History',
            icon: const Icon(Icons.history_rounded, color: Colors.white70, size: 22),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CallHistoryScreen()),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      child: TextField(
        controller: _searchController,
        style: const TextStyle(color: Colors.white, fontSize: 14),
        decoration: InputDecoration(
          hintText: 'Search by name, country, or ID...',
          hintStyle: const TextStyle(color: Colors.white38),
          prefixIcon: const Icon(Icons.search_rounded, color: AppColors.neonPink, size: 20),
          filled: true,
          fillColor: const Color(0xFF1A162D),
          contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
        onChanged: (val) {
          _searchDebounce?.cancel();
          _searchDebounce = Timer(const Duration(milliseconds: 400), () {
            if (mounted) {
              setState(() => _searchQuery = val.trim());
              _loadUsers(refresh: true);
            }
          });
        },
      ),
    );
  }

  Widget _buildFilterChipsRow() {
    final chips = <Map<String, String>>[
      {'key': 'all', 'label': 'All'},
      {'key': 'online', 'label': 'Online'},
      {'key': 'available', 'label': 'Available'},
    ];

    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        children: [
          for (final chip in chips)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () {
                  if (_selectedFilter != chip['key']) {
                    setState(() => _selectedFilter = chip['key']!);
                    _loadUsers(refresh: true);
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    gradient: _selectedFilter == chip['key'] ? AppColors.primaryGradient : null,
                    color: _selectedFilter == chip['key'] ? null : const Color(0xFF1A162D),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _selectedFilter == chip['key']
                          ? Colors.transparent
                          : Colors.white12,
                    ),
                  ),
                  child: Text(
                    chip['label']!,
                    style: TextStyle(
                      color: _selectedFilter == chip['key'] ? Colors.white : Colors.white70,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          if (_config.countryFilterEnabled)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: _showFilterSheet,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _selectedCountry != 'All'
                        ? AppColors.neonPurple.withValues(alpha: 0.28)
                        : const Color(0xFF1A162D),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _selectedCountry != 'All' ? AppColors.neonPurple : Colors.white12,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.public_rounded, color: Colors.white70, size: 14),
                      const SizedBox(width: 5),
                      Text(
                        _selectedCountry == 'All' ? 'Country' : _selectedCountry,
                        style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (_config.genderFilterEnabled)
            GestureDetector(
              onTap: _showFilterSheet,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _selectedGender != 'all'
                      ? AppColors.neonPink.withValues(alpha: 0.25)
                      : const Color(0xFF1A162D),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _selectedGender != 'all' ? AppColors.neonPink : Colors.white12,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.wc_rounded, color: Colors.white70, size: 14),
                    const SizedBox(width: 5),
                    Text(
                      _selectedGender == 'all'
                          ? 'Gender'
                          : _selectedGender[0].toUpperCase() + _selectedGender.substring(1),
                      style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildNewUsersBanner() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
      child: GestureDetector(
        onTap: () => _loadUsers(refresh: true),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.refresh_rounded, color: Colors.white, size: 16),
              SizedBox(width: 6),
              Text(
                'New available users came online! Tap to refresh',
                style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isInitialLoading) {
      return _buildShimmerGrid();
    }

    if (_errorMessage != null && _users.isEmpty) {
      return RefreshIndicator(
        color: AppColors.neonPink,
        backgroundColor: AppColors.cardDark,
        onRefresh: () => _loadUsers(refresh: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: MediaQuery.of(context).size.height * 0.2),
            const Icon(Icons.wifi_off_rounded, color: Colors.white38, size: 54),
            const SizedBox(height: 12),
            Center(
              child: Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 14),
              ),
            ),
            const SizedBox(height: 16),
            Center(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.neonPink,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => _loadUsers(refresh: true),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ),
          ],
        ),
      );
    }

    if (_users.isEmpty) {
      return RefreshIndicator(
        color: AppColors.neonPink,
        backgroundColor: AppColors.cardDark,
        onRefresh: () => _loadUsers(refresh: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: MediaQuery.of(context).size.height * 0.18),
            const Icon(Icons.people_outline_rounded, color: Colors.white38, size: 64),
            const SizedBox(height: 14),
            const Center(
              child: Text(
                'No Available Users Right Now',
                style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 6),
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  'Pull down to shuffle and discover newly available users online.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54, fontSize: 13),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Center(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.neonPink,
                  side: const BorderSide(color: AppColors.neonPink),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => _loadUsers(refresh: true),
                icon: const Icon(Icons.shuffle_rounded, size: 18),
                label: const Text('Refresh Random List'),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.neonPink,
      backgroundColor: AppColors.cardDark,
      onRefresh: () => _loadUsers(refresh: true),
      child: GridView.builder(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
        itemCount: _users.length + (_isLoadingMore ? 2 : 0),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 0.72,
          crossAxisSpacing: 11,
          mainAxisSpacing: 11,
        ),
        itemBuilder: (context, index) {
          if (index >= _users.length) {
            return _buildShimmerCard();
          }
          return _buildProfileCard(_users[index]);
        },
      ),
    );
  }

  Widget _buildProfileCard(RandomDiscoveryUser user) {
    return GestureDetector(
      onTap: () => _openProfile(user),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF19152B),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08), width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 12,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Profile Picture
              CachedImageLoader(
                imageUrl: user.avatarUrl,
                fit: BoxFit.cover,
              ),

              // Bottom Gradient Overlay
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0x55000000),
                      Colors.transparent,
                      Color(0x880C0A18),
                      Color(0xEE0C0A18),
                    ],
                    stops: [0.0, 0.35, 0.68, 1.0],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),

              // Top Status Badges: Online Green Dot + Available / Live Status
              Positioned(
                top: 10,
                left: 10,
                right: 10,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.onlineGreen.withValues(alpha: 0.6),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: AppColors.onlineGreen,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            user.availabilityLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (user.isLive)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFF2D55), Color(0xFFFF6B00)],
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'LIVE',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Bottom Info + View Profile Option
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            user.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (user.age != null) ...[
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: (user.gender == 'male'
                                      ? const Color(0xFF2979FF)
                                      : AppColors.neonPink)
                                  .withValues(alpha: 0.9),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${user.age}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(user.countryFlag, style: const TextStyle(fontSize: 12)),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            user.country,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white24, width: 0.8),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.person_outline_rounded, color: Colors.white, size: 14),
                          SizedBox(width: 4),
                          Text(
                            'View Profile',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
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

  Widget _buildShimmerGrid() {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      itemCount: 6,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.72,
        crossAxisSpacing: 11,
        mainAxisSpacing: 11,
      ),
      itemBuilder: (_, __) => _buildShimmerCard(),
    );
  }

  Widget _buildShimmerCard() {
    return AnimatedBuilder(
      animation: _shimmerController,
      builder: (_, __) {
        final alpha = 0.08 + (_shimmerController.value * 0.12);
        return Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: alpha),
            borderRadius: BorderRadius.circular(20),
          ),
        );
      },
    );
  }
}
