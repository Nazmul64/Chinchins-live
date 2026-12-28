import 'package:flutter/material.dart';
import '../../../core/models/model_profile.dart';
import 'live_room_screen.dart';

/// Vertical Swipe Live Room Navigation (TikTok/Bigo style PageView.builder).
/// Keeps one active LiveRoomScreen mounted per page so RTC & Reverb resources
/// are cleanly released when swiping to the next active live room.
class LiveSwipeFeedScreen extends StatefulWidget {
  final List<Map<String, dynamic>> rooms;
  final int initialIndex;

  const LiveSwipeFeedScreen({
    super.key,
    required this.rooms,
    this.initialIndex = 0,
  });

  @override
  State<LiveSwipeFeedScreen> createState() => _LiveSwipeFeedScreenState();
}

class _LiveSwipeFeedScreenState extends State<LiveSwipeFeedScreen> {
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(
      initialPage: widget.initialIndex.clamp(0, widget.rooms.isEmpty ? 0 : widget.rooms.length - 1),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.rooms.isEmpty) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Text('No active live rooms', style: TextStyle(color: Colors.white70)),
        ),
      );
    }

    return PageView.builder(
      controller: _pageController,
      scrollDirection: Axis.vertical,
      itemCount: widget.rooms.length,
      itemBuilder: (context, index) {
        final room = widget.rooms[index];
        final hostMap = room['host'] is Map
            ? Map<String, dynamic>.from(room['host'] as Map)
            : <String, dynamic>{
                'id': room['host_id'] ?? room['user_id'] ?? '0',
                'name': room['host_name'] ?? room['title'] ?? 'Live Host',
                'avatar_url': room['host_avatar'] ?? room['thumbnail'] ?? '',
                'level': room['host_level'] ?? 1,
                'video_call_rate': room['video_call_rate'] ?? 1800,
              };
        final hostProfile = ModelProfile.fromJson(hostMap);
        final liveId = room['id'] ?? room['live_id'];
        final channel = room['channel_name']?.toString();

        return LiveRoomScreen(
          key: ValueKey('live_room_${liveId ?? index}'),
          host: hostProfile,
          liveId: liveId,
          channelName: channel,
          title: room['title']?.toString(),
          isHost: false,
          initialSessionData: room,
        );
      },
    );
  }
}
