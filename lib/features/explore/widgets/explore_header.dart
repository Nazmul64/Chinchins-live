import 'package:flutter/material.dart';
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: AppColors.backgroundDark,
      child: Row(
        children: [
          // Left Tabs: Hot, Live, Party, Match matching Screenshot 1 & 2
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildTabItem(title: 'Hot', index: 0),
                  const SizedBox(width: 14),
                  _buildTabItem(title: 'Live', index: 1),
                  const SizedBox(width: 14),
                  _buildTabItem(title: 'Party', index: 2),
                  const SizedBox(width: 14),
                  _buildTabItem(title: 'Match', index: 3),
                  const SizedBox(width: 14),
                  _buildTabItem(title: 'Reels', index: 4),
                ],
              ),
            ),
          ),

          const SizedBox(width: 6),

          // Right Action Icons: Search 🔍, Globe/Country 🌐, Trophy/Rank 🏆 (Screenshot 1 & 2)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Search Icon 🔍
              IconButton(
                icon: const Icon(Icons.search_rounded, color: Colors.white, size: 22),
                onPressed: onSearchTap,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              ),
              const SizedBox(width: 2),

              // Globe / Country Selector 🌐 (Screenshot 1)
              GestureDetector(
                onTap: onCountryTap,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6B21A8).withValues(alpha: 0.6),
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
              // 🏆 Trophy / Leaderboard Icon: Visible ONLY on Live Tab (index 1), hidden on Hot and other tabs
              if (selectedTabIndex == 1 && onRankTap != null) ...[
                const SizedBox(width: 6),
                IconButton(
                  icon: const Icon(Icons.emoji_events_rounded, color: Color(0xFFF59E0B), size: 24),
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
  }

  Widget _buildTabItem({required String title, required int index}) {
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
              color: isSelected ? Colors.white : AppColors.textMuted,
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
              gradient: const LinearGradient(
                colors: [Color(0xFFFF2A6D), Color(0xFF9333EA)],
              ),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
  }
}


