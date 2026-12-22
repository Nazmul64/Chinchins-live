class CohostUser {
  final int id;
  final String? accountId;
  final String name;
  final String avatarUrl;
  final String? country;
  final bool isOnline;
  final bool isVerified;

  const CohostUser({
    required this.id,
    this.accountId,
    required this.name,
    required this.avatarUrl,
    this.country,
    this.isOnline = true,
    this.isVerified = false,
  });

  factory CohostUser.fromJson(Map<String, dynamic> json) {
    return CohostUser(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      accountId: json['account_id']?.toString(),
      name: (json['name'] ?? json['display_name'] ?? 'Host').toString(),
      avatarUrl: (json['avatar_url'] ?? '').toString(),
      country: json['country']?.toString(),
      isOnline: json['is_online'] == true || json['is_online'] == 1,
      isVerified: json['is_verified'] == true || json['is_verified'] == 1,
    );
  }
}

class CohostInvitationModel {
  final int invitationId;
  final int liveStreamId;
  final String rtcProvider;
  final String channelName;
  final String status;
  final CohostUser? inviter;
  final CohostUser? invitee;
  final DateTime? expiresAt;
  final int secondsLeft;

  const CohostInvitationModel({
    required this.invitationId,
    required this.liveStreamId,
    required this.rtcProvider,
    required this.channelName,
    required this.status,
    this.inviter,
    this.invitee,
    this.expiresAt,
    this.secondsLeft = 45,
  });

  factory CohostInvitationModel.fromJson(Map<String, dynamic> json) {
    final expStr = json['expires_at']?.toString();
    final exp = expStr != null ? DateTime.tryParse(expStr) : null;
    int left = int.tryParse(json['seconds_left']?.toString() ?? '') ??
        int.tryParse(json['expires_in']?.toString() ?? '') ??
        (exp != null ? exp.difference(DateTime.now()).inSeconds : 45);
    if (left < 0) left = 0;

    return CohostInvitationModel(
      invitationId: int.tryParse((json['invitation_id'] ?? json['id'])?.toString() ?? '0') ?? 0,
      liveStreamId: int.tryParse(json['live_stream_id']?.toString() ?? '0') ?? 0,
      rtcProvider: (json['rtc_provider'] ?? 'livekit').toString(),
      channelName: (json['channel_name'] ?? '').toString(),
      status: (json['status'] ?? 'pending').toString(),
      inviter: json['inviter'] is Map<String, dynamic>
          ? CohostUser.fromJson(json['inviter'])
          : null,
      invitee: json['invitee'] is Map<String, dynamic>
          ? CohostUser.fromJson(json['invitee'])
          : null,
      expiresAt: exp,
      secondsLeft: left,
    );
  }
}

class CohostParticipantModel {
  final int userId;
  final String role;
  final String connectionStatus;
  final bool isMuted;
  final bool isCameraOff;
  final CohostUser? user;

  const CohostParticipantModel({
    required this.userId,
    required this.role,
    required this.connectionStatus,
    this.isMuted = false,
    this.isCameraOff = false,
    this.user,
  });

  factory CohostParticipantModel.fromJson(Map<String, dynamic> json) {
    return CohostParticipantModel(
      userId: int.tryParse(json['user_id']?.toString() ?? '0') ?? 0,
      role: (json['role'] ?? 'host_b').toString(),
      connectionStatus: (json['connection_status'] ?? 'connecting').toString(),
      isMuted: json['is_muted'] == true || json['is_muted'] == 1,
      isCameraOff: json['is_camera_off'] == true || json['is_camera_off'] == 1,
      user: json['user'] is Map<String, dynamic>
          ? CohostUser.fromJson(json['user'])
          : null,
    );
  }
}

class CohostRtcCredentials {
  final String rtcProvider; // 'livekit' | 'agora'
  final String channelName;
  final String token;
  final String? livekitUrl;
  final String? agoraAppId;
  final int? uid;
  final String? identity;

  const CohostRtcCredentials({
    required this.rtcProvider,
    required this.channelName,
    required this.token,
    this.livekitUrl,
    this.agoraAppId,
    this.uid,
    this.identity,
  });

  bool get isLiveKit => rtcProvider.toLowerCase() == 'livekit';
  bool get isAgora => rtcProvider.toLowerCase() == 'agora';

  factory CohostRtcCredentials.fromJson(Map<String, dynamic> json) {
    return CohostRtcCredentials(
      rtcProvider: (json['rtc_provider'] ?? 'livekit').toString().toLowerCase(),
      channelName: (json['channel_name'] ?? json['room_name'] ?? '').toString(),
      token: (json['token'] ?? json['livekit_token'] ?? json['agora_token'] ?? '').toString(),
      livekitUrl: json['livekit_url']?.toString(),
      agoraAppId: json['agora_app_id']?.toString(),
      uid: int.tryParse(json['uid']?.toString() ?? ''),
      identity: json['identity']?.toString(),
    );
  }
}

class CohostSessionModel {
  final int sessionId;
  final int liveStreamId;
  final int hostAId;
  final int hostBId;
  final CohostUser? hostA;
  final CohostUser? hostB;
  final String rtcProvider;
  final String rtcRoomName;
  final String status;
  final List<CohostParticipantModel> participants;

  const CohostSessionModel({
    required this.sessionId,
    required this.liveStreamId,
    required this.hostAId,
    required this.hostBId,
    this.hostA,
    this.hostB,
    required this.rtcProvider,
    required this.rtcRoomName,
    required this.status,
    this.participants = const [],
  });

  bool get isActive => status == 'active' || status == 'pending';

  factory CohostSessionModel.fromJson(Map<String, dynamic> json) {
    final rawParts = json['participants'];
    final parts = rawParts is List
        ? rawParts
            .whereType<Map>()
            .map((e) => CohostParticipantModel.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <CohostParticipantModel>[];

    return CohostSessionModel(
      sessionId: int.tryParse((json['session_id'] ?? json['id'])?.toString() ?? '0') ?? 0,
      liveStreamId: int.tryParse((json['live_stream_id'] ?? json['live_room_id'])?.toString() ?? '0') ?? 0,
      hostAId: int.tryParse(json['host_a_id']?.toString() ?? '0') ?? 0,
      hostBId: int.tryParse(json['host_b_id']?.toString() ?? '0') ?? 0,
      hostA: json['host_a'] is Map ? CohostUser.fromJson(Map<String, dynamic>.from(json['host_a'])) : null,
      hostB: json['host_b'] is Map ? CohostUser.fromJson(Map<String, dynamic>.from(json['host_b'])) : null,
      rtcProvider: (json['rtc_provider'] ?? 'livekit').toString().toLowerCase(),
      rtcRoomName: (json['rtc_room_name'] ?? json['channel_name'] ?? '').toString(),
      status: (json['status'] ?? 'pending').toString(),
      participants: parts,
    );
  }
}
