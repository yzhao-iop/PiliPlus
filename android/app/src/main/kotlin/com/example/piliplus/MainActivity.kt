package com.example.piliplus

import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.view.WindowManager.LayoutParams
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, APP_ICON_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "get" -> result.success(AppIcon.current(this))
                    "set" -> {
                        val variant = call.argument<String>("variant")
                        val level = call.argument<Int>("level") ?: AppIcon.DEFAULT_LEVEL
                        if (variant == null || variant !in AppIcon.VARIANTS || level !in AppIcon.LEVELS) {
                            result.error("bad_icon", "Unknown icon: $variant@$level", null)
                        } else {
                            // The alias that launched this task cannot be
                            // disabled without the system tearing the task
                            // down, so tell AppIcon which one it is.
                            AppIcon.apply(this, variant, level, launchedComponent())
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (AndroidHelper.isFoldable) {
            AndroidHelper.ToDart.onConfigurationChanged?.run()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.attributes.layoutInDisplayCutoutMode =
                LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
        // The switch left the alias that launched the previous session enabled
        // so it could keep hosting that task; by now this is a new task and
        // the alias behind it is the one to keep. A recreation reuses the same
        // intent, so it must not adopt anything: that would undo a switch the
        // user just made.
        if (savedInstanceState == null) {
            AppIcon.settle(this, launchedComponent())
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        AndroidHelper.ToDart.onUserLeaveHint?.run()
    }

    /**
     * Class name of the component this task was launched from, which is the
     * activity-alias in the manifest rather than [MainActivity] itself.
     */
    private fun launchedComponent(): String? =
        componentName?.className ?: intent?.component?.className

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration?) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        AndroidHelper.isPipMode = isInPictureInPictureMode
    }

    private companion object {
        const val APP_ICON_CHANNEL = "com.example.piliplus/app_icon"
    }
}
