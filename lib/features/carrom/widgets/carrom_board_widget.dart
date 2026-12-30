import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/carrom_models.dart';

/// Interactive Wooden Carrom Board (1000x1000 server coordinate space)
/// Supports drag-to-aim pull-back gesture, dotted guide trajectory, 19 coins + striker.
class CarromBoardWidget extends StatefulWidget {
  final List<CarromCoin> coins;
  final double strikerX;
  final double strikerY;
  final bool canAim;
  final void Function(double aimX, double aimY, double power) onAimChanged;
  final void Function(double aimX, double aimY, double power) onReleaseShoot;

  const CarromBoardWidget({
    super.key,
    required this.coins,
    required this.strikerX,
    required this.strikerY,
    required this.canAim,
    required this.onAimChanged,
    required this.onReleaseShoot,
  });

  @override
  State<CarromBoardWidget> createState() => _CarromBoardWidgetState();
}

class _CarromBoardWidgetState extends State<CarromBoardWidget> {
  Offset? _dragBoardPos;
  double _aimX = 0;
  double _aimY = -1;
  double _power = 0.65;

  Offset _toBoard(Offset local, double size) =>
      Offset((local.dx / size * 1000).clamp(0, 1000), (local.dy / size * 1000).clamp(0, 1000));

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF7A4420), Color(0xFF47240E), Color(0xFF643517)],
          ),
          border: Border.all(color: const Color(0xFF2B1407), width: 2.5),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.6), blurRadius: 20, offset: const Offset(0, 10)),
          ],
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.maxWidth;
            return GestureDetector(
              onPanStart: widget.canAim
                  ? (d) {
                      setState(() => _dragBoardPos = _toBoard(d.localPosition, size));
                    }
                  : null,
              onPanUpdate: widget.canAim
                  ? (d) {
                      final p = _toBoard(d.localPosition, size);
                      final dx = widget.strikerX - p.dx;
                      final dy = widget.strikerY - p.dy;
                      final len = math.sqrt(dx * dx + dy * dy);
                      if (len > 20) {
                        final pwr = (len / 260).clamp(0.12, 1.0);
                        setState(() {
                          _dragBoardPos = p;
                          _aimX = dx / len;
                          _aimY = dy / len;
                          _power = pwr;
                        });
                        widget.onAimChanged(_aimX, _aimY, _power);
                      }
                    }
                  : null,
              onPanEnd: widget.canAim
                  ? (_) {
                      final hadDrag = _dragBoardPos != null;
                      setState(() => _dragBoardPos = null);
                      if (hadDrag) {
                        widget.onReleaseShoot(_aimX, _aimY, _power);
                      }
                    }
                  : null,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: CustomPaint(
                  size: Size(size, size),
                  painter: _CarromPainter(
                    coins: widget.coins,
                    strikerX: widget.strikerX,
                    strikerY: widget.strikerY,
                    canAim: widget.canAim,
                    aimX: _aimX,
                    aimY: _aimY,
                    power: _power,
                    dragPos: _dragBoardPos,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _CarromPainter extends CustomPainter {
  final List<CarromCoin> coins;
  final double strikerX;
  final double strikerY;
  final bool canAim;
  final double aimX;
  final double aimY;
  final double power;
  final Offset? dragPos;

  _CarromPainter({
    required this.coins,
    required this.strikerX,
    required this.strikerY,
    required this.canAim,
    required this.aimX,
    required this.aimY,
    required this.power,
    this.dragPos,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 1000.0;
    Offset pt(double x, double y) => Offset(x * s, y * s);

    // Board plywood surface
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFE9C486));

    // Subtle wood grain
    final grain = Paint()..color = const Color(0x1AC8964E);
    for (double x = 20; x < 1000; x += 38) {
      canvas.drawRect(Rect.fromLTWH(x * s, 0, 5 * s, size.height), grain);
    }

    // 4 Corner Pockets
    for (final p in const [[38.0, 38.0], [962.0, 38.0], [38.0, 962.0], [962.0, 962.0]]) {
      canvas.drawCircle(pt(p[0], p[1]), 47 * s, Paint()..color = const Color(0xFF2A1A10));
      canvas.drawCircle(pt(p[0], p[1]), 40 * s, Paint()..color = const Color(0xFF060403));
    }

    // Board lines & baselines
    final lineP = Paint()
      ..color = const Color(0xFF4A2F1A)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    for (final a in const [162.0, 198.0, 802.0, 838.0]) {
      canvas.drawLine(pt(200, a), pt(800, a), lineP);
      canvas.drawLine(pt(a, 200), pt(a, 800), lineP);
    }
    canvas.drawCircle(pt(500, 500), 118 * s, lineP);

    // Baseline red circles
    for (final a in const [180.0, 820.0]) {
      for (final b in const [215.0, 785.0]) {
        for (final pair in [[a, b], [b, a]]) {
          canvas.drawCircle(pt(pair[0], pair[1]), 18 * s, Paint()..color = const Color(0xFFB7241D));
          canvas.drawCircle(pt(pair[0], pair[1]), 18 * s, lineP);
          canvas.drawCircle(pt(pair[0], pair[1]), 8 * s, Paint()..color = const Color(0xFFE9C486));
        }
      }
    }

    // Diagonal arrows
    for (final arr in const [[95.0, 95.0, 1.0, 1.0], [905.0, 95.0, -1.0, 1.0], [95.0, 905.0, 1.0, -1.0], [905.0, 905.0, -1.0, -1.0]]) {
      canvas.drawLine(pt(arr[0], arr[1]), pt(arr[0] + arr[2] * 225, arr[1] + arr[3] * 225), lineP);
    }

    // Aim trajectory dots
    if (canAim) {
      final dotCount = (4 + power * 9).round();
      for (int i = 1; i <= dotCount; i++) {
        canvas.drawCircle(
          pt(strikerX + aimX * (28 + i * 32), strikerY + aimY * (28 + i * 32)),
          7 * s,
          Paint()..color = const Color(0x997A4A1E),
        );
      }
      if (dragPos != null) {
        canvas.drawLine(
          pt(strikerX, strikerY),
          pt(dragPos!.dx, dragPos!.dy),
          Paint()..color = Colors.white70..strokeWidth = 2,
        );
      }
    }

    // Draw Coins
    void drawDisc(double x, double y, double r, Color top, Color rim) {
      canvas.drawCircle(pt(x + 5, y + 7), r * 1.04 * s, Paint()..color = const Color(0x44000000));
      canvas.drawCircle(pt(x, y), r * s, Paint()..color = top);
      canvas.drawCircle(pt(x, y), r * s, Paint()..color = rim..style = PaintingStyle.stroke..strokeWidth = 1.6);
      canvas.drawCircle(pt(x, y), r * 0.58 * s, Paint()..color = rim.withValues(alpha: 0.7)..style = PaintingStyle.stroke..strokeWidth = 1.0);
    }

    for (final c in coins) {
      if (c.type == 'q') {
        drawDisc(c.x, c.y, 21, const Color(0xFFB8132A), const Color(0xFF6C0815));
      } else if (c.type == 'b') {
        drawDisc(c.x, c.y, 21, const Color(0xFF24222A), const Color(0xFF55515F));
      } else {
        drawDisc(c.x, c.y, 21, const Color(0xFFEFE6D0), const Color(0xFFB9AB8A));
      }
    }

    // Draw Gold Striker
    drawDisc(strikerX, strikerY, 29, const Color(0xFFF2C23C), const Color(0xFFA97C12));
  }

  @override
  bool shouldRepaint(covariant _CarromPainter oldDelegate) => true;
}
