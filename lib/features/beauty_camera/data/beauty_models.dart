/// Data models for the Real-Time Beauty Camera & AR Effects System.
class BeautySettingsModel {
  bool beautyEnabled;
  double skinSmooth;
  double whitening;
  double rosy;

  // Face reshape
  double faceSlim;
  double faceShape;
  double cheekbones;
  double cheek;
  double jaw;
  double chin;
  double chinShape;
  double sunkenCheeks;
  double cheeksAndJaw;

  // Eyes / Nose / Lips
  double eyeSize;
  double eyeBrighten;
  double noseSlim;
  double lipsPlump;

  // Makeup
  bool makeupEnabled;
  String? makeupEffect;
  String? makeupColor;
  double makeupIntensity;

  // Filter / AR Mask / Virtual Background
  String cameraFilter;
  double filterIntensity;
  String? arEffect;
  String? background;

  BeautySettingsModel({
    this.beautyEnabled = true,
    this.skinSmooth = 40,
    this.whitening = 20,
    this.rosy = 10,
    this.faceSlim = 0,
    this.faceShape = 0,
    this.cheekbones = 0,
    this.cheek = 0,
    this.jaw = 0,
    this.chin = 0,
    this.chinShape = 0,
    this.sunkenCheeks = 0,
    this.cheeksAndJaw = 0,
    this.eyeSize = 0,
    this.eyeBrighten = 0,
    this.noseSlim = 0,
    this.lipsPlump = 0,
    this.makeupEnabled = false,
    this.makeupEffect,
    this.makeupColor,
    this.makeupIntensity = 50,
    this.cameraFilter = 'natural',
    this.filterIntensity = 50,
    this.arEffect,
    this.background,
  });

  factory BeautySettingsModel.defaults() => BeautySettingsModel();

  factory BeautySettingsModel.fromJson(Map<String, dynamic> json) {
    double d(String k, double fallback) {
      final v = json[k];
      if (v is num) return v.toDouble().clamp(0, 100);
      return double.tryParse('$v')?.clamp(0, 100) ?? fallback;
    }

    return BeautySettingsModel(
      beautyEnabled: json['beauty_enabled'] != false,
      skinSmooth: d('skin_smooth', 40),
      whitening: d('whitening', 20),
      rosy: d('rosy', 10),
      faceSlim: d('face_slim', 0),
      faceShape: d('face_shape', 0),
      cheekbones: d('cheekbones', 0),
      cheek: d('cheek', 0),
      jaw: d('jaw', 0),
      chin: d('chin', 0),
      chinShape: d('chin_shape', 0),
      sunkenCheeks: d('sunken_cheeks', 0),
      cheeksAndJaw: d('cheeks_and_jaw', 0),
      eyeSize: d('eye_size', 0),
      eyeBrighten: d('eye_brighten', 0),
      noseSlim: d('nose_slim', 0),
      lipsPlump: d('lips_plump', 0),
      makeupEnabled: json['makeup_enabled'] == true,
      makeupEffect: json['makeup_effect']?.toString(),
      makeupColor: json['makeup_color']?.toString(),
      makeupIntensity: d('makeup_intensity', 50),
      cameraFilter: json['camera_filter']?.toString() ?? 'natural',
      filterIntensity: d('filter_intensity', 50),
      arEffect: json['ar_effect']?.toString(),
      background: json['background']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'beauty_enabled': beautyEnabled,
        'skin_smooth': skinSmooth.round(),
        'whitening': whitening.round(),
        'rosy': rosy.round(),
        'face_slim': faceSlim.round(),
        'face_shape': faceShape.round(),
        'cheekbones': cheekbones.round(),
        'cheek': cheek.round(),
        'jaw': jaw.round(),
        'chin': chin.round(),
        'chin_shape': chinShape.round(),
        'sunken_cheeks': sunkenCheeks.round(),
        'cheeks_and_jaw': cheeksAndJaw.round(),
        'eye_size': eyeSize.round(),
        'eye_brighten': eyeBrighten.round(),
        'nose_slim': noseSlim.round(),
        'lips_plump': lipsPlump.round(),
        'makeup_enabled': makeupEnabled,
        'makeup_effect': makeupEffect,
        'makeup_color': makeupColor,
        'makeup_intensity': makeupIntensity.round(),
        'camera_filter': cameraFilter,
        'filter_intensity': filterIntensity.round(),
        'ar_effect': arEffect,
        'background': background,
      };
}

class BeautyEffectItem {
  final int id;
  final String category;
  final String name;
  final String slug;
  final String? banubaEffectId;
  final String type;
  final String? subCategory;
  final String? thumbnail;
  final bool isPremium;
  final double defaultValue;

  const BeautyEffectItem({
    required this.id,
    required this.category,
    required this.name,
    required this.slug,
    this.banubaEffectId,
    required this.type,
    this.subCategory,
    this.thumbnail,
    this.isPremium = false,
    this.defaultValue = 0,
  });

  factory BeautyEffectItem.fromJson(Map<String, dynamic> json) {
    return BeautyEffectItem(
      id: int.tryParse('${json['id']}') ?? 0,
      category: json['category']?.toString() ?? 'beauty',
      name: json['name']?.toString() ?? '',
      slug: json['slug']?.toString() ?? '',
      banubaEffectId: json['banuba_effect_id']?.toString(),
      type: json['type']?.toString() ?? 'beauty',
      subCategory: json['sub_category']?.toString(),
      thumbnail: json['thumbnail']?.toString(),
      isPremium: json['is_premium'] == true,
      defaultValue: (json['default_value'] is num) ? (json['default_value'] as num).toDouble() : 0,
    );
  }
}
