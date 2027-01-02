import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../constants/api_constants.dart';

class CachedImageLoader extends StatelessWidget {
  final String imageUrl;
  final BoxFit fit;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final Widget? placeholder;
  final int? memCacheWidth;

  const CachedImageLoader({
    super.key,
    required this.imageUrl,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.borderRadius,
    this.placeholder,
    this.memCacheWidth,
  });

  /// Returns true if the URL points to a raster image that Flutter's image cache can precache.
  static bool isRasterUrl(String? rawUrl) {
    final clean = normalize(rawUrl);
    if (clean.isEmpty || !(clean.startsWith('http://') || clean.startsWith('https://'))) {
      return false;
    }
    final lower = clean.split('?').first.toLowerCase();
    if (lower.endsWith('.svg') ||
        lower.endsWith('.mp4') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.m4v') ||
        lower.endsWith('.svga') ||
        lower.endsWith('.json') ||
        clean.contains('/uploads/gifts/') ||
        clean.contains('/coin_packages/')) {
      return false;
    }
    return true;
  }

  /// Pre-warms a batch of raster image URLs into disk + RAM image cache in parallel.
  static Future<void> precacheUrls(
    BuildContext context,
    Iterable<String?> rawUrls, {
    int limit = 16,
    int? memCacheWidth,
  }) async {
    final seen = <String>{};
    final futures = <Future<void>>[];
    for (final raw in rawUrls) {
      if (futures.length >= limit) break;
      final clean = normalize(raw);
      if (clean.isEmpty || !seen.add(clean) || !isRasterUrl(clean)) continue;
      if (!context.mounted) break;
      final provider = CachedNetworkImageProvider(
        clean,
        maxWidth: memCacheWidth,
      );
      futures.add(
        precacheImage(provider, context, onError: (_, __) {}).catchError((_) {}),
      );
    }
    if (futures.isNotEmpty) {
      await Future.wait(futures, eagerError: false);
    }
  }

  /// Automatically normalizes relative paths, local files, or placeholder hosts
  static String normalize(String? rawUrl) {
    if (rawUrl == null || rawUrl.trim().isEmpty) return '';
    String url = rawUrl.trim().replaceAll('\\', '/');

    if (url.startsWith('file://')) {
      return url.replaceFirst('file://', '');
    }

    // If it is a local device absolute file path (mobile/desktop only — skipped on Web)
    if (!kIsWeb &&
        (File(url).existsSync() ||
            (url.startsWith('/') &&
                !url.startsWith('/storage') &&
                !url.startsWith('/uploads') &&
                !url.startsWith('/profiles') &&
                !url.startsWith('/avatars')))) {
      return url;
    }

    String baseHost = ApiConstants.liveDomain;
    if (baseHost.endsWith('/')) {
      baseHost = baseHost.substring(0, baseHost.length - 1);
    }

    // Convert any cleartext http://chinchins.live to secure https://
    if (url.startsWith('http://chinchins.live')) {
      url = url.replaceFirst('http://', 'https://');
    }

    // Replace placeholder domains or local hostnames cleanly in a single pass
    // (prevents duplicating :8000 -> :8000:8000 when baseHost already has a port)
    url = url.replaceAll(
      RegExp(r'https?://(your-domain\.com|localhost|127\.0\.0\.1|10\.0\.2\.2)(:\d+)*'),
      baseHost,
    );

    // If it's a relative path from Laravel (e.g. "storage/avatars/host.jpg", "profiles/...", "uploads/...")
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      if (url.startsWith('/')) {
        url = url.substring(1);
      }
      if (url.startsWith('uploads/') || url.startsWith('storage/') || url.startsWith('profiles/') || url.startsWith('avatars/') || url.startsWith('assets/')) {
        url = '$baseHost/$url';
      } else {
        url = '$baseHost/storage/$url';
      }
    }

    // On chinchins.live, all gifts and coin package illustrations are SVG files
    if ((url.contains('/uploads/gifts/') || url.contains('/coin_packages/')) && url.toLowerCase().endsWith('.png')) {
      url = '${url.substring(0, url.length - 4)}.svg';
    }

    // On Chrome Web local mode, also rewrite chinchins.live/uploads|storage paths to local CORS-safe proxy
    if (kIsWeb && ApiConstants.isLocalMode && url.startsWith('https://chinchins.live/')) {
      final rel = url.substring('https://chinchins.live/'.length);
      if (rel.startsWith('uploads/') || rel.startsWith('storage/') || rel.startsWith('assets/')) {
        url = '$baseHost/api/game-media/$rel';
      }
    }

    // On Chrome Web, route local static media through CORS-safe /api/game-media/ proxy
    if (kIsWeb && url.startsWith('$baseHost/') && !url.startsWith('$baseHost/api/')) {
      final rel = url.substring('$baseHost/'.length);
      url = '$baseHost/api/game-media/$rel';
    }

    return url;
  }

  @override
  Widget build(BuildContext context) {
    final cleanUrl = normalize(imageUrl);

    Widget imageWidget;

    // 1. Local device file check (mobile/desktop only — skipped on Chrome Web)
    if (!kIsWeb &&
        cleanUrl.isNotEmpty &&
        (File(cleanUrl).existsSync() || (cleanUrl.startsWith('/') && !cleanUrl.startsWith('http')))) {
      final file = File(cleanUrl);
      if (file.existsSync()) {
        if (cleanUrl.toLowerCase().endsWith('.svg')) {
          imageWidget = SvgPicture.memory(
            file.readAsBytesSync(),
            width: width,
            height: height,
            fit: fit,
            placeholderBuilder: (_) => placeholder ?? _buildPlaceholder(),
          );
        } else {
          imageWidget = Image.file(
            file,
            width: width,
            height: height,
            fit: fit,
            errorBuilder: (context, error, stackTrace) {
              return placeholder ?? _buildErrorWidget();
            },
          );
        }
      } else {
        imageWidget = placeholder ?? _buildErrorWidget();
      }
    }
    // 2. SVG Network Image (all .svg, /gifts/, or /coin_packages/ routes to SvgPicture to prevent ImageDecoder crashes)
    else if (cleanUrl.isNotEmpty &&
        (cleanUrl.toLowerCase().contains('.svg') ||
         cleanUrl.contains('/uploads/gifts/') ||
         cleanUrl.contains('/coin_packages/'))) {
      imageWidget = SvgPicture.network(
        cleanUrl,
        width: width,
        height: height,
        fit: fit,
        placeholderBuilder: (_) => placeholder ?? _buildPlaceholder(),
      );
    }
    // 3. Network image with instant memory/disk caching & zero-spinner placeholder
    else if (cleanUrl.isNotEmpty && (cleanUrl.startsWith('http://') || cleanUrl.startsWith('https://'))) {
      final int? effectiveMemWidth = memCacheWidth ??
          (width != null && width!.isFinite && width! > 0
              ? (width! * 2.5).round().clamp(48, 720)
              : null);
      imageWidget = CachedNetworkImage(
        imageUrl: cleanUrl,
        width: width,
        height: height,
        fit: fit,
        memCacheWidth: effectiveMemWidth,
        fadeInDuration: Duration.zero,
        fadeOutDuration: Duration.zero,
        placeholderFadeInDuration: Duration.zero,
        placeholder: (context, url) => placeholder ?? _buildPlaceholder(),
        errorWidget: (context, url, error) {
          if (cleanUrl.toLowerCase().endsWith('.svg') || cleanUrl.toLowerCase().contains('.svg')) {
            return SvgPicture.network(
              cleanUrl,
              width: width,
              height: height,
              fit: fit,
              placeholderBuilder: (_) => placeholder ?? _buildPlaceholder(),
            );
          }
          return placeholder ?? _buildErrorWidget();
        },
      );
    } else {
      imageWidget = placeholder ?? _buildErrorWidget();
    }

    if (borderRadius != null) {
      return ClipRRect(
        borderRadius: borderRadius!,
        child: imageWidget,
      );
    }

    return imageWidget;
  }

  Widget _buildPlaceholder() {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF1A162B),
        borderRadius: borderRadius,
      ),
    );
  }

  Widget _buildErrorWidget() {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF1A162B),
        borderRadius: borderRadius,
      ),
      child: Image.asset(
        'assets/images/default_avatar.png',
        width: width,
        height: height,
        fit: fit,
      ),
    );
  }
}

/// ⚡ FastAvatar: Zero-Flicker Instant Avatar Widget
Widget fastAvatar(String? imageUrl, {double size = 50, BorderRadius? borderRadius}) {
  final radius = borderRadius ?? BorderRadius.circular(size / 2);
  return ClipRRect(
    borderRadius: radius,
    child: CachedImageLoader(
      imageUrl: imageUrl ?? '',
      width: size,
      height: size,
      fit: BoxFit.cover,
      borderRadius: radius,
    ),
  );
}
