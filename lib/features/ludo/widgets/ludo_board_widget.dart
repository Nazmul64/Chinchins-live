import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/ludo_models.dart';

/// Reusable 15x15 Wooden-Framed Classic Ludo Board with Smooth Token Animation,
/// 90° Rotation Support (upright pawns), Pulsing Valid-Move Rings, and ×2 Stack Badges.
class LudoBoardWidget extends StatelessWidget {
  final List<LudoPlayerModel> players;
  final List<LudoTokenModel> tokens;
  final Set<int> movableTokenIds;
  final int quarterTurns;
  final ValueChanged<LudoTokenModel>? onTokenTap;

  const LudoBoardWidget({
    super.key,
    required this.players,
    required this.tokens,
    required this.movableTokenIds,
    this.quarterTurns = 0,
    this.onTokenTap,
  });

  static const Map<String, Color> colorMap = {
    'red': Color(0xFFE52629),
    'green': Color(0xFF008C45),
    'yellow': Color(0xFFF6B90E),
    'blue': Color(0xFF1864D8),
  };

  static const Map<String, int> colorOffsets = {
    'red': 0,
    'green': 13,
    'yellow': 26,
    'blue': 39,
  };

  static const List<List<int>> mainTrack = [
    [6, 1], [6, 2], [6, 3], [6, 4], [6, 5],
    [5, 6], [4, 6], [3, 6], [2, 6], [1, 6], [0, 6],
    [0, 7],
    [0, 8], [1, 8], [2, 8], [3, 8], [4, 8], [5, 8],
    [6, 9], [6, 10], [6, 11], [6, 12], [6, 13], [6, 14],
    [7, 14],
    [8, 14], [8, 13], [8, 12], [8, 11], [8, 10], [8, 9],
    [9, 8], [10, 8], [11, 8], [12, 8], [13, 8], [14, 8],
    [14, 7],
    [14, 6], [13, 6], [12, 6], [11, 6], [10, 6], [9, 6],
    [8, 5], [8, 4], [8, 3], [8, 2], [8, 1], [8, 0],
    [7, 0],
    [6, 0],
  ];

  static const Map<String, List<List<int>>> homeStretch = {
    'red': [[7, 1], [7, 2], [7, 3], [7, 4], [7, 5]],
    'green': [[1, 7], [2, 7], [3, 7], [4, 7], [5, 7]],
    'yellow': [[7, 13], [7, 12], [7, 11], [7, 10], [7, 9]],
    'blue': [[13, 7], [12, 7], [11, 7], [10, 7], [9, 7]],
  };

  static const Map<String, List<List<double>>> baseSlots = {
    'red': [[1.95, 1.95], [1.95, 4.05], [4.05, 1.95], [4.05, 4.05]],
    'green': [[1.95, 10.95], [1.95, 13.05], [4.05, 10.95], [4.05, 13.05]],
    'yellow': [[10.95, 10.95], [10.95, 13.05], [13.05, 10.95], [13.05, 13.05]],
    'blue': [[10.95, 1.95], [10.95, 4.05], [13.05, 1.95], [13.05, 4.05]],
  };

  static const Map<String, List<List<double>>> homeFinishSlots = {
    'red': [[7.15, 6.45], [7.55, 6.45], [7.85, 6.45], [7.50, 6.75]],
    'green': [[6.45, 7.15], [6.45, 7.55], [6.45, 7.85], [6.75, 7.50]],
    'yellow': [[7.15, 8.55], [7.55, 8.55], [7.85, 8.55], [7.50, 8.25]],
    'blue': [[8.55, 7.15], [8.55, 7.55], [8.55, 7.85], [8.25, 7.50]],
  };

  Offset _tokenGridCoord(String color, int tokenNumber, int pos) {
    final idx = (tokenNumber - 1).clamp(0, 3);
    if (pos == -1) {
      final slot = (baseSlots[color] ?? baseSlots['red']!)[idx];
      return Offset(slot[1], slot[0]); // (col, row)
    }
    if (pos >= 0 && pos <= 50) {
      final offset = colorOffsets[color] ?? 0;
      final cell = mainTrack[(offset + pos) % 52];
      return Offset(cell[1] + 0.5, cell[0] + 0.5);
    }
    if (pos >= 51 && pos <= 55) {
      final cell = (homeStretch[color] ?? homeStretch['red']!)[pos - 51];
      return Offset(cell[1] + 0.5, cell[0] + 0.5);
    }
    final slot = (homeFinishSlots[color] ?? homeFinishSlots['red']!)[idx];
    return Offset(slot[1], slot[0]);
  }

  @override
  Widget build(BuildContext context) {
    final playerById = {for (final p in players) p.id: p};

    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFC28748), Color(0xFF7B461B), Color(0xFF9B6029)],
          ),
          border: Border.all(color: const Color(0xFF4E280D), width: 2),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.55), blurRadius: 18, offset: const Offset(0, 10)),
          ],
        ),
        child: Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            color: const Color(0xFFE7C26B),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: AnimatedRotation(
              turns: quarterTurns * 0.25,
              duration: const Duration(milliseconds: 380),
              curve: Curves.easeOutBack,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = constraints.maxWidth;
                  final cell = size / 15.0;

                  // Group same-cell stacks for ×2 badges
                  final Map<String, List<int>> stackCounts = {};
                  for (final t in tokens) {
                    if (t.position >= 0 && t.position <= 55) {
                      final color = playerById[t.playerId]?.color ?? 'red';
                      final c = _tokenGridCoord(color, t.tokenNumber, t.position);
                      final key = '${t.playerId}:${c.dx.toStringAsFixed(1)},${c.dy.toStringAsFixed(1)}';
                      stackCounts.putIfAbsent(key, () => []).add(t.id);
                    }
                  }

                  return Stack(
                    children: [
                      CustomPaint(
                        size: Size(size, size),
                        painter: _LudoBoardPainter(),
                      ),
                      ...tokens.map((t) {
                        final player = playerById[t.playerId];
                        final colorKey = player?.color ?? 'red';
                        final col = colorMap[colorKey] ?? const Color(0xFFE52629);
                        final grid = _tokenGridCoord(colorKey, t.tokenNumber, t.position);
                        final isMovable = movableTokenIds.contains(t.id);
                        final stackKey = '${t.playerId}:${grid.dx.toStringAsFixed(1)},${grid.dy.toStringAsFixed(1)}';
                        final stackList = stackCounts[stackKey] ?? [t.id];
                        final showStack = stackList.length > 1 && stackList.last == t.id;
                        final tokenSize = t.position == -1 ? cell * 1.15 : cell * 0.92;

                        return AnimatedPositioned(
                          key: ValueKey('tk_${t.id}'),
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          left: grid.dx * cell - tokenSize / 2,
                          top: grid.dy * cell - tokenSize / 2,
                          width: tokenSize,
                          height: tokenSize,
                          child: AnimatedRotation(
                            turns: -quarterTurns * 0.25,
                            duration: const Duration(milliseconds: 380),
                            child: GestureDetector(
                              onTap: isMovable ? () => onTokenTap?.call(t) : null,
                              child: Stack(
                                clipBehavior: Clip.none,
                                alignment: Alignment.center,
                                children: [
                                  if (isMovable)
                                    Container(
                                      width: tokenSize * 1.2,
                                      height: tokenSize * 1.2,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(color: const Color(0xFFFFE047), width: 2.8),
                                        boxShadow: [
                                          BoxShadow(color: const Color(0xFFFFD000).withValues(alpha: 0.75), blurRadius: 10),
                                        ],
                                      ),
                                    ),
                                  Container(
                                    width: tokenSize * 0.84,
                                    height: tokenSize * 0.84,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: RadialGradient(
                                        center: const Alignment(-0.3, -0.35),
                                        colors: [Colors.white.withValues(alpha: 0.85), col, col.withValues(alpha: 0.85)],
                                        stops: const [0.0, 0.35, 1.0],
                                      ),
                                      border: Border.all(color: Colors.white, width: 2),
                                      boxShadow: [
                                        BoxShadow(color: Colors.black.withValues(alpha: 0.48), blurRadius: 4, offset: const Offset(0, 2)),
                                      ],
                                    ),
                                  ),
                                  if (showStack)
                                    Positioned(
                                      top: -4,
                                      right: -4,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0F172A),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: Colors.white, width: 1.2),
                                        ),
                                        child: Text(
                                          '×${stackList.length}',
                                          style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w900),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LudoBoardPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.width / 15.0;
    final bgPaint = Paint()..color = const Color(0xFFFFF8E3);
    canvas.drawRect(Offset.zero & size, bgPaint);

    final borderPaint = Paint()
      ..color = const Color(0xFF7C5C36)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;

    // Draw track & colored lanes
    for (int r = 0; r < 15; r++) {
      for (int col = 0; col < 15; col++) {
        final inYard = (r < 6 && col < 6) || (r < 6 && col > 8) || (r > 8 && col > 8) || (r > 8 && col < 6);
        final inCenter = r >= 6 && r <= 8 && col >= 6 && col <= 8;
        if (inYard || inCenter) continue;

        Color fill = const Color(0xFFFFF8E3);
        if (r == 6 && col == 1) fill = const Color(0xFFE52629);
        else if (r == 1 && col == 8) fill = const Color(0xFF008C45);
        else if (r == 8 && col == 13) fill = const Color(0xFFF6B90E);
        else if (r == 13 && col == 6) fill = const Color(0xFF1864D8);
        else if (r == 7 && col >= 1 && col <= 5) fill = const Color(0xFFE52629);
        else if (col == 7 && r >= 1 && r <= 5) fill = const Color(0xFF008C45);
        else if (r == 7 && col >= 9 && col <= 13) fill = const Color(0xFFF6B90E);
        else if (col == 7 && r >= 9 && r <= 13) fill = const Color(0xFF1864D8);

        final rect = Rect.fromLTWH(col * c, r * c, c, c);
        canvas.drawRect(rect, Paint()..color = fill);
        canvas.drawRect(rect, borderPaint);
      }
    }

    // 8 Safe Star Markers
    void drawStar(int r, int col, Color fillColor) {
      final center = Offset(col * c + c / 2, r * c + c / 2);
      final path = Path();
      for (int i = 0; i < 10; i++) {
        final angle = (math.pi / 5) * i - math.pi / 2;
        final radius = i.isEven ? c * 0.34 : c * 0.15;
        final pt = Offset(center.dx + math.cos(angle) * radius, center.dy + math.sin(angle) * radius);
        if (i == 0) path.moveTo(pt.dx, pt.dy); else path.lineTo(pt.dx, pt.dy);
      }
      path.close();
      canvas.drawPath(path, Paint()..color = fillColor);
    }

    drawStar(6, 1, Colors.white);
    drawStar(1, 8, Colors.white);
    drawStar(8, 13, Colors.white);
    drawStar(13, 6, Colors.white);
    drawStar(2, 6, const Color(0xFFFFC107));
    drawStar(6, 12, const Color(0xFFFFC107));
    drawStar(12, 8, const Color(0xFFFFC107));
    drawStar(8, 2, const Color(0xFFFFC107));

    // 4 Home Yards
    void drawYard(double x, double y, Color color, List<List<double>> slots) {
      final outer = Rect.fromLTWH(x, y, 6 * c, 6 * c);
      canvas.drawRect(outer, Paint()..color = color);
      canvas.drawRect(outer, borderPaint);
      final inner = Rect.fromLTWH(x + 0.65 * c, y + 0.65 * c, 4.7 * c, 4.7 * c);
      canvas.drawRRect(RRect.fromRectAndRadius(inner, Radius.circular(c * 0.25)), Paint()..color = const Color(0xFFFFF9E8));
      for (final s in slots) {
        final center = Offset(s[1] * c, s[0] * c);
        canvas.drawCircle(center, c * 0.72, Paint()..color = const Color(0xFFFFFDF6));
        canvas.drawCircle(center, c * 0.72, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 2.4);
      }
    }

    drawYard(0, 0, const Color(0xFFE52629), LudoBoardWidget.baseSlots['red']!);
    drawYard(9 * c, 0, const Color(0xFF008C45), LudoBoardWidget.baseSlots['green']!);
    drawYard(9 * c, 9 * c, const Color(0xFFF6B90E), LudoBoardWidget.baseSlots['yellow']!);
    drawYard(0, 9 * c, const Color(0xFF1864D8), LudoBoardWidget.baseSlots['blue']!);

    // Center 4-color Finish Triangles + Star Emblem
    final mid = Offset(7.5 * c, 7.5 * c);
    void drawTri(Offset a, Offset b, Color color) {
      final p = Path()..moveTo(a.dx, a.dy)..lineTo(b.dx, b.dy)..lineTo(mid.dx, mid.dy)..close();
      canvas.drawPath(p, Paint()..color = color);
      canvas.drawPath(p, borderPaint);
    }
    drawTri(Offset(6 * c, 6 * c), Offset(6 * c, 9 * c), const Color(0xFFE52629));
    drawTri(Offset(6 * c, 6 * c), Offset(9 * c, 6 * c), const Color(0xFF008C45));
    drawTri(Offset(9 * c, 6 * c), Offset(9 * c, 9 * c), const Color(0xFFF6B90E));
    drawTri(Offset(6 * c, 9 * c), Offset(9 * c, 9 * c), const Color(0xFF1864D8));

    canvas.drawCircle(mid, c * 0.62, Paint()..color = const Color(0xFF4F2B0D));
    canvas.drawCircle(mid, c * 0.50, Paint()..color = const Color(0xFFFFF4CF));
    drawStar(7, 7, const Color(0xFFD48912));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
