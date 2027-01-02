import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../../core/widgets/avatar_with_frame.dart';
import '../../../core/models/model_profile.dart';
import '../../../core/services/profile_api_service.dart';
import '../../../core/services/local_image_cache.dart';
import '../../../core/services/customer_profile_icon_service.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/services/app_update_service.dart';
import '../../auth/services/auth_api_service.dart';
import '../../auth/widgets/logout_confirmation_dialog.dart';
import '../../profile/screens/host_profile_screen.dart';
import '../../profile/screens/edit_profile_media_screen.dart';
import '../../profile/screens/level_progression_screen.dart';
import '../../profile/screens/user_likes_list_screen.dart';
import '../../wallet/screens/wallet_screen.dart';
import '../../wallet/screens/withdraw_screen.dart';
import '../../wallet/screens/monthly_card_screen.dart';
import '../../wallet/screens/svip_privilege_screen.dart';
import '../../wallet/services/wallet_api_service.dart';
import '../../wallet/services/vip_cards_api_service.dart';
import '../../party/screens/create_room_screen.dart';
import '../../../core/models/gift_item.dart';
import '../../../core/services/gifts_api_service.dart';
import '../../profile/screens/gifts_received_screen.dart';
import '../../profile/widgets/gifts_received_card.dart';
import '../../profile/widgets/my_gallery_card.dart';
import '../../kyc/screens/kyc_verification_screen.dart';
import '../../kyc/services/kyc_api_service.dart';
import '../../bag/screens/my_bag_screen.dart';
import '../../support/screens/admin_live_support_screen.dart';
import 'settings_screen.dart';
import 'feedback_screen.dart';
import '../../../core/widgets/safety_report_sheet.dart';

class MeScreen extends StatefulWidget {
  const MeScreen({super.key});

  @override
  State<MeScreen> createState() => _MeScreenState();
}

class _MeScreenState extends State<MeScreen> {
  int _myGems = 0;
  int _beans = 0;
  int get _iLikeCount => _myProfile?.iLikeCount ?? 0;
  int get _likeMeCount => _myProfile?.likeMeCount ?? 0;

  ModelProfile? _myProfile;
  UserGiftsData? _receivedGifts;
  final ImagePicker _picker = ImagePicker();
  bool _isUploading = false;
  String _kycStatus = 'unverified';
  String? _spendLessBannerBgUrl;
  Map<String, String?> _profileBgs = {};
  int? _liveLevelNumber;
  int _liveSvipLevel = 0;
  String? _liveSvipName;
  String? _liveSvipFrameUrl;
  Timer? _liveBalanceTimer;
  StreamSubscription<LiveSyncEvent>? _liveSyncSub;

  void _applyLiveUserSvip(Map<String, dynamic>? u) {
    if (u == null) return;
    final svipLvl = int.tryParse('${u['svip_level'] ?? 0}') ?? 0;
    final svipName = u['svip_level_name']?.toString();
    final svipFrame = u['svip_frame_url']?.toString();
    _liveSvipLevel = svipLvl;
    _liveSvipName = (svipName != null && svipName.isNotEmpty) ? svipName : (svipLvl > 0 ? 'SVIP$svipLvl' : null);
    _liveSvipFrameUrl = (svipFrame != null && svipFrame.isNotEmpty) ? svipFrame : null;
  }

  @override
  void initState() {
    super.initState();
    LocalImageCache.init();
    _applyLiveUserSvip(LiveSyncService.instance.latestUser);
    LiveSyncService.instance.pollNow();
    _loadUserProfile();
    _loadKycStatus();
    _loadSpendLessBannerBg();
    _startLiveBalanceSync();
    _liveSyncSub = LiveSyncService.instance.stream.listen((event) {
      if (!mounted) return;
      if (event.hasAny(['profile_ui', 'vip_cards'])) {
        _loadSpendLessBannerBg(forceRefresh: true);
        CustomerProfileIconService.syncIconsBackground().then((_) {
          if (mounted) setState(() {});
        });
      }
      if (event.hasAny(['gifts', 'badges', 'svip', 'wallet'])) {
        _loadUserProfile();
        _loadKycStatus();
      }
      if (event.userChanged && event.user != null) {
        final u = event.user!;
        final c = int.tryParse('${u['coins'] ?? _myGems}') ?? _myGems;
        final bn = int.tryParse('${u['beans'] ?? _beans}') ?? _beans;
        final lvlNum = int.tryParse('${u['level_number'] ?? ''}');
        final kyc = (u['is_verified'] == true || u['kyc_status'] == 'approved' || u['kyc_status'] == 'verified')
            ? 'verified'
            : (u['kyc_status']?.toString() ?? _kycStatus);
        if (mounted) {
          setState(() {
            _myGems = c;
            _beans = bn;
            if (lvlNum != null) _liveLevelNumber = lvlNum;
            if (kyc.isNotEmpty) _kycStatus = kyc;
            _applyLiveUserSvip(u);
          });
        }
        _loadUserProfile();
      }
    });
    CustomerProfileIconService.syncIconsBackground().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _liveSyncSub?.cancel();
    _liveBalanceTimer?.cancel();
    super.dispose();
  }

  void _startLiveBalanceSync() {
    _liveBalanceTimer?.cancel();
    // LiveSyncService already pushes live coins/beans/level every 2.5s; keep this as a lightweight 15s fallback.
    _liveBalanceTimer = Timer.periodic(const Duration(seconds: 15), (_) async {
      if (!mounted) return;
      try {
        final b = await WalletApiService.getWalletBalance(forceRefresh: true);
        if (!mounted || b == null) return;
        final isLocked = b['is_locked'] == true || b['is_locked'] == 1;
        if (isLocked) {
          _liveBalanceTimer?.cancel();
          await AuthApiService.logout();
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Your account has been blocked by Admin.'),
              backgroundColor: Colors.redAccent,
            ),
          );
          Navigator.of(context).popUntil((route) => route.isFirst);
          return;
        }
        final c = int.tryParse('${b['coins'] ?? b['balance'] ?? b['gems'] ?? _myGems}') ?? _myGems;
        final bn = int.tryParse('${b['beans'] ?? b['earnings'] ?? _beans}') ?? _beans;
        final lvlNum = int.tryParse('${b['level_number'] ?? ''}');
        if (c != _myGems || bn != _beans || (lvlNum != null && lvlNum != _liveLevelNumber)) {
          setState(() {
            _myGems = c;
            _beans = bn;
            if (lvlNum != null) _liveLevelNumber = lvlNum;
          });
        }
      } catch (_) {}
    });
  }

  Future<void> _loadSpendLessBannerBg({bool forceRefresh = false}) async {
    try {
      final data = await VipCardsApiService.getVipCards(forceRefresh: forceRefresh);
      final banner = data['banner'];
      final rawBgs = data['profile_backgrounds'];
      if (!mounted) return;
      setState(() {
        if (rawBgs is Map) {
          _profileBgs = rawBgs.map((k, v) => MapEntry(k.toString(), v?.toString()));
        }
        _spendLessBannerBgUrl = _profileBgs['spend_less_banner_bg'] ??
            (banner is Map ? banner['bg_image_url']?.toString() : null);
      });
    } catch (_) {}
  }

  Widget _bgCardLayer(String? bgUrl, Widget child, {double scrimAlpha = 0.44}) {
    if (bgUrl == null || bgUrl.isEmpty) return child;
    return Stack(
      children: [
        Positioned.fill(
          child: CachedImageLoader(
            imageUrl: bgUrl,
            width: double.infinity,
            height: double.infinity,
            fit: BoxFit.cover,
          ),
        ),
        Positioned.fill(
          child: Container(
            color: Colors.black.withValues(alpha: scrimAlpha),
          ),
        ),
        child,
      ],
    );
  }

  Future<void> _loadKycStatus() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _kycStatus = prefs.getString('kyc_verification_status') ?? 'unverified';
      });
    }
    // Asynchronously refresh status from server
    try {
      final statusResult = await KycApiService.getKycStatus();
      if (statusResult != null && mounted) {
        setState(() {
          _kycStatus = (statusResult['kyc_status'] ?? _kycStatus).toString().toLowerCase();
        });
      }
    } catch (_) {}
  }

  Future<void> _openKycScreen() async {
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (context) => const KycVerificationScreen()),
    );
    if (updated == true || mounted) {
      _loadKycStatus();
    }
  }

  Future<void> _loadUserProfile() async {
    _loadSpendLessBannerBg();
    // 1. Try local saved user first for 0.00ms instant rendering
    final savedUser = await AuthApiService.getSavedUser();
    if (savedUser != null && mounted) {
      final parsedProfile = ModelProfile.fromJson(savedUser);
      setState(() {
        _myProfile = parsedProfile;
        _myGems = parsedProfile.coins;
        _beans = parsedProfile.beans;
      });
    }

    // 2. Fetch fresh profile & wallet balance in parallel in background
    try {
      final results = await Future.wait([
        ProfileApiService.getMyProfile().catchError((_) => null),
        WalletApiService.getWalletBalance().catchError((_) => null),
      ]);

      final remoteProfile = results[0] as ModelProfile?;
      final walletData = results[1] as Map<String, dynamic>?;

      if (mounted) {
        setState(() {
          if (remoteProfile != null) {
            _myProfile = remoteProfile;
            _myGems = remoteProfile.coins;
            _beans = remoteProfile.beans;
          }
          if (walletData != null) {
            _myGems = walletData['coins'] ?? _myGems;
            _beans = walletData['beans'] ?? _beans;
          }
        });
      }
    } catch (_) {}
  }

  void _openWalletScreen({int initialTabIndex = 0}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => WalletScreen(initialTabIndex: initialTabIndex),
      ),
    ).then((_) {
      _loadUserProfile();
    });
  }

  void _openRechargeSheet() {
    _openWalletScreen(initialTabIndex: 0);
  }

  void _openWithdrawScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => WithdrawScreen(
          onWithdrawSuccess: () {
            _loadUserProfile();
          },
        ),
      ),
    ).then((_) {
      _loadUserProfile();
    });
  }

  void _openMonthlyCardScreen([int initialCardIndex = 0]) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MonthlyCardScreen(initialCardIndex: initialCardIndex),
      ),
    ).then((_) {
      _loadUserProfile();
    });
  }

  void _openSvipScreen([int initialLevel = 1]) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SvipPrivilegeScreen(initialLevelIndex: initialLevel),
      ),
    ).then((_) {
      _loadUserProfile();
    });
  }

  void _openMyHostProfile() {
    final profile = _myProfile ??
        ModelProfile(
          id: '',
          name: 'Chinchins User',
          age: 20,
          location: 'Bangladesh',
          intro: 'Welcome to Chinchins Live! ✨',
          languages: const ['English', 'Bengali'],
          avatarUrl: '',
          galleryUrls: const [],
          charmLevel: 1,
          level: 1,
          topFan: 'No Top Fan yet',
          pricePerMin: 100,
        );

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => HostProfileScreen(model: profile),
      ),
    );
  }

  Future<void> _openEditProfileMediaScreen() async {
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => EditProfileMediaScreen(
          isInitialSetup: false,
          initialProfile: _myProfile,
        ),
      ),
    );
    if (updated == true || mounted) {
      _loadUserProfile();
    }
  }

  // --- Profile Avatar & Photo Upload Handlers ---

  Future<void> _pickAndUploadAvatar() async {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                'Change Profile Photo (Avatar)',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            const Divider(color: AppColors.cardBorder, height: 1),
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded, color: AppColors.neonPink),
              title: const Text('Take Photo from Camera', style: TextStyle(color: Colors.white)),
              onTap: () async {
                Navigator.pop(ctx);
                final picked = await _picker.pickImage(
                  source: ImageSource.camera,
                  maxWidth: 1080,
                  maxHeight: 1080,
                  imageQuality: 85,
                );
                if (picked != null) _uploadAvatarFile(picked.path);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded, color: AppColors.neonPurple),
              title: const Text('Choose from Gallery', style: TextStyle(color: Colors.white)),
              onTap: () async {
                Navigator.pop(ctx);
                final picked = await _picker.pickImage(
                  source: ImageSource.gallery,
                  maxWidth: 1080,
                  maxHeight: 1080,
                  imageQuality: 85,
                );
                if (picked != null) _uploadAvatarFile(picked.path);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _uploadAvatarFile(String path) async {
    await LocalImageCache.setAvatar(path);
    if (!mounted) return;
    setState(() {
      _isUploading = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
            SizedBox(width: 12),
            Text('Uploading profile avatar to server...'),
          ],
        ),
        duration: Duration(seconds: 4),
      ),
    );

    final res = await ProfileApiService.uploadAvatar(path);
    if (!mounted) return;
    setState(() => _isUploading = false);

    if (res['success'] == true) {
      if (res['user'] != null && res['user'] is Map<String, dynamic>) {
        await AuthApiService.saveUser(res['user']);
        if (mounted) {
          setState(() {
            _myProfile = ModelProfile.fromJson(res['user']);
          });
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Avatar updated successfully! ✨'), backgroundColor: Colors.green),
      );
      _loadUserProfile();
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res['message'] ?? 'Avatar upload failed'), backgroundColor: Colors.red),
      );
    }
  }



  Future<void> _pickAndUploadGalleryPhotos() async {
    final pickedList = await _picker.pickMultiImage(
      maxWidth: 1080,
      maxHeight: 1080,
      imageQuality: 85,
    );
    if (pickedList.isNotEmpty) {
      final paths = pickedList.map((x) => x.path).toList();
      await LocalImageCache.addGallery(paths);
      if (mounted) {
        setState(() {});
      }

      if (!mounted) return;
      setState(() => _isUploading = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
              const SizedBox(width: 12),
              Text('Uploading ${pickedList.length} photos to your gallery...'),
            ],
          ),
          duration: const Duration(seconds: 5),
        ),
      );

      final res = await ProfileApiService.uploadPhotos(paths);
      if (!mounted) return;
      setState(() => _isUploading = false);

      if (res['success'] == true) {
        if (res['user'] != null && res['user'] is Map<String, dynamic>) {
          await AuthApiService.saveUser(res['user']);
          if (mounted) {
            setState(() {
              _myProfile = ModelProfile.fromJson(res['user']);
            });
          }
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gallery photos uploaded successfully! 🎉'), backgroundColor: Colors.green),
        );
        _loadUserProfile();
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res['message'] ?? 'Gallery upload failed'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _deletePhotoConfirm(String photoUrl) async {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Photo', style: TextStyle(color: Colors.white)),
        content: const Text('Are you sure you want to remove this photo from your gallery?', style: TextStyle(color: AppColors.textSecondary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.badgePink),
            onPressed: () async {
              Navigator.pop(ctx);
              final res = await ProfileApiService.deletePhoto(photoUrl);
              if (mounted) {
                if (res['success'] == true) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Photo deleted successfully')),
                  );
                  _loadUserProfile();
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(res['message'] ?? 'Failed to delete photo'), backgroundColor: Colors.red),
                  );
                }
              }
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _checkAppUpdatesManually() async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Checking for OTA updates...'),
        duration: Duration(seconds: 1),
      ),
    );
    await AppUpdateService.checkForUpdates(
      context,
      autoShowDialog: true,
      showToastIfUpToDate: true,
    );
  }


  void _showCustomerServiceDialog() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const AdminLiveSupportScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    String fullName = '';
    if (_myProfile?.firstName != null && _myProfile!.firstName!.trim().isNotEmpty) {
      fullName = _myProfile!.firstName!.trim();
      if (_myProfile?.lastName != null && _myProfile!.lastName!.trim().isNotEmpty) {
        fullName += ' ${_myProfile!.lastName!.trim()}';
      }
    }
    final displayName = fullName.isNotEmpty
        ? fullName
        : (_myProfile?.name ?? 'User');

    final accountId = _myProfile?.effectiveAccountId ?? _myProfile?.accountId ?? _myProfile?.id ?? '84920183';
    final userAge = '${_myProfile?.age ?? 25}';
    final userCountry = _myProfile?.location ?? 'Bangladesh';
    final avatar = (_myProfile?.avatarUrl != null && _myProfile!.avatarUrl.isNotEmpty)
        ? _myProfile!.avatarUrl
        : (LocalImageCache.localAvatar ?? '');

    final List<String> gallery = [];
    if (_myProfile?.galleryUrls != null) {
      gallery.addAll(_myProfile!.galleryUrls);
    }
    for (final loc in LocalImageCache.localGallery) {
      if (!gallery.contains(loc)) {
        gallery.insert(0, loc);
      }
    }
    if (gallery.isEmpty) {
      gallery.add(avatar);
    }

    final pageBgUrl = _profileBgs['page_bg'];

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (pageBgUrl != null && pageBgUrl.isNotEmpty)
            Positioned.fill(
              child: CachedImageLoader(
                imageUrl: pageBgUrl,
                width: double.infinity,
                height: double.infinity,
                fit: BoxFit.cover,
              ),
            ),
          if (pageBgUrl != null && pageBgUrl.isNotEmpty)
            Positioned.fill(
              child: Container(color: Colors.black.withValues(alpha: 0.35)),
            ),
          SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadUserProfile,
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Bar with "Me" title and top-right Edit pencil icon matching Screenshot 4 & 5
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Me',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, color: Colors.white, size: 22),
                      tooltip: 'Edit Profile',
                      onPressed: _openEditProfileMediaScreen,
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 1. User Profile Header matching Screenshot 4 & 5
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Avatar with Unlocked SVIP / Level / Rank / Bag Frame
                    AvatarWithFrame(
                      avatarUrl: avatar,
                      frameUrl: (_liveSvipFrameUrl != null && _liveSvipFrameUrl!.isNotEmpty)
                          ? _liveSvipFrameUrl
                          : _myProfile?.avatarFrameUrl,
                      level: _myProfile?.level ?? 1,
                      badgeColor: _myProfile?.badgeColor,
                      badgeIcon: _myProfile?.badgeIcon,
                      glowColor: _myProfile?.glowColor,
                      size: 62,
                      showLevelBadge: false,
                      onTap: _pickAndUploadAvatar,
                    ),
                    const SizedBox(width: 14),

                    // Full Name, ID, Location, Gender, Age & Level
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 6),

                          // Badges: Gender & Age, Location, Level
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              // Gender & Age Pill
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: (_myProfile?.gender?.toLowerCase() == 'female')
                                      ? const Color(0xFFEC4899)
                                      : const Color(0xFF00E5FF),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      (_myProfile?.gender?.toLowerCase() == 'female')
                                          ? Icons.female_rounded
                                          : Icons.male_rounded,
                                      color: Colors.white,
                                      size: 11,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(userAge, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),

                              // Location Pill
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF26C6DA),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  userCountry,
                                  style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w600),
                                ),
                              ),

                              // Level Tag
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF8B5CF6),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'Lv.${_liveLevelNumber ?? _myProfile?.level ?? 1}',
                                  style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold),
                                ),
                              ),

                              // Active SVIP Badge Pill (auto-appears immediately after SVIP purchase via LiveSync)
                              if (_liveSvipLevel > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [Color(0xFFFFCA28), Color(0xFFD97706)],
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '👑 ${_liveSvipName ?? 'SVIP$_liveSvipLevel'}',
                                    style: const TextStyle(color: Color(0xFF1F0F00), fontSize: 10, fontWeight: FontWeight.w900),
                                  ),
                                ),

                              // Live Verified Badge (auto-appears immediately on KYC approval via LiveSync)
                              if (_kycStatus == 'verified' || _kycStatus == 'approved' || (_myProfile?.isVerified == true))
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [Color(0xFF10B981), Color(0xFF059669)],
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.verified_rounded, color: Colors.white, size: 11),
                                      SizedBox(width: 3),
                                      Text(
                                        'Verified',
                                        style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),

                          // Copyable Account ID (Screenshot 4 & 5)
                          GestureDetector(
                            onTap: () {
                              Clipboard.setData(ClipboardData(text: accountId));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('ID $accountId copied to clipboard'),
                                  duration: const Duration(seconds: 1),
                                ),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF252136),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('ID $accountId', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.copy_rounded, color: Colors.white54, size: 11),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // 2. Stats Row (I Like & Like Me) matching Screenshot 4 & 5
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildStatItem('I Like', '$_iLikeCount', onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const UserLikesListScreen(initialTab: 'i_like')),
                      );
                    }),
                    Container(width: 1, height: 24, color: Colors.white12),
                    _buildStatItem('Like Me', '$_likeMeCount', onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const UserLikesListScreen(initialTab: 'like_me')),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 16),

                // 3. Balance Cards: My Gems & Beans Center (Matching Screenshot 4 & 5)
                Row(
                  children: [
                    // My Gems Card
                    Expanded(
                      child: GestureDetector(
                        onTap: _openRechargeSheet,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF381F4B), Color(0xFF231433)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: const Color(0xFF8B5CF6).withValues(alpha: 0.3)),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: _bgCardLayer(
                            _profileBgs['my_gems_bg'],
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                'My Gems',
                                                style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            SizedBox(width: 2),
                                            Icon(Icons.chevron_right_rounded, color: Colors.white54, size: 14),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          '$_myGems',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  _buildProfileItemIcon(
                                    'my_gems',
                                    size: 32,
                                    fallbackWidget: const Text('💎', style: TextStyle(fontSize: 26)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Beans Center Card
                    Expanded(
                      child: GestureDetector(
                        onTap: _openWithdrawScreen,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF1F2445), Color(0xFF141730)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: const Color(0xFF536DFE).withValues(alpha: 0.3)),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: _bgCardLayer(
                            _profileBgs['beans_center_bg'],
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                'Beans Center',
                                                style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            SizedBox(width: 2),
                                            Icon(Icons.chevron_right_rounded, color: Colors.white54, size: 14),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          '$_beans',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  _buildProfileItemIcon(
                                    'beans_center',
                                    size: 32,
                                    fallbackWidget: const Text('🥚', style: TextStyle(fontSize: 26)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 4. "Spend Less, Get More Gems! Update to New User Weekly Card" Banner (with Dynamic Admin Background Image)
                GestureDetector(
                  onTap: () => _openMonthlyCardScreen(0),
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF2C1E26), Color(0xFF1D1828)],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      children: [
                        if (_spendLessBannerBgUrl != null && _spendLessBannerBgUrl!.isNotEmpty)
                          Positioned.fill(
                            child: CachedImageLoader(
                              imageUrl: _spendLessBannerBgUrl!,
                              width: double.infinity,
                              height: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          ),
                        if (_spendLessBannerBgUrl != null && _spendLessBannerBgUrl!.isNotEmpty)
                          Positioned.fill(
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.black.withValues(alpha: 0.48),
                                    Colors.black.withValues(alpha: 0.28),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              _buildProfileItemIcon(
                                'spend_less_card',
                                size: 32,
                                fallbackWidget: const Text('💳', style: TextStyle(fontSize: 24)),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Spend Less, Get More Gems!',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    SizedBox(height: 2),
                                    Text(
                                      'Update to New User Weekly Card',
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFF176),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Text(
                                  'big discount',
                                  style: TextStyle(
                                    color: Colors.black87,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 10.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // 5. Action Menu Grid (with Dynamic Admin Background Image)
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF1B1828),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.06), width: 0.8),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _bgCardLayer(
                    _profileBgs['menu_grid_bg'],
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
                      child: Column(
                        children: [
                          // Row 1 (SVIP, My Bag, Gems Center, Payment details)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _buildGridMenuItem('svip', 'SVIP', const Color(0xFFFFB300), Icons.military_tech_rounded, onTap: () => _openSvipScreen(1)),
                              _buildGridMenuItem('my_bag', 'My Bag', const Color(0xFFE0E0E0), Icons.shopping_bag_rounded, onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (context) => const MyBagScreen()),
                                ).then((_) => _loadUserProfile());
                              }),
                              _buildGridMenuItem('gems_center', 'Gems Center', const Color(0xFFFFD54F), Icons.diamond_rounded, onTap: () => _openWalletScreen(initialTabIndex: 0)),
                              _buildGridMenuItem('payment_details', 'Payment\ndetails', const Color(0xFF90CAF9), Icons.account_balance_wallet_rounded, onTap: () => _openWalletScreen(initialTabIndex: 1)),
                            ],
                          ),
                          const SizedBox(height: 20),

                          // Row 2 (My Level, Sign-In, Reward, Withdraw - Matching Screenshot 1 & 2)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.start,
                            children: [
                              Expanded(child: _buildGridMenuItem('my_level', 'My Level', const Color(0xFFFFB300), Icons.workspace_premium_rounded, onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => LevelProgressionScreen(
                                      accountId: _myProfile?.effectiveAccountId,
                                      userId: _myProfile?.id,
                                    ),
                                  ),
                                );
                              })),
                              Expanded(child: _buildGridMenuItem('sign_in', 'Sign-In', const Color(0xFFFFD54F), Icons.card_giftcard_rounded, onTap: () => _openMonthlyCardScreen(0))),
                              Expanded(child: _buildGridMenuItem('reward', 'Reward', const Color(0xFF4DD0E1), Icons.calendar_today_rounded, onTap: () => _openMonthlyCardScreen(0))),
                              Expanded(
                                child: _buildGridMenuItem(
                                  'withdraw',
                                  'Withdraw',
                                  const Color(0xFF10B981), // Emerald green matching Admin Panel Screenshot 1
                                  Icons.account_balance_wallet_rounded,
                                  onTap: _openWithdrawScreen,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    scrimAlpha: 0.48,
                  ),
                ),
                const SizedBox(height: 14),

                // 6. Settings Menu Tile (with Dynamic Admin Background Image)
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF1B1828),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _bgCardLayer(
                    _profileBgs['settings_bg'],
                    Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(18),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: const Color(0xFF00E5FF).withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.settings_rounded, color: Color(0xFF00E5FF), size: 22),
                        ),
                        title: const Text(
                          'Settings',
                          style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white38, size: 22),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => const SettingsScreen()),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 6.5. Report a Problem / Safety Feedback Tile (with Dynamic Admin Background Image)
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF1B1828),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFFF5252).withValues(alpha: 0.25)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _bgCardLayer(
                    _profileBgs['report_bg'],
                    Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(18),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF5252).withValues(alpha: 0.16),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.shield_outlined, color: Color(0xFFFF5252), size: 22),
                        ),
                        title: const Text(
                          'Report a Problem / Safety Feedback',
                          style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.bold),
                        ),
                        subtitle: const Text(
                          'Child safety & moderation support inside the app',
                          style: TextStyle(color: Colors.white54, fontSize: 11.5),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white38, size: 22),
                        onTap: () {
                          SafetyReportSheet.show(
                            context,
                            targetType: 'general_feedback',
                          );
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 7. Gifts Received Showcase on Me Screen (with Dynamic Admin Background Image)
                GiftsReceivedCard(
                  userId: _myProfile?.effectiveAccountId ?? _myProfile?.id ?? 'me',
                  model: _myProfile,
                  bgImageUrl: _profileBgs['gifts_received_bg'],
                ),
                const SizedBox(height: 14),

                // 8. My Gallery Showcase (Owned SVIP, Props, Gifts — Use on Profile / Gift to Friend)
                MyGalleryCard(
                  bgImageUrl: _profileBgs['gifts_received_bg'],
                ),
                const SizedBox(height: 16),

                // Logout Action Tile
                Center(
                  child: TextButton.icon(
                    onPressed: () => LogoutConfirmationDialog.show(context),
                    icon: const Icon(Icons.logout_rounded, color: AppColors.badgePink, size: 18),
                    label: const Text(
                      'Log Out',
                      style: TextStyle(
                        color: AppColors.badgePink,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
        ],
      ),
    );
  }


  Widget _buildStatItem(String label, String value, {VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }


  Widget _buildReceivedGiftsShowcase() {
    final gifts = _receivedGifts?.giftsReceived ?? _receivedGifts?.profilePreviewGifts ?? [];
    final totalCount = _receivedGifts?.summary.totalItemsCount ?? 0;
    final totalCoins = _receivedGifts?.summary.formattedCoins ?? '0';
    final charmLevel = _receivedGifts?.charmLevel.levelTag ?? 'Lv1';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardDark,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.cardBorder, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFFFF007F), Color(0xFFFFB300)],
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.card_giftcard_rounded, color: Colors.white, size: 16),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'Received Gifts',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFB300).withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFFFFB300), width: 0.8),
                            ),
                            child: Text(
                              charmLevel,
                              style: const TextStyle(
                                color: Color(0xFFFFB300),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'Total $totalCount Gifts • $totalCoins Coins Value',
                        style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
                      ),
                    ],
                  ),
                ],
              ),
              GestureDetector(
                onTap: () {
                  final uid = _myProfile?.effectiveAccountId ?? _myProfile?.id ?? 'me';
                  final uname = _myProfile?.name ?? 'My Profile';
                  final uavatar = _myProfile?.avatarUrl;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => GiftsReceivedScreen(
                        userId: uid,
                        userName: uname,
                        userAvatar: uavatar,
                      ),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('View All', style: TextStyle(color: AppColors.neonPink, fontSize: 11, fontWeight: FontWeight.bold)),
                      SizedBox(width: 2),
                      Icon(Icons.chevron_right_rounded, color: AppColors.neonPink, size: 14),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Gift Horizontal Carousel or Empty State
          if (gifts.isNotEmpty)
            SizedBox(
              height: 100,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: gifts.length,
                itemBuilder: (context, index) {
                  final g = gifts[index];
                  final cnt = g.receivedCount > 0 ? g.receivedCount : 1;
                  return Container(
                    width: 82,
                    margin: const EdgeInsets.only(right: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.cardDarkElevated,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: g.coins >= 1000 ? const Color(0xFFFF007F).withValues(alpha: 0.5) : Colors.white10,
                        width: 0.8,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (g.animationUrl != null && g.animationUrl!.isNotEmpty)
                          CachedImageLoader(imageUrl: g.animationUrl!, width: 36, height: 36, fit: BoxFit.contain)
                        else if (g.imageUrl.isNotEmpty)
                          CachedImageLoader(imageUrl: g.imageUrl, width: 36, height: 36, fit: BoxFit.contain)
                        else
                          Text(g.emoji, style: const TextStyle(fontSize: 26)),
                        const SizedBox(height: 4),
                        Text(
                          g.name,
                          style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF007F).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'x$cnt',
                            style: const TextStyle(
                              color: Color(0xFFFF007F),
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.cardDarkElevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFB300).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.stars_rounded, color: Color(0xFFFFB300), size: 20),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'No gifts received yet',
                          style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Start live streaming or video calls to earn luxury gifts & diamonds!',
                          style: TextStyle(color: AppColors.textMuted, fontSize: 10.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildProfileItemIcon(String key, {double size = 28, Widget? fallbackWidget}) {
    final iconUrl = CustomerProfileIconService.getIconUrl(key);
    if (iconUrl.isNotEmpty) {
      return CachedImageLoader(
        imageUrl: iconUrl,
        width: size,
        height: size,
        memCacheWidth: 96,
        fit: BoxFit.contain,
        placeholder: fallbackWidget,
      );
    }
    return fallbackWidget ?? const SizedBox.shrink();
  }

  Widget _buildGridMenuItem(String key, String label, Color iconColor, IconData defaultIcon, {VoidCallback? onTap}) {
    final iconUrl = CustomerProfileIconService.getIconUrl(key);
    final fallbackIcon = Icon(defaultIcon, color: iconColor, size: 24);
    return GestureDetector(
      onTap: onTap ?? () {},
      child: SizedBox(
        width: 72,
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: iconUrl.isNotEmpty
                    ? CachedImageLoader(
                        imageUrl: iconUrl,
                        width: 28,
                        height: 28,
                        memCacheWidth: 96,
                        fit: BoxFit.contain,
                        placeholder: fallbackIcon,
                      )
                    : fallbackIcon,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w500,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
