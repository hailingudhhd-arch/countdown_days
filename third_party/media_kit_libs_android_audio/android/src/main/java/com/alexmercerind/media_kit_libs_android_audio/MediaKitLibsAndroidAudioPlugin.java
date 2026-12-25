package com.alexmercerind.media_kit_libs_android_audio;

import androidx.annotation.NonNull;
import io.flutter.embedding.engine.plugins.FlutterPlugin;

/**
 * Registration shim for the cross-platform media_kit dependency graph.
 *
 * Android audio in this application is implemented by the host app's
 * MediaPlayer channel, so no network-fetched libmpv binary is loaded here.
 */
public final class MediaKitLibsAndroidAudioPlugin implements FlutterPlugin {
    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {}

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {}
}
