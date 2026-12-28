import '../widgets/cached_image_loader.dart';

class ModelProfile {
  final String id;
  final String accountId;
  final String name;
  final String? firstName;
  final String? lastName;
  final String? phone;
  final String? email;
  final String? gender;
  final String? city;
  final String country;
  final int age;
  final String location;
  final String intro;
  final List<String> languages;
  final List<String> tags;
  final int level;
  final String avatarUrl;
  final String? coverPhotoUrl;
  final List<String> galleryUrls;
  final int charmLevel;
  final String topFan;
  final int pricePerMin;
  final bool isOnline;
  final bool isVerified;
  final bool isFollowed;
  final bool hasExtraGems;
  final String? customBadge;
  final String closeFriendsStatus;
  final Map<String, int> receivedGifts;
  final String? avatarFrameUrl;
  final String? badgeColor;
  final String? badgeIcon;
  final String? glowColor;
  final int totalEarnedCoins;
  final Map<String, dynamic>? levelInfo;
  final int iLikeCount;
  final int likeMeCount;
  final int coins;
  final int beans;
  final bool isLive;
  final dynamic activeLiveStreamId;
  final String? liveChannelName;
  final int? relationshipGoalId;
  final String? relationshipGoalIcon;
  final String? relationshipGoalTitle;
  final String? relationshipGoalDescription;

  const ModelProfile({
    required this.id,
    this.accountId = '',
    required this.name,
    this.firstName,
    this.lastName,
    this.phone,
    this.email,
    this.gender,
    this.city,
    this.country = 'Bangladesh',
    
    required this.age,
    required this.location,
    required this.intro,
    required this.languages,
    this.tags = const ['late night fun', 'fun show baby', 'sexy body'],
    this.level = 0,
    required this.avatarUrl,
    this.coverPhotoUrl,
    required this.galleryUrls,
    this.charmLevel = 1,
    this.topFan = 'No Top Fan yet',
    this.pricePerMin = 100,
    this.isOnline = true,
    this.isVerified = true,
    this.isFollowed = false,
    this.hasExtraGems = false,
    this.customBadge,
    this.closeFriendsStatus = 'Close Friends (0/3)',
    this.receivedGifts = const {},
    this.avatarFrameUrl,
    this.badgeColor,
    this.badgeIcon,
    this.glowColor,
    this.totalEarnedCoins = 0,
    this.levelInfo,
    this.iLikeCount = 0,
    this.likeMeCount = 0,
    this.coins = 0,
    this.beans = 0,
    this.isLive = false,
    this.activeLiveStreamId,
    this.liveChannelName,
    this.relationshipGoalId,
    this.relationshipGoalIcon,
    this.relationshipGoalTitle,
    this.relationshipGoalDescription,
  });

  ModelProfile copyWith({
    String? id,
    String? accountId,
    String? name,
    String? firstName,
    String? lastName,
    String? phone,
    String? email,
    String? gender,
    String? city,
    String? country,
    int? age,
    String? location,
    String? intro,
    List<String>? languages,
    List<String>? tags,
    int? level,
    String? avatarUrl,
    String? coverPhotoUrl,
    List<String>? galleryUrls,
    int? charmLevel,
    String? topFan,
    int? pricePerMin,
    bool? isOnline,
    bool? isVerified,
    bool? isFollowed,
    bool? hasExtraGems,
    String? customBadge,
    String? closeFriendsStatus,
    String? avatarFrameUrl,
    String? badgeColor,
    String? badgeIcon,
    String? glowColor,
    int? totalEarnedCoins,
    Map<String, dynamic>? levelInfo,
    int? iLikeCount,
    int? likeMeCount,
    int? coins,
    int? beans,
    bool? isLive,
    dynamic activeLiveStreamId,
    String? liveChannelName,
  }) {
    return ModelProfile(
      id: id ?? this.id,
      accountId: accountId ?? this.accountId,
      name: name ?? this.name,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      gender: gender ?? this.gender,
      city: city ?? this.city,
      country: country ?? this.country,
    
      age: age ?? this.age,
      location: location ?? this.location,
      intro: intro ?? this.intro,
      languages: languages ?? this.languages,
      tags: tags ?? this.tags,
      level: level ?? this.level,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      coverPhotoUrl: coverPhotoUrl ?? this.coverPhotoUrl,
      galleryUrls: galleryUrls ?? this.galleryUrls,
      charmLevel: charmLevel ?? this.charmLevel,
      topFan: topFan ?? this.topFan,
      pricePerMin: pricePerMin ?? this.pricePerMin,
      isOnline: isOnline ?? this.isOnline,
      isVerified: isVerified ?? this.isVerified,
      isFollowed: isFollowed ?? this.isFollowed,
      hasExtraGems: hasExtraGems ?? this.hasExtraGems,
      customBadge: customBadge ?? this.customBadge,
      closeFriendsStatus: closeFriendsStatus ?? this.closeFriendsStatus,
      avatarFrameUrl: avatarFrameUrl ?? this.avatarFrameUrl,
      badgeColor: badgeColor ?? this.badgeColor,
      badgeIcon: badgeIcon ?? this.badgeIcon,
      glowColor: glowColor ?? this.glowColor,
      totalEarnedCoins: totalEarnedCoins ?? this.totalEarnedCoins,
      levelInfo: levelInfo ?? this.levelInfo,
      iLikeCount: iLikeCount ?? this.iLikeCount,
      likeMeCount: likeMeCount ?? this.likeMeCount,
      coins: coins ?? this.coins,
      beans: beans ?? this.beans,
      isLive: isLive ?? this.isLive,
      activeLiveStreamId: activeLiveStreamId ?? this.activeLiveStreamId,
      liveChannelName: liveChannelName ?? this.liveChannelName,
    );
  }

  /// Country Flag emoji helper
  String get countryFlag {
    final loc = (location.isNotEmpty ? location : (city ?? '')).toLowerCase();
    if (loc.contains('philippines') || loc.contains('phl') || loc.contains('ph')) return '🇵🇭';
    if (loc.contains('bangladesh') || loc.contains('bgd') || loc.contains('bd')) return '🇧🇩';
    if (loc.contains('india') || loc.contains('ind') || loc.contains('in')) return '🇮🇳';
    if (loc.contains('pakistan') || loc.contains('pak') || loc.contains('pk')) return '🇵🇰';
    if (loc.contains('united states') || loc.contains('usa') || loc.contains('us') || loc.contains('america')) return '🇺🇸';
    if (loc.contains('united kingdom') || loc.contains('uk') || loc.contains('gb') || loc.contains('england')) return '🇬🇧';
    if (loc.contains('canada') || loc.contains('ca')) return '🇨🇦';
    if (loc.contains('australia') || loc.contains('au')) return '🇦🇺';
    if (loc.contains('nepal') || loc.contains('npl') || loc.contains('np')) return '🇳🇵';
    if (loc.contains('indonesia') || loc.contains('idn') || loc.contains('id')) return '🇮🇩';
    if (loc.contains('vietnam') || loc.contains('vn')) return '🇻🇳';
    if (loc.contains('thailand') || loc.contains('th')) return '🇹🇭';
    if (loc.contains('malaysia') || loc.contains('my')) return '🇲🇾';
    if (loc.contains('saudi') || loc.contains('ksa') || loc.contains('sa')) return '🇸🇦';
    if (loc.contains('emirates') || loc.contains('uae') || loc.contains('ae') || loc.contains('dubai')) return '🇦🇪';
    if (loc.contains('qatar') || loc.contains('qa')) return '🇶🇦';
    if (loc.contains('kuwait') || loc.contains('kw')) return '🇰🇼';
    if (loc.contains('brazil') || loc.contains('br')) return '🇧🇷';
    if (loc.contains('turkey') || loc.contains('tr')) return '🇹🇷';
    return '🌐';
  }

  /// Computed account ID with fallback
  String get effectiveAccountId => accountId.isNotEmpty ? accountId : id;

  /// Computed active user level
  int get currentLevel => (levelInfo?['current_level'] as int?) ?? level;

  /// Followers count (derived from likeMeCount)
  int get followersCount => likeMeCount;

  /// Following count (derived from iLikeCount)
  int get followingCount => iLikeCount;

  /// Computed full name
  String get fullName {
    if (firstName != null && firstName!.trim().isNotEmpty) {
      if (lastName != null && lastName!.trim().isNotEmpty) {
        return '${firstName!.trim()} ${lastName!.trim()}';
      }
      return firstName!.trim();
    }
    return name;
  }

  /// Factory constructor to parse Laravel User API JSON response
  factory ModelProfile.fromJson(Map<String, dynamic> json) {
    // Helper to normalize image URLs
    String normalizeImg(dynamic raw) {
      if (raw == null) return '';
      return CachedImageLoader.normalize(raw.toString().trim());
    }

    // Parse gallery URLs
    List<String> parsedGallery = [];
    if (json['gallery_image_urls'] is List) {
      parsedGallery = (json['gallery_image_urls'] as List)
          .map((e) => normalizeImg(e))
          .where((e) => e.isNotEmpty)
          .toList();
    } else if (json['gallery_images'] is List) {
      parsedGallery = (json['gallery_images'] as List)
          .map((e) => normalizeImg(e))
          .where((e) => e.isNotEmpty)
          .toList();
    } else if (json['photos'] is List) {
      parsedGallery = (json['photos'] as List)
          .map((e) => normalizeImg(e))
          .where((e) => e.isNotEmpty)
          .toList();
    } else if (json['gallery'] is List) {
      parsedGallery = (json['gallery'] as List)
          .map((e) => normalizeImg(e))
          .where((e) => e.isNotEmpty)
          .toList();
    }

    // Parse languages
    List<String> parsedLanguages = ['English', 'Spanish'];
    final rawLanguages = json['speaking_languages'] ?? json['languages'] ?? json['speaking_language'];
    if (rawLanguages is List && rawLanguages.isNotEmpty) {
      parsedLanguages = rawLanguages.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    } else if (rawLanguages is String && rawLanguages.trim().isNotEmpty) {
      parsedLanguages = rawLanguages.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    }

    // Parse tags
    List<String> parsedTags = ['late night fun', 'fun show baby', 'sexy body'];
    final rawTags = json['interest_tags'] ?? json['tags'] ?? json['interests'] ?? json['interest_tag'];
    if (rawTags is List && rawTags.isNotEmpty) {
      parsedTags = rawTags.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    } else if (rawTags is String && rawTags.trim().isNotEmpty) {
      parsedTags = rawTags.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    }

    // Parse level
    int parsedLevel = 0;
    final rawLevel = json['display_level'] ?? json['level']?.toString();
    if (rawLevel != null) {
      final levelDigits = rawLevel.toString().replaceAll(RegExp(r'[^0-9]'), '');
      if (levelDigits.isNotEmpty) {
        parsedLevel = int.tryParse(levelDigits) ?? 0;
      }
    }

    // Parse charm level
    int parsedCharm = 1;
    final rawCharm = json['charm_level'];
    if (rawCharm is int) {
      parsedCharm = rawCharm;
    } else if (rawCharm != null) {
      final digits = rawCharm.toString().replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.isNotEmpty) {
        parsedCharm = int.tryParse(digits) ?? 1;
      }
    }

    // Parse Top Fan
    String parsedTopFan = 'No Top Fan yet';
    final rawTopFan = json['top_fan'];
    if (rawTopFan is Map) {
      parsedTopFan = rawTopFan['name']?.toString() ?? rawTopFan['display_name']?.toString() ?? 'Top Fan';
    } else if (rawTopFan is String && rawTopFan.trim().isNotEmpty) {
      parsedTopFan = rawTopFan.trim();
    }

    // Parse video call rate (default 100 from admin settings)
    final rawRate = json['video_call_rate'] ?? json['rate_per_minute'] ?? json['call_rate'] ?? json['price_per_min'];
    final int parsedRate = rawRate is int ? rawRate : (int.tryParse('$rawRate') ?? 100);

    // Primary database ID and public 8-digit Account ID
    final primaryId = json['id']?.toString() ?? json['user_id']?.toString() ?? '1';
    final accountId = json['account_id']?.toString() ??
        json['display_id']?.toString() ??
        json['uid']?.toString() ??
        json['id']?.toString() ??
        primaryId;

    final firstName = json['first_name']?.toString();
    final lastName = json['last_name']?.toString();
    final phone = json['phone']?.toString() ?? json['phone_number']?.toString();
    final email = json['email']?.toString();
    final gender = json['gender']?.toString() ?? 'female';
    final city = json['city']?.toString();

    // Full name or display name
    String? combinedName;
    if (firstName != null && firstName.trim().isNotEmpty) {
      combinedName = firstName.trim();
      if (lastName != null && lastName.trim().isNotEmpty) {
        combinedName += ' ${lastName.trim()}';
      }
    }

    final displayName = json['display_name'] ??
        json['nickname'] ??
        combinedName ??
        json['name'] ??
        'User';

    // Avatar URL (keep empty when missing so CachedImageLoader displays assets/images/default_avatar.png)
    final rawAvatar = json['avatar_url'] ?? json['avatar'] ?? json['profile_picture'] ?? json['photo'];
    String avatar = normalizeImg(rawAvatar);
    if (avatar.isEmpty && parsedGallery.isNotEmpty) {
      avatar = parsedGallery.first;
    }

    // Default fallback gallery if empty
    if (parsedGallery.isEmpty && avatar.isNotEmpty) {
      parsedGallery.add(avatar);
    }

    // Cover photo URL
    final rawCover = json['cover_photo_url'] ?? json['cover_photo'] ?? json['cover'] ?? json['cover_image'];
    String coverPhoto = normalizeImg(rawCover);
    if (coverPhoto.isEmpty) {
      coverPhoto = parsedGallery.isNotEmpty ? parsedGallery.first : avatar;
    }

    // Frame URL / Base Frame URL
    final rawFrame = json['avatar_frame_url'] ??
        json['base_frame_url'] ??
        json['frame_image_url'] ??
        json['frame_url'] ??
        json['base_frame_image'];
    final String? avatarFrame = (rawFrame != null && rawFrame.toString().trim().isNotEmpty)
        ? normalizeImg(rawFrame)
        : null;

    final badgeColor = json['badge_color']?.toString() ??
        (json['level_info'] is Map ? json['level_info']['badge_color']?.toString() : null);
    final badgeIcon = json['badge_icon']?.toString() ??
        (json['level_info'] is Map ? json['level_info']['badge_icon']?.toString() : null);
    final glowColor = json['glow_color']?.toString() ??
        (json['level_info'] is Map ? json['level_info']['glow_color']?.toString() : null);
    final totalEarned = json['total_earned_coins'] is int
        ? json['total_earned_coins']
        : (int.tryParse('${json['total_earned_coins']}') ?? 0);

    final Map<String, dynamic>? levelInfoMap = json['level_info'] is Map
        ? Map<String, dynamic>.from(json['level_info'])
        : null;

    final int iLike = json['i_like'] is int
        ? json['i_like']
        : (json['likes'] is Map && json['likes']['i_like'] is int
            ? json['likes']['i_like']
            : (int.tryParse('${json['i_like'] ?? json['likes']?['i_like']}') ?? 0));

    final int likeMe = json['like_me'] is int
        ? json['like_me']
        : (json['likes'] is Map && json['likes']['like_me'] is int
            ? json['likes']['like_me']
            : (int.tryParse('${json['like_me'] ?? json['likes']?['like_me']}') ?? 0));

    final int userCoins = json['coins'] is int
        ? json['coins']
        : (json['my_gems'] is int ? json['my_gems'] : (int.tryParse('${json['coins'] ?? json['my_gems']}') ?? 0));

    final int userBeans = json['beans'] is int
        ? json['beans']
        : (json['beans_central'] is int ? json['beans_central'] : (int.tryParse('${json['beans'] ?? json['beans_central']}') ?? 0));

    final Map<String, dynamic>? nestedHost = json['host'] is Map ? Map<String, dynamic>.from(json['host']) : null;
    final Map<String, dynamic>? nestedUser = json['user'] is Map ? Map<String, dynamic>.from(json['user']) : null;
    final String resolvedCountry = (json['country'] ??
            json['country_name'] ??
            nestedHost?['country'] ??
            nestedUser?['country'] ??
            json['location'] ??
            '')
        .toString()
        .trim();

    return ModelProfile(
      id: primaryId,
      accountId: accountId,
      name: displayName,
      firstName: firstName,
      lastName: lastName,
      phone: phone,
      email: email,
      gender: gender,
      city: city,
      country: resolvedCountry,
      age: json['age'] is int ? json['age'] : (int.tryParse('${json['age']}') ?? 25),
      location: resolvedCountry,
      intro: json['introduction'] ?? json['intro'] ?? 'Welcome to Chinchins Live! ✨',
      languages: parsedLanguages,
      tags: parsedTags,
      level: parsedLevel,
      avatarUrl: avatar,
      coverPhotoUrl: coverPhoto,
      galleryUrls: parsedGallery,
      charmLevel: parsedCharm,
      topFan: parsedTopFan,
      pricePerMin: parsedRate,
      isOnline: json['is_active'] == true || json['is_active'] == 1 || json['is_active'] == '1' || json['status'] == 'Active' || json['is_online'] == true,
      isVerified: json['is_verified'] == true || json['is_verified'] == 1 || json['is_verified'] == '1',
      isFollowed: json['is_followed'] == true || json['is_following'] == true || json['followed'] == true || json['is_favorite'] == true,
      hasExtraGems: json['has_extra_gems'] == true || json['extra_gems'] == true,
      customBadge: json['custom_badge']?.toString(),
      closeFriendsStatus: 'Close Friends (${json['close_friends_count'] ?? 0}/3)',
      avatarFrameUrl: avatarFrame,
      badgeColor: badgeColor,
      badgeIcon: badgeIcon,
      glowColor: glowColor,
      totalEarnedCoins: totalEarned,
      levelInfo: levelInfoMap,
      iLikeCount: iLike,
      likeMeCount: likeMe,
      coins: userCoins,
      beans: userBeans,
      isLive: json['is_live'] == true ||
          json['is_live'] == 1 ||
          json['online_status'] == 'in_live' ||
          json['status'] == 'in_live' ||
          json['status'] == 'live' ||
          json['call_button_mode'] == 'watch_live' ||
          json['live_stream'] != null ||
          json['live_room'] != null ||
          json['live_stream_id'] != null ||
          json['active_live'] != null,
      activeLiveStreamId: json['live_stream'] is Map
          ? (json['live_stream']['id'] ?? json['live_stream']['room_id'])
          : (json['live_stream_id'] ?? json['active_live_id'] ?? json['active_live']?['id'] ?? json['active_stream_id'] ?? json['room_id']),
      liveChannelName: (json['live_stream'] is Map ? json['live_stream']['channel_name']?.toString() : null) ??
          json['live_room']?.toString() ??
          json['live_channel_name']?.toString() ??
          json['channel_name']?.toString() ??
          json['active_live']?['channel_name']?.toString(),
      relationshipGoalId: json['relationship_goal_id'] is int
          ? json['relationship_goal_id'] as int
          : int.tryParse('${json['relationship_goal_id'] ?? (json['relationship_goal'] is Map ? json['relationship_goal']['id'] : '')}'),
      relationshipGoalIcon: json['relationship_goal'] is Map ? json['relationship_goal']['icon']?.toString() : null,
      relationshipGoalTitle: json['relationship_goal'] is Map ? json['relationship_goal']['title']?.toString() : null,
      relationshipGoalDescription: json['relationship_goal'] is Map ? json['relationship_goal']['description']?.toString() : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'account_id': accountId,
      'name': name,
      'first_name': firstName,
      'last_name': lastName,
      'phone': phone,
      'email': email,
      'gender': gender,
      'city': city,
      'age': age,
      'country': location,
      'introduction': intro,
      'languages': languages,
      'tags': tags,
      'level': 'Lv$level',
      'avatar_url': avatarUrl,
      'cover_photo_url': coverPhotoUrl,
      'gallery_image_urls': galleryUrls,
      'video_call_rate': pricePerMin,
      'is_active': isOnline,
      'is_verified': isVerified,
      'is_followed': isFollowed,
      'has_extra_gems': hasExtraGems,
      'custom_badge': customBadge,
      'avatar_frame_url': avatarFrameUrl,
      'badge_color': badgeColor,
      'badge_icon': badgeIcon,
      'glow_color': glowColor,
      'total_earned_coins': totalEarnedCoins,
      'level_info': levelInfo,
      'i_like': iLikeCount,
      'like_me': likeMeCount,
      'coins': coins,
      'beans': beans,
      if (relationshipGoalId != null) 'relationship_goal_id': relationshipGoalId,
      if (relationshipGoalTitle != null)
        'relationship_goal': {
          'id': relationshipGoalId,
          'icon': relationshipGoalIcon ?? '❤️',
          'title': relationshipGoalTitle,
          'description': relationshipGoalDescription ?? '',
        },
    };
  }
}
