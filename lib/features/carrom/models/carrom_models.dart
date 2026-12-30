class CarromCoin {
  final String id;
  final double x;
  final double y;
  final String type; // 'w', 'b', 'q'

  CarromCoin({required this.id, required this.x, required this.y, required this.type});

  factory CarromCoin.fromJson(Map<String, dynamic> j) => CarromCoin(
        id: (j['id'] ?? '').toString(),
        x: double.tryParse('${j['x']}') ?? 500,
        y: double.tryParse('${j['y']}') ?? 500,
        type: (j['t'] ?? 'w').toString(),
      );
}

class CarromPlayer {
  final int id;
  final int userId;
  final String username;
  final String? avatarUrl;
  final int seatNumber;
  final String coinColor; // white | black
  final String? teamCode;
  final String? teamName;
  final String seatStatus;
  final bool isReady;
  final bool isMicMuted;
  final int score;

  CarromPlayer({
    required this.id,
    required this.userId,
    required this.username,
    this.avatarUrl,
    required this.seatNumber,
    required this.coinColor,
    this.teamCode,
    this.teamName,
    required this.seatStatus,
    required this.isReady,
    required this.isMicMuted,
    required this.score,
  });

  factory CarromPlayer.fromJson(Map<String, dynamic> j) => CarromPlayer(
        id: int.tryParse('${j['id']}') ?? 0,
        userId: int.tryParse('${j['user_id']}') ?? 0,
        username: (j['username'] ?? 'Player').toString(),
        avatarUrl: j['avatar_url']?.toString(),
        seatNumber: int.tryParse('${j['seat_number']}') ?? 1,
        coinColor: (j['coin_color'] ?? 'white').toString(),
        teamCode: j['team_code']?.toString(),
        teamName: j['team_name']?.toString(),
        seatStatus: (j['seat_status'] ?? 'occupied').toString(),
        isReady: j['is_ready'] == true || j['is_ready'] == 1,
        isMicMuted: j['is_mic_muted'] == true || j['is_mic_muted'] == 1,
        score: int.tryParse('${j['score']}') ?? 0,
      );
}

class CarromRoomState {
  final int roomId;
  final String roomCode;
  final int hostId;
  final String contextType;
  final String? contextRoomId;
  final String modeKey; // 1v1 | 2v2
  final int maxPlayers;
  final String status;
  final int spectatorCount;
  final List<CarromPlayer> players;
  final Map<String, dynamic>? session;

  CarromRoomState({
    required this.roomId,
    required this.roomCode,
    required this.hostId,
    required this.contextType,
    this.contextRoomId,
    required this.modeKey,
    required this.maxPlayers,
    required this.status,
    required this.spectatorCount,
    required this.players,
    this.session,
  });

  List<CarromCoin> get coins {
    final board = session?['board_state'];
    if (board is Map && board['coins'] is List) {
      return (board['coins'] as List).map((e) => CarromCoin.fromJson(Map<String, dynamic>.from(e))).toList();
    }
    return const [];
  }

  String get lastNote {
    final board = session?['board_state'];
    if (board is Map && board['last_note'] != null) {
      return board['last_note'].toString();
    }
    return '';
  }

  int? get currentTurnUserId => session?['current_turn_user_id'] != null ? int.tryParse('${session!['current_turn_user_id']}') : null;
  int? get currentTurnSeat => session?['current_turn_seat'] != null ? int.tryParse('${session!['current_turn_seat']}') : null;
  String get sessionStatus => (session?['status'] ?? status).toString();

  factory CarromRoomState.fromJson(Map<String, dynamic> j) {
    final r = Map<String, dynamic>.from(j['room'] ?? {});
    return CarromRoomState(
      roomId: int.tryParse('${r['id']}') ?? 0,
      roomCode: (r['room_code'] ?? '').toString(),
      hostId: int.tryParse('${r['host_id']}') ?? 0,
      contextType: (r['context_type'] ?? 'video_live').toString(),
      contextRoomId: r['context_room_id']?.toString(),
      modeKey: (r['mode_key'] ?? '1v1').toString(),
      maxPlayers: int.tryParse('${r['max_players']}') ?? 2,
      status: (r['status'] ?? 'waiting').toString(),
      spectatorCount: int.tryParse('${r['spectator_count']}') ?? 0,
      players: (j['players'] is List)
          ? (j['players'] as List).map((e) => CarromPlayer.fromJson(Map<String, dynamic>.from(e))).toList()
          : const [],
      session: j['session'] is Map ? Map<String, dynamic>.from(j['session']) : null,
    );
  }
}
