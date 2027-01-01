import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/services/live_sync_service.dart';
import '../../../core/widgets/cached_image_loader.dart';
import '../../call/services/beauty_filter_engine.dart';
import '../data/beauty_api.dart';
import '../data/beauty_models.dart';
import '../services/beauty_bridge.dart';

/// Dark-mode Real-Time Beauty Camera Control Panel matching the Banuba-style
/// reference UI (Beauty, Makeup, Filters, Masks, Backgrounds).
class BeautyControlPanel extends StatefulWidget {
  final FilterPreset currentFilter;
  final ValueChanged<FilterPreset> onFilterSelected;
  final VoidCallback? onClose;

  const BeautyControlPanel({
    super.key,
    required this.currentFilter,
    required this.onFilterSelected,
    this.onClose,
  });

  static Future<void> show(
    BuildContext context, {
    required FilterPreset currentFilter,
    required ValueChanged<FilterPreset> onFilterSelected,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => BeautyControlPanel(
        currentFilter: currentFilter,
        onFilterSelected: onFilterSelected,
        onClose: () => Navigator.pop(ctx),
      ),
    );
  }

  @override
  State<BeautyControlPanel> createState() => _BeautyControlPanelState();
}

class _BeautyControlPanelState extends State<BeautyControlPanel> {
  static const List<String> _mainTabs = ['Beauty', 'Makeup', 'Filters', 'Masks', 'Backgrounds'];
  int _mainTabIndex = 0;

  String _beautySubTab = 'Face';
  String _makeupSubTab = 'Eyes';
  String _filterSubTab = 'Presets';
  String _bgSubTab = 'Real';

  BeautySettingsModel _settings = BeautySettingsModel.defaults();
  bool _saving = false;
  List<BeautyEffectItem> _adminEffects = [];
  StreamSubscription<LiveSyncEvent>? _syncSub;

  static const List<Color> _makeupSwatches = [
    Color(0xFF00BCD4),
    Color(0xFF1E3A8A),
    Color(0xFF6D28D9),
    Color(0xFF65A30D),
    Color(0xFF16A34A),
    Color(0xFF92400E),
    Color(0xFF78350F),
    Color(0xFF111827),
    Color(0xFFE5E7EB),
    Color(0xFF9CA3AF),
    Color(0xFFFACC15),
    Color(0xFFF97316),
    Color(0xFFEF4444),
  ];

  @override
  void initState() {
    super.initState();
    BeautyBridge.instance.initialize();
    _loadSavedSettings();
    _loadAdminEffects();
    _syncSub = LiveSyncService.instance.onDomains({'global'}, () {
      if (mounted) _loadAdminEffects();
    });
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    super.dispose();
  }

  Future<void> _loadAdminEffects() async {
    final list = await BeautyApi.fetchEffects();
    if (!mounted) return;
    setState(() => _adminEffects = list);
  }

  Future<void> _loadSavedSettings() async {
    final loaded = await BeautyApi.loadSettings();
    if (!mounted) return;
    setState(() => _settings = loaded);
    _applyLivePreview();
  }

  void _applyLivePreview() {
    if (!_settings.beautyEnabled) {
      widget.onFilterSelected(BeautyFilterEngine.presets.first);
      return;
    }

    final filterKey = _settings.cameraFilter.toLowerCase();
    double brightness = 1.0 + (_settings.whitening / 100.0) * 0.10;
    double contrast = 1.02;
    double saturation = 1.0 + (_settings.rosy / 100.0) * 0.16;

    if (filterKey == 'bw' || filterKey == 'black_white') {
      saturation = 0.0;
    } else if (filterKey == 'sepia') {
      saturation = 0.55;
      brightness += 0.04;
    } else if (filterKey == 'warm' || filterKey == 'fall') {
      saturation += 0.12;
      brightness += 0.03;
    } else if (filterKey == 'cool' || filterKey == 'winter') {
      saturation -= 0.08;
      contrast += 0.04;
    }

    widget.onFilterSelected(
      FilterPreset(
        id: 'banuba_$filterKey',
        name: filterKey.isEmpty ? 'Beauty' : filterKey.toUpperCase(),
        nameBn: 'বিউটি',
        category: 'beauty',
        smoothness: _settings.skinSmooth / 100.0,
        whitening: _settings.whitening / 100.0,
        rosy: _settings.rosy / 100.0,
        brightness: brightness.clamp(0.85, 1.25),
        contrast: contrast.clamp(0.85, 1.35),
        saturation: saturation.clamp(0.0, 1.5),
      ),
    );
  }

  Future<void> _saveToBackend() async {
    if (_saving) return;
    setState(() => _saving = true);
    await BeautyApi.saveSettings(_settings);
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _resetAll() async {
    await BeautyBridge.instance.resetEffects();
    final defaults = await BeautyApi.resetSettings();
    if (!mounted) return;
    setState(() => _settings = defaults);
    _applyLivePreview();
  }

  void _setParam(String key, double value) {
    setState(() {
      switch (key) {
        case 'skin_smooth':
          _settings.skinSmooth = value;
          break;
        case 'whitening':
          _settings.whitening = value;
          break;
        case 'rosy':
          _settings.rosy = value;
          break;
        case 'face_slim':
          _settings.faceSlim = value;
          break;
        case 'face_shape':
          _settings.faceShape = value;
          break;
        case 'cheekbones':
          _settings.cheekbones = value;
          break;
        case 'cheek':
          _settings.cheek = value;
          break;
        case 'jaw':
          _settings.jaw = value;
          break;
        case 'chin':
          _settings.chin = value;
          break;
        case 'chin_shape':
          _settings.chinShape = value;
          break;
        case 'sunken_cheeks':
          _settings.sunkenCheeks = value;
          break;
        case 'cheeks_and_jaw':
          _settings.cheeksAndJaw = value;
          break;
        case 'eye_size':
          _settings.eyeSize = value;
          break;
        case 'eye_brighten':
          _settings.eyeBrighten = value;
          break;
        case 'nose_slim':
          _settings.noseSlim = value;
          break;
        case 'lips_plump':
          _settings.lipsPlump = value;
          break;
      }
    });
    BeautyBridge.instance.setBeautyValue(parameter: key, value: value);
    _applyLivePreview();
  }

  @override
  Widget build(BuildContext context) {
    final tabTitle = _mainTabs[_mainTabIndex];
    final showToggle = _mainTabIndex == 0 || _mainTabIndex == 1;

    return Container(
      height: MediaQuery.of(context).size.height * 0.68,
      decoration: const BoxDecoration(
        color: Color(0xFF0E1014),
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            // Top Bar: Back Arrow | Title | Green Toggle Switch
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 14, 6),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 22),
                    onPressed: () {
                      _saveToBackend();
                      (widget.onClose ?? () => Navigator.pop(context))();
                    },
                  ),
                  Expanded(
                    child: Text(
                      tabTitle,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (showToggle)
                    Switch(
                      value: _mainTabIndex == 0 ? _settings.beautyEnabled : _settings.makeupEnabled,
                      activeThumbColor: Colors.white,
                      activeTrackColor: const Color(0xFF22C55E),
                      inactiveTrackColor: Colors.white24,
                      onChanged: (val) {
                        setState(() {
                          if (_mainTabIndex == 0) {
                            _settings.beautyEnabled = val;
                          } else {
                            _settings.makeupEnabled = val;
                          }
                        });
                        _applyLivePreview();
                        _saveToBackend();
                      },
                    )
                  else
                    const SizedBox(width: 48),
                ],
              ),
            ),

            // Main Category Tabs (Beauty | Makeup | Filters | Masks | Backgrounds)
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                itemCount: _mainTabs.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, idx) {
                  final active = _mainTabIndex == idx;
                  return GestureDetector(
                    onTap: () => setState(() => _mainTabIndex = idx),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: active ? Colors.white : const Color(0xFF1A1E26),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: Text(
                          _mainTabs[idx],
                          style: TextStyle(
                            color: active ? Colors.black : Colors.white70,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),

            // Active Tab Body
            Expanded(child: _buildActiveTabBody()),

            // Bottom RESET ALL Button
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
              child: SizedBox(
                width: double.infinity,
                height: 44,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white24),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    backgroundColor: const Color(0xFF14171D),
                  ),
                  onPressed: _resetAll,
                  icon: const Icon(Icons.block_rounded, size: 17),
                  label: Text(
                    _mainTabIndex == 0 ? 'RESET ALL' : 'RESET',
                    style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.6, fontSize: 13),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveTabBody() {
    switch (_mainTabIndex) {
      case 0:
        return _buildBeautyTab();
      case 1:
        return _buildMakeupTab();
      case 2:
        return _buildFiltersTab();
      case 3:
        return _buildMasksTab();
      case 4:
      default:
        return _buildBackgroundsTab();
    }
  }

  Widget _subTabBar(List<String> tabs, String current, ValueChanged<String> onSelect) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFF15181F),
        borderRadius: BorderRadius.circular(10),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: tabs.map((t) {
            final active = t == current;
            return GestureDetector(
              onTap: () => onSelect(t),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                decoration: BoxDecoration(
                  color: active ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  t,
                  style: TextStyle(
                    color: active ? Colors.black : Colors.white70,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildBeautyTab() {
    final rows = _beautySubTab == 'Face'
        ? [
            ('skin_smooth', 'Skin Smooth', _settings.skinSmooth, Icons.spa_rounded),
            ('whitening', 'Whitening', _settings.whitening, Icons.wb_sunny_outlined),
            ('rosy', 'Rosy', _settings.rosy, Icons.favorite_outline_rounded),
            ('face_slim', 'Slim', _settings.faceSlim, Icons.face_retouching_natural),
            ('face_shape', 'Shape', _settings.faceShape, Icons.face_outlined),
            ('cheekbones', 'Cheekbones', _settings.cheekbones, Icons.auto_awesome_outlined),
            ('cheek', 'Cheek', _settings.cheek, Icons.sentiment_satisfied_outlined),
            ('jaw', 'Jaw', _settings.jaw, Icons.architecture_rounded),
            ('chin', 'Chin', _settings.chin, Icons.accessibility_new_rounded),
            ('chin_shape', 'Chin Shape', _settings.chinShape, Icons.tune_rounded),
            ('sunken_cheeks', 'Sunken Cheeks', _settings.sunkenCheeks, Icons.blur_on_rounded),
            ('cheeks_and_jaw', 'Cheeks and Jaw', _settings.cheeksAndJaw, Icons.filter_vintage_outlined),
          ]
        : _beautySubTab == 'Eyes'
            ? [
                ('eye_size', 'Eye Size', _settings.eyeSize, Icons.visibility_outlined),
                ('eye_brighten', 'Eye Brighten', _settings.eyeBrighten, Icons.auto_awesome_rounded),
              ]
            : _beautySubTab == 'Nose'
                ? [
                    ('nose_slim', 'Nose Slim', _settings.noseSlim, Icons.face_retouching_natural),
                  ]
                : [
                    ('lips_plump', 'Lips Plump', _settings.lipsPlump, Icons.favorite_border_rounded),
                  ];

    return Column(
      children: [
        _subTabBar(['Face', 'Eyes', 'Nose', 'Lips'], _beautySubTab, (t) => setState(() => _beautySubTab = t)),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: rows.length,
            itemBuilder: (_, idx) {
              final r = rows[idx];
              final active = r.$3 > 0;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Stack(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1A1E26),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: active ? const Color(0xFF22C55E) : Colors.white10,
                            ),
                          ),
                          child: Icon(r.$4, color: Colors.white70, size: 20),
                        ),
                        if (active)
                          Positioned(
                            top: 4,
                            right: 4,
                            child: Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(color: Color(0xFF22C55E), shape: BoxShape.circle),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.$2, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 2.5,
                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                            ),
                            child: Slider(
                              value: r.$3,
                              min: 0,
                              max: 100,
                              activeColor: Colors.white,
                              inactiveColor: Colors.white24,
                              onChanged: (val) => _setParam(r.$1, val),
                              onChangeEnd: (_) => _saveToBackend(),
                            ),
                          ),
                        ],
                      ),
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

  Widget _buildMakeupTab() {
    final items = _makeupSubTab == 'Eyes'
        ? [
            ('brows', 'Brows', Icons.brush_outlined),
            ('eyeshadow', 'Eyeshadow', Icons.auto_awesome_outlined),
            ('eyeliner', 'Eyeliner', Icons.edit_outlined),
            ('eyelashes', 'Eyelashes', Icons.visibility_outlined),
            ('eye_color', 'Eye color', Icons.remove_red_eye_outlined),
            ('whitening', 'Whitening', Icons.flare_rounded),
            ('flare', 'Flare', Icons.brightness_high_rounded),
          ]
        : _makeupSubTab == 'Face'
            ? [
                ('blush', 'Blush', Icons.favorite_outline_rounded),
                ('contour', 'Contour', Icons.face_retouching_natural),
                ('highlight', 'Highlight', Icons.auto_awesome_rounded),
              ]
            : _makeupSubTab == 'Lipstick'
                ? [
                    ('matte_lip', 'Matte Lip', Icons.favorite_rounded),
                    ('gloss_lip', 'Gloss', Icons.water_drop_outlined),
                  ]
                : [
                    ('hair_tint', 'Hair Color', Icons.style_outlined),
                  ];

    return Column(
      children: [
        _subTabBar(['Face', 'Eyes', 'Lipstick', 'Hair'], _makeupSubTab, (t) => setState(() => _makeupSubTab = t)),
        const SizedBox(height: 12),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.0,
            ),
            itemCount: items.length,
            itemBuilder: (_, idx) {
              final it = items[idx];
              final selected = _settings.makeupEffect == it.$1;
              return GestureDetector(
                onTap: () {
                  setState(() {
                    _settings.makeupEnabled = true;
                    _settings.makeupEffect = selected ? null : it.$1;
                  });
                  BeautyBridge.instance.setMakeup(
                    effectId: it.$1,
                    colorHex: _settings.makeupColor,
                    intensity: _settings.makeupIntensity,
                  );
                  _saveToBackend();
                },
                child: Column(
                  children: [
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A1E26),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected ? const Color(0xFF22C55E) : Colors.transparent,
                            width: 1.6,
                          ),
                        ),
                        child: Icon(it.$3, color: Colors.white, size: 28),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(it.$2, style: const TextStyle(color: Colors.white70, fontSize: 11.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              );
            },
          ),
        ),
        // Color Swatch Row
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: _makeupSwatches.map((color) {
              final hex = '#${color.toARGB32().toRadixString(16).substring(2)}';
              final active = _settings.makeupColor == hex;
              return GestureDetector(
                onTap: () {
                  setState(() {
                    _settings.makeupEnabled = true;
                    _settings.makeupColor = hex;
                  });
                  if (_settings.makeupEffect != null) {
                    BeautyBridge.instance.setMakeup(
                      effectId: _settings.makeupEffect!,
                      colorHex: hex,
                      intensity: _settings.makeupIntensity,
                    );
                  }
                  _saveToBackend();
                },
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: active ? Border.all(color: Colors.white, width: 2.5) : null,
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Slider(
            value: _settings.makeupIntensity,
            min: 0,
            max: 100,
            activeColor: Colors.white,
            inactiveColor: Colors.white24,
            onChanged: (v) => setState(() => _settings.makeupIntensity = v),
            onChangeEnd: (_) => _saveToBackend(),
          ),
        ),
      ],
    );
  }

  Widget _buildFiltersTab() {
    final filters = [
      ('natural', 'Natural', const [Color(0xFF475569), Color(0xFF94A3B8)]),
      ('office', 'Office', const [Color(0xFF1E3A8A), Color(0xFF60A5FA)]),
      ('flowers', 'Flowers', const [Color(0xFF9D174D), Color(0xFFF472B6)]),
      ('fall', 'Fall', const [Color(0xFF92400E), Color(0xFFF59E0B)]),
      ('winter', 'Winter', const [Color(0xFF155E75), Color(0xFF67E8F9)]),
      ('bw', 'Black & White', const [Color(0xFF111827), Color(0xFF9CA3AF)]),
      ('sepia', 'Sepia', const [Color(0xFF78350F), Color(0xFFD6B588)]),
      ('warm', 'Warm Glow', const [Color(0xFF9A3412), Color(0xFFFB923C)]),
      ('cool', 'Cool Breeze', const [Color(0xFF3730A3), Color(0xFF818CF8)]),
    ];

    final adminFilters = _adminEffects.where((e) {
      final c = e.category.toLowerCase();
      return c.contains('filter') || c.contains('lut') || c.contains('look');
    }).toList();

    final totalCount = adminFilters.length + filters.length;

    return Column(
      children: [
        _subTabBar(['LUT Texture', 'Looks', 'Presets'], _filterSubTab, (t) => setState(() => _filterSubTab = t)),
        const SizedBox(height: 12),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 12,
              childAspectRatio: 0.9,
            ),
            itemCount: totalCount,
            itemBuilder: (_, idx) {
              if (idx < adminFilters.length) {
                final af = adminFilters[idx];
                final selected = _settings.cameraFilter == af.slug;
                return GestureDetector(
                  onTap: () {
                    setState(() => _settings.cameraFilter = af.slug);
                    BeautyBridge.instance.setFilter(af.slug, intensity: _settings.filterIntensity);
                    _applyLivePreview();
                    _saveToBackend();
                  },
                  child: Column(
                    children: [
                      Expanded(
                        child: Container(
                          width: double.infinity,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1A1E26),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected ? const Color(0xFF22C55E) : Colors.white12,
                              width: 2.2,
                            ),
                          ),
                          child: (af.thumbnail != null && af.thumbnail!.isNotEmpty)
                              ? CachedImageLoader(
                                  imageUrl: CachedImageLoader.normalize(af.thumbnail!),
                                  fit: BoxFit.cover,
                                )
                              : const Center(child: Icon(Icons.auto_awesome_rounded, color: Colors.white70, size: 28)),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(af.name, style: const TextStyle(color: Colors.white70, fontSize: 11.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                );
              }

              final f = filters[idx - adminFilters.length];
              final selected = _settings.cameraFilter == f.$1;
              return GestureDetector(
                onTap: () {
                  setState(() => _settings.cameraFilter = f.$1);
                  BeautyBridge.instance.setFilter(f.$1, intensity: _settings.filterIntensity);
                  _applyLivePreview();
                  _saveToBackend();
                },
                child: Column(
                  children: [
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: f.$3, begin: Alignment.topLeft, end: Alignment.bottomRight),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected ? const Color(0xFF22C55E) : Colors.transparent,
                            width: 2.2,
                          ),
                        ),
                        child: const Center(
                          child: Icon(Icons.auto_awesome_rounded, color: Colors.white70, size: 28),
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(f.$2, style: const TextStyle(color: Colors.white70, fontSize: 11.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMasksTab() {
    final masks = [
      (null, 'None', '🚫'),
      ('ar.bunny', 'Bunny', '🐰'),
      ('ar.cat', 'Cat', '🐱'),
      ('ar.glasses', 'Glasses', '🕶️'),
      ('ar.crown', 'Crown', '👑'),
      ('ar.masquerade', 'Mask', '🎭'),
      ('ar.hat', 'Retro Hat', '🎩'),
      ('ar.dog', 'Puppy', '🐶'),
      ('ar.sparkle', 'Sparkle', '✨'),
    ];

    return GridView.builder(
      padding: const EdgeInsets.all(14),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        childAspectRatio: 0.92,
      ),
      itemCount: masks.length,
      itemBuilder: (_, idx) {
        final m = masks[idx];
        final selected = _settings.arEffect == m.$1;
        return GestureDetector(
          onTap: () {
            setState(() => _settings.arEffect = m.$1);
            if (m.$1 == null) {
              BeautyBridge.instance.removeEffect();
            } else {
              BeautyBridge.instance.loadEffect(m.$1!);
            }
            _saveToBackend();
          },
          child: Column(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF1A1E26),
                    border: Border.all(
                      color: selected ? const Color(0xFF22C55E) : Colors.white12,
                      width: selected ? 2.4 : 1.0,
                    ),
                  ),
                  child: Center(child: Text(m.$3, style: const TextStyle(fontSize: 34))),
                ),
              ),
              const SizedBox(height: 6),
              Text(m.$2, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBackgroundsTab() {
    final bgs = [
      (null, 'None', Icons.block_rounded, const [Color(0xFF1F2937), Color(0xFF111827)]),
      ('bg.blur', 'Blur', Icons.blur_on_rounded, const [Color(0xFF334155), Color(0xFF64748B)]),
      ('bg.ocean', 'Ocean', Icons.beach_access_rounded, const [Color(0xFF0369A1), Color(0xFF38BDF8)]),
      ('bg.cozy_room', 'Cozy Room', Icons.weekend_rounded, const [Color(0xFF7C2D12), Color(0xFFD97706)]),
      ('bg.city', 'City View', Icons.location_city_rounded, const [Color(0xFF1E1B4B), Color(0xFF6366F1)]),
      ('bg.neon_studio', 'Neon', Icons.bolt_rounded, const [Color(0xFF86198F), Color(0xFFEC4899)]),
    ];

    final adminBgs = _adminEffects.where((e) => e.category.toLowerCase().contains('background')).toList();
    final totalBgCount = adminBgs.length + bgs.length;

    return Column(
      children: [
        _subTabBar(['Custom', 'Blur', 'Real', 'Cool', 'Fantasy'], _bgSubTab, (t) => setState(() => _bgSubTab = t)),
        const SizedBox(height: 12),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 0.9,
            ),
            itemCount: totalBgCount,
            itemBuilder: (_, idx) {
              if (idx < adminBgs.length) {
                final ab = adminBgs[idx];
                final selected = _settings.background == ab.slug;
                return GestureDetector(
                  onTap: () {
                    setState(() => _settings.background = ab.slug);
                    BeautyBridge.instance.setBackground(ab.slug);
                    _saveToBackend();
                  },
                  child: Column(
                    children: [
                      Expanded(
                        child: Container(
                          width: double.infinity,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1A1E26),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected ? const Color(0xFF22C55E) : Colors.white12,
                              width: 2.2,
                            ),
                          ),
                          child: (ab.thumbnail != null && ab.thumbnail!.isNotEmpty)
                              ? CachedImageLoader(
                                  imageUrl: CachedImageLoader.normalize(ab.thumbnail!),
                                  fit: BoxFit.cover,
                                )
                              : const Icon(Icons.wallpaper_rounded, color: Colors.white, size: 28),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(ab.name, style: const TextStyle(color: Colors.white70, fontSize: 11.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                );
              }

              final b = bgs[idx - adminBgs.length];
              final selected = _settings.background == b.$1;
              return GestureDetector(
                onTap: () {
                  setState(() => _settings.background = b.$1);
                  BeautyBridge.instance.setBackground(b.$1);
                  _saveToBackend();
                },
                child: Column(
                  children: [
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: b.$4, begin: Alignment.topLeft, end: Alignment.bottomRight),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected ? const Color(0xFF22C55E) : Colors.transparent,
                            width: 2.2,
                          ),
                        ),
                        child: Icon(b.$3, color: Colors.white, size: 28),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(b.$2, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
