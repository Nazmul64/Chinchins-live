import 'package:flutter/material.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/theme/app_colors.dart';

class ExploreHeader extends StatelessWidget {
  final int selectedTabIndex;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onSearchTap;
  final VoidCallback onCountryTap;
  final VoidCallback? onRankTap;
  final VoidCallback? onMenuTap;
  final String selectedCountryCode;

  const ExploreHeader({
    super.key,
    required this.selectedTabIndex,
    required this.onTabSelected,
    required this.onSearchTap,
    required this.onCountryTap,
    this.onRankTap,
    this.onMenuTap,
    this.selectedCountryCode = 'ALL',
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: LiveSyncService.instance.appColorsNotifier,
      builder: (context, _, _) {
        final bgColor = LiveSyncService.instance.colorToken('background_color') ?? AppColors.backgroundDark;
        final textPri = LiveSyncService.instance.colorToken('text_primary_color') ?? Colors.white;
        final textSec = LiveSyncService.instance.colorToken('text_primary_color') ?? Colors.white;
        final primary = LiveSyncService.instance.colorToken('primary_color') ?? const Color(0xFFFF2A6D);
        final secondary = LiveSyncService.instance.colorToken('secondary_color') ?? const Color(0xFF9333EA);

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          color: bgColor,
          child: Row(
            children: [
              // Left Tabs: Hot, Live, Party, Match, Reels
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildTabItem(title: 'Hot', index: 0, activeColor: textPri, inactiveColor: textSec, accentStart: primary, accentEnd: secondary),
                      const SizedBox(width: 14),
                      _buildTabItem(title: 'Live', index: 1, activeColor: textPri, inactiveColor: textSec, accentStart: primary, accentEnd: secondary),
                      const SizedBox(width: 14),
                      _buildTabItem(title: 'Party', index: 2, activeColor: textPri, inactiveColor: textSec, accentStart: primary, accentEnd: secondary),
                      const SizedBox(width: 14),
                      _buildTabItem(title: 'Match', index: 3, activeColor: textPri, inactiveColor: textSec, accentStart: primary, accentEnd: secondary),
                      const SizedBox(width: 14),
                      _buildTabItem(title: 'Reels', index: 4, activeColor: textPri, inactiveColor: textSec, accentStart: primary, accentEnd: secondary),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 6),

              // Right Action Icons: Search 🔍, Globe/Country 🌐, Trophy/Rank 🏆
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(Icons.search_rounded, color: textPri, size: 22),
                    onPressed: onSearchTap,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                  ),
                  const SizedBox(width: 2),

                  GestureDetector(
                    onTap: onCountryTap,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: secondary.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.language_rounded, color: Color(0xFFE9D5FF), size: 16),
                          if (selectedCountryCode.isNotEmpty && selectedCountryCode != 'ALL') ...[
                            const SizedBox(width: 3),
                            Text(
                              selectedCountryCode,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                          const SizedBox(width: 2),
                          const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white70, size: 13),
                        ],
                      ),
                    ),
                  ),
                  if (selectedTabIndex == 1 && onRankTap != null) ...[
                    const SizedBox(width: 6),
                    IconButton(
                      icon: Icon(
                        Icons.emoji_events_rounded,
                        color: LiveSyncService.instance.colorToken('accent_gold_color') ?? const Color(0xFFF59E0B),
                        size: 24,
                      ),
                      tooltip: 'Leaderboard & Ranks',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      onPressed: onRankTap,
                    ),
                  ] else
                    const SizedBox(width: 4),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTabItem({
    required String title,
    required int index,
    required Color activeColor,
    required Color inactiveColor,
    required Color accentStart,
    required Color accentEnd,
  }) {
    final isSelected = selectedTabIndex == index;
    return GestureDetector(
      onTap: () => onTabSelected(index),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            title,
            style: TextStyle(
              color: isSelected ? activeColor : inactiveColor,
              fontSize: isSelected ? 19 : 16,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 2.5,
            width: isSelected ? 20 : 0,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [accentStart, accentEnd],
              ),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
  }
}


