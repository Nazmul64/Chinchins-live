package com.chinchins.chinchins_live;

import androidx.annotation.NonNull;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;
import java.util.HashMap;
import java.util.Map;

/**
 * Native MethodChannel Bridge for Banuba Face AR SDK (Android).
 *
 * When the Banuba commercial Client Token and AAR/Maven dependency are enabled,
 * wire the Banuba Player API + FrameOutput here so processed RGBA frames flow
 * directly into Agora's ExternalVideoSource or LiveKit's CustomVideoSource
 * without ever copying frames through Flutter Dart.
 */
public class BanubaBeautyBridge {
    public static final String CHANNEL = "com.chinchins.live/beauty_camera";

    private static boolean initialized = false;
    private static String activeEffect = null;
    private static final Map<String, Double> parameters = new HashMap<>();

    public static void register(@NonNull FlutterEngine flutterEngine) {
        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), CHANNEL)
            .setMethodCallHandler((call, result) -> {
                switch (call.method) {
                    case "initialize":
                        initialized = true;
                        Map<String, Object> initRes = new HashMap<>();
                        initRes.put("initialized", true);
                        initRes.put("engine", "banuba_bridge_ready");
                        initRes.put("sdk_license_attached", false);
                        result.success(initRes);
                        break;
                    case "startCamera":
                    case "stopCamera":
                    case "switchCamera":
                        result.success(true);
                        break;
                    case "loadEffect":
                    case "setFilter":
                    case "setBackground":
                        activeEffect = call.argument("effectId");
                        result.success(true);
                        break;
                    case "removeEffect":
                        activeEffect = null;
                        result.success(true);
                        break;
                    case "setBeautyValue":
                        String param = call.argument("parameter");
                        Double value = call.argument("value");
                        if (param != null && value != null) {
                            parameters.put(param, value);
                        }
                        result.success(true);
                        break;
                    case "setMakeup":
                        result.success(true);
                        break;
                    case "resetEffects":
                        activeEffect = null;
                        parameters.clear();
                        result.success(true);
                        break;
                    case "dispose":
                        initialized = false;
                        activeEffect = null;
                        parameters.clear();
                        result.success(true);
                        break;
                    default:
                        result.notImplemented();
                }
            });
    }
}
