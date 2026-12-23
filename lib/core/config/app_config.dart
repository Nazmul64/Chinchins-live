import '../constants/api_constants.dart';

class AppConfig {
  static const String appName = 'Chinchins Live';
  static String get baseUrl => ApiConstants.baseUrl;
  static const String reverbAppKey = 'chinchins-key';
  static const String reverbHost = ApiConstants.reverbHost;
  static const int reverbWsPort = 8080;
  static const int reverbWssPort = ApiConstants.reverbPort;
  static const bool reverbUseTLS = !ApiConstants.isLocalMode;
  static const String authEndpoint = '${ApiConstants.baseUrl}/broadcasting/auth';
  static const String host = ApiConstants.reverbHost;
  static const int port = ApiConstants.reverbPort;
}
