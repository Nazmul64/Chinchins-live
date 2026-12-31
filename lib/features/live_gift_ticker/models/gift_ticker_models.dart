import 'package:flutter/material.dart';

class GiftTickerSettingsModel {
  final bool enabled;
  final String position;
  final String backgroundType;
  final String backgroundValue;
  final String? bannerMediaUrl;
  final String? pkBattleMediaUrl;
  final String pkLeftColor;
  final String pkRightColor;
  final bool pkShowEmblem;
  final double pkEmblemWidthPercent;
  final double pkEmblemHeight;
  final double pkAvatarSize;
  final String borderColor;
  final double borderWidth;
  final double borderRadius;
  final String textColor;
  final String usernameColor;
  final String giftNameColor;
  final double bannerHeight;
  final double bannerWidthPercent;
  final double tickerAvatarSize;
  final int displayDurationMs;
  final int queueLimit;
  final bool comboEnabled;
  final int comboWindowMs;
  final String animationType;
  final bool showGoButton;

  const GiftTickerSettingsModel({
    this.enabled = true,
    this.position = 'below_header',
    this.backgroundType = 'video',
    this.backgroundValue = 'linear-gradient(90deg, #7c0a1e, #c21833, #5c0716)',
    this.bannerMediaUrl,
    this.pkBattleMediaUrl,
    this.pkLeftColor = '#E11D48',
    this.pkRightColor = '#2563EB',
    this.pkShowEmblem = true,
    this.pkEmblemWidthPercent = 92,
    this.pkEmblemHeight = 210,
    this.pkAvatarSize = 48,
    this.borderColor = '#F5C451',
    this.borderWidth = 1.5,
    this.borderRadius = 24,
    this.textColor = '#FFFFFF',
    this.usernameColor = '#FFE47A',
    this.giftNameColor = '#FFFFFF',
    this.bannerHeight = 46,
    this.bannerWidthPercent = 96,
    this.tickerAvatarSize = 26,
    this.displayDurationMs = 4500,
    this.queueLimit = 20,
    this.comboEnabled = true,
    this.comboWindowMs = 3500,
    this.animationType = 'slide_left',
    this.showGoButton = true,
  });

  factory GiftTickerSettingsModel.fromJson(Map<String, dynamic> json) {
    return GiftTickerSettingsModel(
      enabled: json['enabled'] == true || json['enabled'] == 1,
      position: (json['position'] ?? 'below_header').toString(),
      backgroundType: (json['background_type'] ?? 'video').toString(),
      backgroundValue: (json['background_value'] ?? 'linear-gradient(90deg, #7c0a1e, #c21833, #5c0716)').toString(),
      bannerMediaUrl: json['banner_media_url']?.toString(),
      pkBattleMediaUrl: json['pk_battle_media_url']?.toString(),
      pkLeftColor: (json['pk_left_color'] ?? '#E11D48').toString(),
      pkRightColor: (json['pk_right_color'] ?? '#2563EB').toString(),
      pkShowEmblem: json['pk_show_emblem'] != false && json['pk_show_emblem'] != 0,
      pkEmblemWidthPercent: (json['pk_emblem_width_percent'] is num) ? (json['pk_emblem_width_percent'] as num).toDouble() : 92,
      pkEmblemHeight: (json['pk_emblem_height'] is num) ? (json['pk_emblem_height'] as num).toDouble() : 210,
      pkAvatarSize: (json['pk_avatar_size'] is num) ? (json['pk_avatar_size'] as num).toDouble() : 48,
      borderColor: (json['border_color'] ?? '#F5C451').toString(),
      borderWidth: (json['border_width'] is num) ? (json['border_width'] as num).toDouble() : 1.5,
      borderRadius: (json['border_radius'] is num) ? (json['border_radius'] as num).toDouble() : 24,
      textColor: (json['text_color'] ?? '#FFFFFF').toString(),
      usernameColor: (json['username_color'] ?? '#FFE47A').toString(),
      giftNameColor: (json['gift_name_color'] ?? '#FFFFFF').toString(),
      bannerHeight: (json['banner_height'] is num) ? (json['banner_height'] as num).toDouble() : 46,
      bannerWidthPercent: (json['banner_width_percent'] is num) ? (json['banner_width_percent'] as num).toDouble() : 96,
      tickerAvatarSize: (json['ticker_avatar_size'] is num) ? (json['ticker_avatar_size'] as num).toDouble() : 26,
      displayDurationMs: (json['display_duration_ms'] is num) ? (json['display_duration_ms'] as num).toInt() : 4500,
      queueLimit: (json['queue_limit'] is num) ? (json['queue_limit'] as num).toInt() : 20,
      comboEnabled: json['combo_enabled'] != false && json['combo_enabled'] != 0,
      comboWindowMs: (json['combo_window_ms'] is num) ? (json['combo_window_ms'] as num).toInt() : 3500,
      animationType: (json['animation_type'] ?? 'slide_left').toString(),
      showGoButton: json['show_go_button'] != false && json['show_go_button'] != 0,
    );
  }

  static Color parseHex(String hex, Color fallback) {
    try {
      final clean = hex.trim().replaceFirst('#', '');
      if (clean.length == 6) {
        return Color(int.parse('FF$clean', radix: 16));
      }
      if (clean.length == 8) {
        return Color(int.parse(clean, radix: 16));
      }
    } catch (_) {}
    return fallback;
  }

  List<Color> parsedGradientColors() {
    final matches = RegExp(r'#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})').allMatches(backgroundValue);
    final colors = matches.map((m) => parseHex(m.group(0)!, const Color(0xFF8B0D24))).toList();
    if (colors.length >= 2) return colors;
    if (colors.length == 1) return [colors.first, colors.first.withValues(alpha: 0.85)];
    return const [Color(0xFF7C0A1E), Color(0xFFC21833), Color(0xFF5C0716)];
  }
}

class GiftTickerEventModel {
  final String transactionUuid;
  final String roomId;
  final String? targetRoomId;
  final String senderId;
  final String senderUsername;
  final String? senderAvatar;
  final int senderLevel;
  final String receiverUsername;
  final String? receiverAvatar;
  final String giftId;
  final String giftName;
  final String? giftImage;
  final int quantity;
  final int totalCost;
  final DateTime createdAt;

  const GiftTickerEventModel({
    required this.transactionUuid,
    required this.roomId,
    this.targetRoomId,
    required this.senderId,
    required this.senderUsername,
    this.senderAvatar,
    this.senderLevel = 1,
    required this.receiverUsername,
    this.receiverAvatar,
    required this.giftId,
    required this.giftName,
    this.giftImage,
    required this.quantity,
    this.totalCost = 0,
    required this.createdAt,
  });

  GiftTickerEventModel copyWith({int? quantity, int? totalCost, DateTime? createdAt}) {
    return GiftTickerEventModel(
      transactionUuid: transactionUuid,
      roomId: roomId,
      targetRoomId: targetRoomId,
      senderId: senderId,
      senderUsername: senderUsername,
      senderAvatar: senderAvatar,
      senderLevel: senderLevel,
      receiverUsername: receiverUsername,
      receiverAvatar: receiverAvatar,
      giftId: giftId,
      giftName: giftName,
      giftImage: giftImage,
      quantity: quantity ?? this.quantity,
      totalCost: totalCost ?? this.totalCost,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  /// Parses both the new v1 LiveGiftSent schema and legacy Reverb gift payloads.
  factory GiftTickerEventModel.fromDynamic(Map<String, dynamic> data, {String fallbackRoomId = ''}) {
    final sender = data['sender'] is Map ? Map<String, dynamic>.from(data['sender']) : const <String, dynamic>{};
    final receiver = data['receiver'] is Map ? Map<String, dynamic>.from(data['receiver']) : const <String, dynamic>{};
    final gift = data['gift'] is Map
        ? Map<String, dynamic>.from(data['gift'])
        : (data['gift_data'] is Map ? Map<String, dynamic>.from(data['gift_data']) : const <String, dynamic>{});

    final txUuid = (data['transaction_uuid'] ??
            data['id'] ??
            '${sender['id'] ?? data['sender_id'] ?? ''}_${gift['id'] ?? data['gift_id'] ?? ''}_${DateTime.now().millisecondsSinceEpoch}')
        .toString();

    final qty = _toInt(gift['quantity'] ?? data['quantity'] ?? data['count'] ?? data['gift_count'], 1);
    final total = _toInt(gift['total_cost'] ?? data['total_coins'] ?? data['coins'] ?? gift['price'], 0);

    return GiftTickerEventModel(
      transactionUuid: txUuid,
      roomId: (data['room_id'] ?? fallbackRoomId).toString(),
      targetRoomId: data['target_room_id']?.toString(),
      senderId: (sender['id'] ?? data['sender_id'] ?? '0').toString(),
      senderUsername: (sender['username'] ?? sender['name'] ?? data['sender_name'] ?? 'Viewer').toString(),
      senderAvatar: (sender['avatar'] ?? data['sender_avatar'])?.toString(),
      senderLevel: _toInt(sender['level'] ?? data['sender_level'], 1),
      receiverUsername: (receiver['username'] ?? receiver['name'] ?? data['receiver_name'] ?? data['host_name'] ?? '').toString(),
      receiverAvatar: (receiver['avatar'] ?? data['receiver_avatar'])?.toString(),
      giftId: (gift['id'] ?? data['gift_id'] ?? '0').toString(),
      giftName: (gift['name'] ?? data['gift_name'] ?? 'Gift').toString(),
      giftImage: (gift['image'] ?? gift['icon_url'] ?? data['gift_icon'] ?? data['image_url'])?.toString(),
      quantity: qty < 1 ? 1 : qty,
      totalCost: total,
      createdAt: DateTime.tryParse((data['created_at'] ?? '').toString()) ?? DateTime.now(),
    );
  }

  static int _toInt(dynamic v, int fallback) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? fallback;
  }
}
