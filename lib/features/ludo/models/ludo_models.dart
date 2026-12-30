class LudoRoomInfo {
  final int id;
  final String roomCode;
  final int hostId;
  final String hostName;
  final String? hostAvatar;
  final String? liveRoomId;
  final String roomType;
  final String gameMode; // 1v1, 3p, 4p, 2v2
  final int maxPlayers;
  final int currentPlayers;
  final int spectatorsCount;
  final int turnTimerSeconds;
  final String status;
  final String channel;

  LudoRoomInfo({
    required this.id,
    required this.roomCode,
    required this.hostId,
    this.hostName = 'Host',
    this.hostAvatar,
    this.liveRoomId,
    required this.roomType,
    this.gameMode = '4p',
    required this.maxPlayers,
    required this.currentPlayers,
    this.spectatorsCount = 0,
    this.turnTimerSeconds = 20,
    required this.status,
    required this.channel,
  });

  factory LudoRoomInfo.fromJson(Map<String, dynamic> j) => LudoRoomInfo(
        id: int.tryParse('${j['id']}') ?? 0,
        roomCode: (j['room_code'] ?? '').toString(),
        hostId: int.tryParse('${j['host_id']}') ?? 0,
        hostName: (j['host_name'] ?? 'Host').toString(),
        hostAvatar: j['host_avatar']?.toString(),
        liveRoomId: j['live_room_id']?.toString(),
        roomType: (j['room_type'] ?? 'public').toString(),
        gameMode: (j['game_mode'] ?? '4p').toString(),
        maxPlayers: int.tryParse('${j['max_players']}') ?? 4,
        currentPlayers: int.tryParse('${j['current_players']}') ?? 0,
        spectatorsCount: int.tryParse('${j['spectators_count']}') ?? 0,
        turnTimerSeconds: int.tryParse('${j['turn_timer_seconds']}') ?? 20,
        status: (j['status'] ?? 'waiting').toString(),
        channel: (j['channel'] ?? 'private-ludo.game.${j['id']}').toString(),
      );
}

class LudoPlayerModel {
  final int id;
  final int userId;
  final String username;
  final String? avatarUrl;
  final int coins;
  final String color; // red, green, yellow, blue
  final int order;
  final int? teamId;
  final int score;
  final bool isReady;
  final String status;
  final String connectionStatus;
  final bool isMuted;
  final bool isCameraEnabled;
  final int idleSkips;
  final bool isSurrendered;

  LudoPlayerModel({
    required this.id,
    required this.userId,
    required this.username,
    this.avatarUrl,
    this.coins = 0,
    required this.color,
    required this.order,
    this.teamId,
    this.score = 0,
    required this.isReady,
    required this.status,
    required this.connectionStatus,
    this.isMuted = false,
    this.isCameraEnabled = false,
    this.idleSkips = 0,
    this.isSurrendered = false,
  });

  factory LudoPlayerModel.fromJson(Map<String, dynamic> j) => LudoPlayerModel(
        id: int.tryParse('${j['id']}') ?? 0,
        userId: int.tryParse('${j['user_id']}') ?? 0,
        username: (j['username'] ?? 'Player').toString(),
        avatarUrl: j['avatar_url']?.toString(),
        coins: int.tryParse('${j['coins']}') ?? 0,
        color: (j['player_color'] ?? 'red').toString().toLowerCase(),
        order: int.tryParse('${j['player_order']}') ?? 1,
        teamId: j['team_id'] != null ? int.tryParse('${j['team_id']}') : null,
        score: int.tryParse('${j['score']}') ?? 0,
        isReady: j['is_ready'] == true || j['is_ready'] == 1,
        status: (j['player_status'] ?? 'joined').toString(),
        connectionStatus: (j['connection_status'] ?? 'online').toString(),
        isMuted: j['is_muted'] == true || j['is_muted'] == 1,
        isCameraEnabled: j['is_camera_enabled'] == true || j['is_camera_enabled'] == 1,
        idleSkips: int.tryParse('${j['idle_skips']}') ?? 0,
        isSurrendered: j['is_surrendered'] == true || j['is_surrendered'] == 1,
      );
}

class LudoTokenModel {
  final int id;
  final int playerId;
  final int tokenNumber;
  final int position; // -1 base, 0..50 track, 51..55 home lane, 56 finished
  final String status;

  LudoTokenModel({
    required this.id,
    required this.playerId,
    required this.tokenNumber,
    required this.position,
    required this.status,
  });

  factory LudoTokenModel.fromJson(Map<String, dynamic> j) => LudoTokenModel(
        id: int.tryParse('${j['id']}') ?? 0,
        playerId: int.tryParse('${j['player_id']}') ?? 0,
        tokenNumber: int.tryParse('${j['token_number']}') ?? 1,
        position: int.tryParse('${j['current_position']}') ?? -1,
        status: (j['token_status'] ?? 'base').toString(),
      );
}

class LudoValidMove {
  final int tokenId;
  final int tokenNumber;
  final int fromPosition;
  final int toPosition;
  final String action;

  LudoValidMove({
    required this.tokenId,
    required this.tokenNumber,
    required this.fromPosition,
    required this.toPosition,
    required this.action,
  });

  factory LudoValidMove.fromJson(Map<String, dynamic> j) => LudoValidMove(
        tokenId: int.tryParse('${j['token_id']}') ?? 0,
        tokenNumber: int.tryParse('${j['token_number']}') ?? 1,
        fromPosition: int.tryParse('${j['from_position']}') ?? -1,
        toPosition: int.tryParse('${j['to_position']}') ?? 0,
        action: (j['action'] ?? 'move').toString(),
      );
}

class LudoChatMessageModel {
  final int id;
  final int? userId;
  final String username;
  final String? avatarUrl;
  final String type; // chat, gift, system, quick
  final String message;
  final Map<String, dynamic> meta;

  LudoChatMessageModel({
    required this.id,
    this.userId,
    required this.username,
    this.avatarUrl,
    required this.type,
    required this.message,
    this.meta = const {},
  });

  factory LudoChatMessageModel.fromJson(Map<String, dynamic> j) => LudoChatMessageModel(
        id: int.tryParse('${j['id']}') ?? 0,
        userId: j['user_id'] != null ? int.tryParse('${j['user_id']}') : null,
        username: (j['username'] ?? 'System').toString(),
        avatarUrl: j['avatar_url']?.toString(),
        type: (j['type'] ?? 'chat').toString(),
        message: (j['message'] ?? '').toString(),
        meta: j['meta'] is Map ? Map<String, dynamic>.from(j['meta']) : const {},
      );
}

class LudoResultModel {
  final int playerId;
  final int userId;
  final String username;
  final String? avatarUrl;
  final int finalRank;
  final int totalMoves;
  final int capturedTokens;
  final int matchDuration;
  final int xpAwarded;
  final String resultStatus;

  LudoResultModel({
    required this.playerId,
    required this.userId,
    required this.username,
    this.avatarUrl,
    required this.finalRank,
    required this.totalMoves,
    required this.capturedTokens,
    required this.matchDuration,
    required this.xpAwarded,
    required this.resultStatus,
  });

  factory LudoResultModel.fromJson(Map<String, dynamic> j) => LudoResultModel(
        playerId: int.tryParse('${j['player_id']}') ?? 0,
        userId: int.tryParse('${j['user_id']}') ?? 0,
        username: (j['username'] ?? 'Player').toString(),
        avatarUrl: j['avatar_url']?.toString(),
        finalRank: int.tryParse('${j['final_rank']}') ?? 1,
        totalMoves: int.tryParse('${j['total_moves']}') ?? 0,
        capturedTokens: int.tryParse('${j['captured_tokens']}') ?? 0,
        matchDuration: int.tryParse('${j['match_duration']}') ?? 0,
        xpAwarded: int.tryParse('${j['xp_awarded']}') ?? 0,
        resultStatus: (j['result_status'] ?? 'completed').toString(),
      );
}

class LudoMatchModel {
  final int id;
  final int matchNumber;
  final String? gameCode;
  final String gameMode;
  final int stateVersion;
  final int? currentTurnPlayerId;
  final int? currentTurnUserId;
  final String? currentTurnColor;
  final int currentTurnNumber;
  final int turnSecondsRemaining;
  final int? lastDiceValue;
  final bool awaitingMove;
  final String status;
  final int? winnerId;
  final int? winningTeam;
  final Map<String, int>? teamScores;
  final int totalGiftsCoins;
  final List<LudoValidMove> validMoves;
  final List<LudoTokenModel> tokens;
  final List<LudoResultModel> results;

  LudoMatchModel({
    required this.id,
    required this.matchNumber,
    this.gameCode,
    this.gameMode = '4p',
    this.stateVersion = 1,
    this.currentTurnPlayerId,
    this.currentTurnUserId,
    this.currentTurnColor,
    required this.currentTurnNumber,
    this.turnSecondsRemaining = 20,
    this.lastDiceValue,
    required this.awaitingMove,
    required this.status,
    this.winnerId,
    this.winningTeam,
    this.teamScores,
    this.totalGiftsCoins = 0,
    required this.validMoves,
    required this.tokens,
    required this.results,
  });

  factory LudoMatchModel.fromJson(Map<String, dynamic> j) => LudoMatchModel(
        id: int.tryParse('${j['id']}') ?? 0,
        matchNumber: int.tryParse('${j['match_number']}') ?? 1,
        gameCode: j['game_code']?.toString(),
        gameMode: (j['game_mode'] ?? '4p').toString(),
        stateVersion: int.tryParse('${j['state_version']}') ?? 1,
        currentTurnPlayerId: j['current_turn_player_id'] != null ? int.tryParse('${j['current_turn_player_id']}') : null,
        currentTurnUserId: j['current_turn_user_id'] != null ? int.tryParse('${j['current_turn_user_id']}') : null,
        currentTurnColor: j['current_turn_color']?.toString(),
        currentTurnNumber: int.tryParse('${j['current_turn_number']}') ?? 1,
        turnSecondsRemaining: int.tryParse('${j['turn_seconds_remaining']}') ?? 0,
        lastDiceValue: j['last_dice_value'] != null ? int.tryParse('${j['last_dice_value']}') : null,
        awaitingMove: j['awaiting_move'] == true || j['awaiting_move'] == 1,
        status: (j['match_status'] ?? 'playing').toString(),
        winnerId: j['winner_id'] != null ? int.tryParse('${j['winner_id']}') : null,
        winningTeam: j['winning_team'] != null ? int.tryParse('${j['winning_team']}') : null,
        teamScores: j['team_scores'] is Map
            ? (j['team_scores'] as Map).map((k, v) => MapEntry(k.toString(), int.tryParse('$v') ?? 0))
            : null,
        totalGiftsCoins: int.tryParse('${j['total_gifts_coins']}') ?? 0,
        validMoves: (j['valid_moves'] is List)
            ? (j['valid_moves'] as List).map((e) => LudoValidMove.fromJson(Map<String, dynamic>.from(e))).toList()
            : const [],
        tokens: (j['tokens'] is List)
            ? (j['tokens'] as List).map((e) => LudoTokenModel.fromJson(Map<String, dynamic>.from(e))).toList()
            : const [],
        results: (j['results'] is List)
            ? (j['results'] as List).map((e) => LudoResultModel.fromJson(Map<String, dynamic>.from(e))).toList()
            : const [],
      );
}

class LudoRoomState {
  final LudoRoomInfo room;
  final Map<String, dynamic> rules;
  final List<LudoPlayerModel> players;
  final List<LudoChatMessageModel> messages;
  final LudoMatchModel? match;

  LudoRoomState({
    required this.room,
    required this.rules,
    required this.players,
    this.messages = const [],
    this.match,
  });

  factory LudoRoomState.fromJson(Map<String, dynamic> j) => LudoRoomState(
        room: LudoRoomInfo.fromJson(Map<String, dynamic>.from(j['room'] ?? {})),
        rules: j['rules'] is Map ? Map<String, dynamic>.from(j['rules']) : const {},
        players: (j['players'] is List)
            ? (j['players'] as List).map((e) => LudoPlayerModel.fromJson(Map<String, dynamic>.from(e))).toList()
            : const [],
        messages: (j['messages'] is List)
            ? (j['messages'] as List).map((e) => LudoChatMessageModel.fromJson(Map<String, dynamic>.from(e))).toList()
            : const [],
        match: j['match'] is Map ? LudoMatchModel.fromJson(Map<String, dynamic>.from(j['match'])) : null,
      );
}
