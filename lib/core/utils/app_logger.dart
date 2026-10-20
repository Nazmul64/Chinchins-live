import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../main.dart';

class LogEntry {
  final DateTime time;
  final String tag;
  final String message;
  final String type; // 'CALL', 'REQ', 'RES', 'ERR', 'INFO', 'WARN'
  final int? statusCode;

  LogEntry({
    required this.time,
    required this.tag,
    required this.message,
    required this.type,
    this.statusCode,
  });
}

class AppLogger {
  static bool isDebugEnabled = true;

  // In-memory log buffer for on-screen debug viewer
  static final List<LogEntry> logs = [];
  static const int maxLogs = 600;

  static final ValueNotifier<int> logCountNotifier = ValueNotifier<int>(0);
  static final ValueNotifier<bool> isOverlayVisible = ValueNotifier<bool>(true);

  static GlobalKey<NavigatorState>? navigatorKey;

  static int get errorCount => logs.where((l) => l.type == 'ERR').length;

  static void _addLog(String type, String tag, String message, {int? statusCode}) {
    if (logs.length >= maxLogs) {
      logs.removeAt(0);
    }
    logs.add(LogEntry(
      time: DateTime.now(),
      tag: tag,
      message: message,
      type: type,
      statusCode: statusCode,
    ));
    logCountNotifier.value++;
  }

  /// System console output (prints to terminal and Android Logcat)
  static void _output(String text, {String tag = 'APP'}) {
    // 1. Android Logcat & Standard Output (Always prints in release and debug)
    // ignore: avoid_print
    print(text);
    // 2. Dart Developer Timeline (DevTools / IDE)
    developer.log(text, name: tag);
  }

  /// 📞 Dedicated Call Lifecycle & Connection Log
  static void call(String tag, String message) {
    _addLog('CALL', tag, message);
    if (!isDebugEnabled) return;
    final logText = '📞 [$tag] $message';
    _output(logText, tag: tag);
  }

  /// ℹ️ Standard informational log
  static void info(String tag, String message) {
    _addLog('INFO', tag, message);
    if (!isDebugEnabled) return;
    final logText = 'ℹ️ [$tag] $message';
    _output(logText, tag: tag);
  }

  /// ⚠️ Warning log
  static void warn(String tag, String message) {
    _addLog('WARN', tag, message);
    if (!isDebugEnabled) return;
    final logText = '⚠️ [$tag] $message';
    _output(logText, tag: tag);
  }

  /// 🚀 Network Request Log
  static void request({
    required String method,
    required String url,
    Map<String, String>? headers,
    Map<String, dynamic>? fields,
    List<String>? files,
  }) {
    final buffer = StringBuffer();
    buffer.writeln('🚀 $method $url');
    if (headers != null && headers.isNotEmpty) {
      final safeHeaders = Map<String, String>.from(headers);
      if (safeHeaders.containsKey('Authorization')) {
        final auth = safeHeaders['Authorization']!;
        safeHeaders['Authorization'] = auth.length > 20
            ? '${auth.substring(0, 15)}...${auth.substring(auth.length - 5)}'
            : auth;
      }
      buffer.writeln('📋 Headers: $safeHeaders');
    }
    if (fields != null && fields.isNotEmpty) {
      buffer.writeln('📝 Fields: $fields');
    }
    if (files != null && files.isNotEmpty) {
      buffer.writeln('📎 Files: $files');
    }
    final logText = buffer.toString().trim();
    _addLog('REQ', 'HTTP', logText);
    if (isDebugEnabled) {
      _output(logText, tag: 'HTTP');
    }
  }

  /// 📦 Network Response Log
  static void response({
    required String method,
    required String url,
    required int statusCode,
    dynamic body,
  }) {
    final isSuccess = statusCode >= 200 && statusCode < 300;
    final icon = isSuccess ? '✅' : '❌';
    final logText = '$icon $statusCode $method $url\n📦 Body:\n$body';
    _addLog('RES', 'HTTP', logText, statusCode: statusCode);
    if (isDebugEnabled) {
      _output(logText, tag: 'HTTP');
    }
  }

  /// 🚨 Error & Exception Log
  static void error(String tag, dynamic error, [StackTrace? stackTrace]) {
    final logText = '🚨 [$tag]: $error${stackTrace != null ? '\n📜 StackTrace: $stackTrace' : ''}';
    _addLog('ERR', tag, logText);
    if (isDebugEnabled) {
      _output(logText, tag: tag);
    }
  }

  /// Clear all logs
  static void clear() {
    logs.clear();
    logCountNotifier.value = 0;
  }

  /// Show On-Screen Debug Console Modal
  static void showDebugConsole([BuildContext? context]) {
    BuildContext? navContext;
    if (context != null) {
      try {
        if (Navigator.maybeOf(context) != null) {
          navContext = context;
        }
      } catch (_) {}
    }
    navContext ??= navigatorKey?.currentContext ?? ChinchinsLiveApp.navigatorKey.currentContext;

    if (navContext == null) {
      developer.log('Debug Console: No valid Navigator context found');
      return;
    }

    try {
      showModalBottomSheet(
        context: navContext,
        isScrollControlled: true,
        useRootNavigator: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => Container(
          height: MediaQuery.of(ctx).size.height * 0.88,
          decoration: const BoxDecoration(
            color: Color(0xFF0F172A),
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: const SafeArea(
            top: false,
            child: DebugConsoleView(),
          ),
        ),
      );
    } catch (e, st) {
      developer.log('showModalBottomSheet failed: $e, falling back to showDialog', error: e, stackTrace: st);
      try {
        showDialog(
          context: navContext,
          useRootNavigator: true,
          builder: (ctx) => Dialog(
            backgroundColor: const Color(0xFF0F172A),
            insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.85,
              width: MediaQuery.of(ctx).size.width,
              child: const SafeArea(child: DebugConsoleView()),
            ),
          ),
        );
      } catch (e2) {
        developer.log('showDialog fallback failed: $e2');
      }
    }
  }
}

class DebugConsoleView extends StatefulWidget {
  const DebugConsoleView({super.key});

  @override
  State<DebugConsoleView> createState() => _DebugConsoleViewState();
}

class _DebugConsoleViewState extends State<DebugConsoleView> {
  String _filter = 'ALL'; // ALL, CALL, ERR, REQ, RES, INFO, WARN
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filteredLogs = AppLogger.logs.reversed.where((l) {
      if (_filter != 'ALL' && l.type != _filter) return false;
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        return l.message.toLowerCase().contains(query) ||
            l.tag.toLowerCase().contains(query);
      }
      return true;
    }).toList();

    return Column(
      children: [
        // Handle bar
        Container(
          margin: const EdgeInsets.only(top: 10, bottom: 6),
          width: 40,
          height: 4,
          decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
        ),
        // Header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.bug_report_rounded, color: Colors.greenAccent, size: 22),
              const SizedBox(width: 8),
              const Text(
                'Live Console Log',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.copy_all_rounded, color: Colors.cyanAccent, size: 20),
                tooltip: 'Copy all logs',
                onPressed: () {
                  final allText = AppLogger.logs
                      .map((e) => '[${e.time.toIso8601String()}] [${e.type}] [${e.tag}] ${e.message}')
                      .join('\n\n---\n\n');
                  Clipboard.setData(ClipboardData(text: allText));
                  final messenger = ScaffoldMessenger.maybeOf(context);
                  if (messenger != null) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('All logs copied to clipboard!'), duration: Duration(seconds: 2)),
                    );
                  }
                },
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 20),
                tooltip: 'Clear logs',
                onPressed: () {
                  setState(() {
                    AppLogger.clear();
                  });
                },
              ),
              IconButton(
                icon: const Icon(Icons.visibility_off_outlined, color: Colors.amberAccent, size: 20),
                tooltip: 'Hide floating badge',
                onPressed: () {
                  AppLogger.isOverlayVisible.value = false;
                  Navigator.of(context, rootNavigator: true).pop();
                },
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 20),
                onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
              ),
            ],
          ),
        ),

        // Search Bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Container(
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white12),
            ),
            child: TextField(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val.trim()),
              style: const TextStyle(color: Colors.white, fontSize: 12),
              decoration: InputDecoration(
                hintText: 'Search logs (e.g. drop, Agora, LiveKit, ended)...',
                hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                prefixIcon: const Icon(Icons.search_rounded, color: Colors.white38, size: 18),
                suffixIcon: _searchQuery.isNotEmpty
                    ? GestureDetector(
                        onTap: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                        child: const Icon(Icons.clear_rounded, color: Colors.white38, size: 16),
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
        ),

        // Filter Chips (Scrollable)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              _buildFilterChip('ALL (${AppLogger.logs.length})', 'ALL', Colors.blueGrey),
              const SizedBox(width: 8),
              _buildFilterChip('ERR (${AppLogger.errorCount})', 'ERR', Colors.redAccent),
              const SizedBox(width: 8),
              _buildFilterChip('CALL', 'CALL', Colors.purpleAccent),
              const SizedBox(width: 8),
              _buildFilterChip('REQ', 'REQ', Colors.blue),
              const SizedBox(width: 8),
              _buildFilterChip('RES', 'RES', Colors.green),
              const SizedBox(width: 8),
              _buildFilterChip('INFO', 'INFO', Colors.cyanAccent),
              const SizedBox(width: 8),
              _buildFilterChip('WARN', 'WARN', Colors.amber),
            ],
          ),
        ),
        const Divider(color: Colors.white12, height: 12),

        // Logs List
        Expanded(
          child: filteredLogs.isEmpty
              ? const Center(
                  child: Text('No matching logs found.', style: TextStyle(color: Colors.white54, fontSize: 13)),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  itemCount: filteredLogs.length,
                  separatorBuilder: (context, index) => const Divider(color: Colors.white10, height: 8),
                  itemBuilder: (ctx, idx) {
                    final log = filteredLogs[idx];
                    Color badgeColor = Colors.grey;
                    if (log.type == 'CALL') badgeColor = Colors.purpleAccent;
                    if (log.type == 'REQ') badgeColor = Colors.blue;
                    if (log.type == 'RES') badgeColor = (log.statusCode ?? 200) < 400 ? Colors.green : Colors.red;
                    if (log.type == 'ERR') badgeColor = Colors.redAccent;
                    if (log.type == 'INFO') badgeColor = Colors.cyanAccent;
                    if (log.type == 'WARN') badgeColor = Colors.amber;

                    final timeStr =
                        '${log.time.hour.toString().padLeft(2, '0')}:${log.time.minute.toString().padLeft(2, '0')}:${log.time.second.toString().padLeft(2, '0')}.${log.time.millisecond.toString().padLeft(3, '0')}';

                    return Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: badgeColor.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: badgeColor.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: badgeColor, width: 0.8),
                                ),
                                child: Text(
                                  log.type,
                                  style: TextStyle(color: badgeColor, fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.white10,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  log.tag,
                                  style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w600),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                timeStr,
                                style: const TextStyle(color: Colors.white54, fontSize: 11, fontFamily: 'monospace'),
                              ),
                              const Spacer(),
                              GestureDetector(
                                onTap: () {
                                  Clipboard.setData(ClipboardData(text: '[${log.type}] [${log.tag}] ${log.message}'));
                                  final messenger = ScaffoldMessenger.maybeOf(context);
                                  if (messenger != null) {
                                    messenger.showSnackBar(
                                      const SnackBar(content: Text('Log item copied!'), duration: Duration(seconds: 1)),
                                    );
                                  }
                                },
                                child: const Icon(Icons.copy_rounded, color: Colors.white38, size: 16),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          SelectableText(
                            log.message,
                            style: const TextStyle(color: Colors.white, fontSize: 11.5, fontFamily: 'monospace', height: 1.3),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String label, String key, Color color) {
    final isSelected = _filter == key;
    return GestureDetector(
      onTap: () => setState(() => _filter = key),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? color.withValues(alpha: 0.3) : const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isSelected ? color : Colors.white24),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.white70,
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}

/// 🐞 Draggable On-Screen Floating Debug Overlay
class GlobalDebugOverlay extends StatefulWidget {
  const GlobalDebugOverlay({super.key});

  @override
  State<GlobalDebugOverlay> createState() => _GlobalDebugOverlayState();
}

class _GlobalDebugOverlayState extends State<GlobalDebugOverlay> {
  Offset? _position;
  Offset _panStartPos = Offset.zero;
  bool _isDragging = false;
  DateTime _lastTapTime = DateTime.fromMillisecondsSinceEpoch(0);

  void _openConsole() {
    final now = DateTime.now();
    if (now.difference(_lastTapTime).inMilliseconds < 400) return;
    _lastTapTime = now;
    AppLogger.showDebugConsole();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AppLogger.isOverlayVisible,
      builder: (context, isVisible, _) {
        if (!isVisible) return const SizedBox.shrink();

        final screenSize = MediaQuery.of(context).size;
        final defaultPos = Offset(screenSize.width - 85, screenSize.height - 200);
        final pos = _position ?? defaultPos;

        return Positioned(
          left: pos.dx.clamp(8.0, (screenSize.width - 85).clamp(8.0, double.infinity)),
          top: pos.dy.clamp(40.0, (screenSize.height - 90).clamp(40.0, double.infinity)),
          child: ValueListenableBuilder<int>(
            valueListenable: AppLogger.logCountNotifier,
            builder: (context, totalLogsCount, _) {
              final errorCount = AppLogger.errorCount;
              final hasErrors = errorCount > 0;
              final displayCount = hasErrors ? errorCount : totalLogsCount;
              final countStr = displayCount > 99 ? '99+' : '$displayCount';

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (details) {
                  _panStartPos = details.globalPosition;
                  _isDragging = false;
                },
                onPanUpdate: (details) {
                  final distance = (details.globalPosition - _panStartPos).distance;
                  if (distance > 6.0) {
                    _isDragging = true;
                  }
                  setState(() {
                    _position = Offset(
                      pos.dx + details.delta.dx,
                      pos.dy + details.delta.dy,
                    );
                  });
                },
                onPanEnd: (details) {
                  if (!_isDragging) {
                    _openConsole();
                  }
                  _isDragging = false;
                },
                onTap: _openConsole,
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(25),
                      border: Border.all(
                        color: hasErrors ? Colors.redAccent : Colors.purpleAccent,
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: (hasErrors ? Colors.red : Colors.purple).withValues(alpha: 0.45),
                          blurRadius: 10,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          hasErrors ? Icons.warning_amber_rounded : Icons.bug_report_rounded,
                          color: hasErrors ? Colors.redAccent : Colors.greenAccent,
                          size: 18,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          countStr,
                          style: TextStyle(
                            color: hasErrors ? Colors.redAccent : Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
