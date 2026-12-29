import '../../../core/models/model_profile.dart';

class RandomDiscoveryConfig {
  final bool randomDiscoveryEnabled;
  final bool videoCallEnabled;
  final bool voiceCallEnabled;
  final int maxIncomingCallRingTime;
  final int availableUsersPerPage;
  final bool randomSortingEnabled;
  final bool countryFilterEnabled;
  final bool genderFilterEnabled;

  const RandomDiscoveryConfig({
    this.randomDiscoveryEnabled = true,
    this.videoCallEnabled = true,
    this.voiceCallEnabled = true,
    this.maxIncomingCallRingTime = 45,
    this.availableUsersPerPage = 20,
    this.randomSortingEnabled = true,
    this.countryFilterEnabled = true,
    this.genderFilterEnabled = true,
  });

  factory RandomDiscoveryConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const RandomDiscoveryConfig();
    return RandomDiscoveryConfig(
      randomDiscoveryEnabled: json['random_discovery_enabled'] != false,
      videoCallEnabled: json['video_call_enabled'] != false,
      voiceCallEnabled: json['voice_call_enabled'] != false,
      maxIncomingCallRingTime: (json['max_incoming_call_ring_time'] is int)
          ? json['max_incoming_call_ring_time'] as int
          : int.tryParse('${json['max_incoming_call_ring_time'] ?? 45}') ?? 45,
      availableUsersPerPage: (json['available_users_per_page'] is int)
          ? json['available_users_per_page'] as int
          : int.tryParse('${json['available_users_per_page'] ?? 20}') ?? 20,
      randomSortingEnabled: json['random_sorting_enabled'] != false,
      countryFilterEnabled: json['country_filter_enabled'] != false,
      genderFilterEnabled: json['gender_filter_enabled'] != false,
    );
  }
}

class RandomDiscoveryUser {
  final int id;
  final String userId;
  final String accountId;
  final String name;
  final String avatarUrl;
  final String? coverPhotoUrl;
  final List<String> galleryUrls;
  final int? age;
  final String? gender;
  final String country;
  final String countryFlag;
  final String city;
  final String bio;
  final bool isOnline;
  final String availability; // available, busy, dnd, offline
  final bool isLive;
  final bool isVerified;
  final bool isFollowed;
  final int videoCallRate;
  final int audioCallRate;
  final int level;
  final String lastActive;
  final bool videoCallEnabled;
  final bool voiceCallEnabled;
  final int maxRingTime;

  const RandomDiscoveryUser({
    required this.id,
    required this.userId,
    required this.accountId,
    required this.name,
    required this.avatarUrl,
    this.coverPhotoUrl,
    this.galleryUrls = const [],
    this.age,
    this.gender,
    this.country = 'Global',
    this.countryFlag = '🌐',
    this.city = '',
    this.bio = '',
    this.isOnline = true,
    this.availability = 'available',
    this.isLive = false,
    this.isVerified = false,
    this.isFollowed = false,
    this.videoCallRate = 100,
    this.audioCallRate = 100,
    this.level = 1,
    this.lastActive = 'Active now',
    this.videoCallEnabled = true,
    this.voiceCallEnabled = true,
    this.maxRingTime = 45,
  });

  bool get isAvailable => isOnline && availability == 'available';

  String get availabilityLabel {
    if (!isOnline || availability == 'offline') return 'Offline';
    switch (availability) {
      case 'busy':
        return 'Busy';
      case 'dnd':
        return 'Do Not Disturb';
      default:
        return 'Available';
    }
  }

  RandomDiscoveryUser copyWith({
    bool? isOnline,
    String? availability,
    bool? isLive,
    bool? isFollowed,
    String? bio,
    String? lastActive,
  }) {
    return RandomDiscoveryUser(
      id: id,
      userId: userId,
      accountId: accountId,
      name: name,
      avatarUrl: avatarUrl,
      coverPhotoUrl: coverPhotoUrl,
      galleryUrls: galleryUrls,
      age: age,
      gender: gender,
      country: country,
      countryFlag: countryFlag,
      city: city,
      bio: bio ?? this.bio,
      isOnline: isOnline ?? this.isOnline,
      availability: availability ?? this.availability,
      isLive: isLive ?? this.isLive,
      isVerified: isVerified,
      isFollowed: isFollowed ?? this.isFollowed,
      videoCallRate: videoCallRate,
      audioCallRate: audioCallRate,
      level: level,
      lastActive: lastActive ?? this.lastActive,
      videoCallEnabled: videoCallEnabled,
      voiceCallEnabled: voiceCallEnabled,
      maxRingTime: maxRingTime,
    );
  }

  factory RandomDiscoveryUser.fromJson(Map<String, dynamic> json) {
    final int parsedId = json['id'] is int
        ? json['id'] as int
        : int.tryParse('${json['id'] ?? 0}') ?? 0;

    final List<String> gallery = [];
    if (json['gallery_urls'] is List) {
      for (final item in (json['gallery_urls'] as List)) {
        if (item != null && item.toString().isNotEmpty) {
          gallery.add(item.toString());
        }
      }
    }

    return RandomDiscoveryUser(
      id: parsedId,
      userId: (json['user_id'] ?? json['account_id'] ?? parsedId).toString(),
      accountId: (json['account_id'] ?? json['user_id'] ?? parsedId).toString(),
      name: (json['name'] ?? json['display_name'] ?? 'User').toString(),
      avatarUrl: (json['avatar_url'] ?? json['avatar'] ?? '').toString(),
      coverPhotoUrl: json['cover_photo_url']?.toString(),
      galleryUrls: gallery,
      age: json['age'] is int ? json['age'] as int : int.tryParse('${json['age'] ?? ''}'),
      gender: json['gender']?.toString(),
      country: (json['country'] ?? 'Global').toString(),
      countryFlag: (json['country_flag'] ?? '🌐').toString(),
      city: (json['city'] ?? '').toString(),
      bio: (json['bio'] ?? json['introduction'] ?? '').toString(),
      isOnline: json['is_online'] == true || json['is_online'] == 1,
      availability: (json['availability'] ?? (json['is_online'] == true ? 'available' : 'offline')).toString().toLowerCase(),
      isLive: json['is_live'] == true || json['is_live'] == 1,
      isVerified: json['is_verified'] == true || json['is_verified'] == 1,
      isFollowed: json['is_followed'] == true || json['is_followed'] == 1,
      videoCallRate: json['video_call_rate'] is int
          ? json['video_call_rate'] as int
          : int.tryParse('${json['video_call_rate'] ?? 100}') ?? 100,
      audioCallRate: json['audio_call_rate'] is int
          ? json['audio_call_rate'] as int
          : int.tryParse('${json['audio_call_rate'] ?? 100}') ?? 100,
      level: json['level'] is int
          ? json['level'] as int
          : int.tryParse('${json['level'] ?? 1}') ?? 1,
      lastActive: (json['last_active'] ?? (json['is_online'] == true ? 'Active now' : 'Recently')).toString(),
      videoCallEnabled: json['video_call_enabled'] != false,
      voiceCallEnabled: json['voice_call_enabled'] != false,
      maxRingTime: json['max_ring_time'] is int
          ? json['max_ring_time'] as int
          : int.tryParse('${json['max_ring_time'] ?? 45}') ?? 45,
    );
  }

  /// Convert into ModelProfile for compatibility with StreamingService, Chat, Gift & Report sheets.
  ModelProfile toModelProfile() {
    return ModelProfile(
      id: id.toString(),
      accountId: accountId,
      name: name,
      gender: gender,
      city: city,
      country: country,
      age: age ?? 22,
      location: city.isNotEmpty ? '$city, $country' : country,
      intro: bio,
      languages: const ['English'],
      level: level,
      avatarUrl: avatarUrl,
      coverPhotoUrl: coverPhotoUrl,
      galleryUrls: galleryUrls.isNotEmpty ? galleryUrls : [avatarUrl],
      pricePerMin: videoCallRate,
      isOnline: isOnline,
      isVerified: isVerified,
      isFollowed: isFollowed,
      isLive: isLive,
    );
  }
}

class RandomDiscoveryPageResult {
  final List<RandomDiscoveryUser> users;
  final int onlineCount;
  final int availableCount;
  final int seed;
  final int currentPage;
  final int perPage;
  final int total;
  final bool hasMore;
  final List<String> availableCountries;
  final RandomDiscoveryConfig config;
  final String? errorMessage;

  const RandomDiscoveryPageResult({
    this.users = const [],
    this.onlineCount = 0,
    this.availableCount = 0,
    this.seed = 0,
    this.currentPage = 1,
    this.perPage = 20,
    this.total = 0,
    this.hasMore = false,
    this.availableCountries = const [],
    this.config = const RandomDiscoveryConfig(),
    this.errorMessage,
  });
}
