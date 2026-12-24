package com.example.my_accounting

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.SoundPool
import android.os.Build
import android.view.HapticFeedbackConstants
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.sin

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.example.my_accounting/keypad_feedback"
        private const val SAMPLE_RATE = 44100
    }

    private var soundPool: SoundPool? = null
    private var digitSoundId: Int = 0
    private var deleteSoundId: Int = 0
    private var confirmSoundId: Int = 0

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        initKeypadSounds()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "tap") {
                    val kind = call.argument<String>("kind") ?: "digit"
                    playKeypadFeedback(kind)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    /**
     * 离线合成三组短促清脆的键盘 PCM 音效并加载到 SoundPool，避免外置音频依赖与延迟。
     */
    private fun initKeypadSounds() {
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val pool = SoundPool.Builder()
            .setMaxStreams(6)
            .setAudioAttributes(attributes)
            .build()
        soundPool = pool
        digitSoundId = loadSynthesizedWav(
            pool,
            "keypad_digit.wav",
            synthesizeClickPcm(durationMs = 14, baseHz = 2250.0, overtoneHz = 4600.0, decayMs = 2.6, gain = 0.52),
        )
        deleteSoundId = loadSynthesizedWav(
            pool,
            "keypad_delete.wav",
            synthesizeClickPcm(durationMs = 16, baseHz = 1520.0, overtoneHz = 3100.0, decayMs = 3.1, gain = 0.50),
        )
        confirmSoundId = loadSynthesizedWav(
            pool,
            "keypad_confirm.wav",
            synthesizeClickPcm(durationMs = 20, baseHz = 2680.0, overtoneHz = 5360.0, decayMs = 3.6, gain = 0.56),
        )
    }

    /**
     * 触发低延迟清脆按键音效与系统线性马达触觉反馈。
     */
    private fun playKeypadFeedback(kind: String) {
        val view = window?.decorView
        if (view != null) {
            val haptic = when (kind) {
                "confirm" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    HapticFeedbackConstants.CONFIRM
                } else {
                    HapticFeedbackConstants.VIRTUAL_KEY
                }
                else -> HapticFeedbackConstants.KEYBOARD_TAP
            }
            @Suppress("DEPRECATION")
            view.performHapticFeedback(haptic, HapticFeedbackConstants.FLAG_IGNORE_VIEW_SETTING)
        }

        val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        if (audioManager?.ringerMode == AudioManager.RINGER_MODE_NORMAL) {
            val soundId = when (kind) {
                "delete" -> deleteSoundId
                "confirm" -> confirmSoundId
                else -> digitSoundId
            }
            if (soundId != 0) {
                soundPool?.play(soundId, 0.9f, 0.9f, 1, 0, 1.0f)
            }
        }
    }

    /**
     * 生成极短促的阻尼双谐波轻敲波形，模拟清脆键盘按键声。
     */
    private fun synthesizeClickPcm(
        durationMs: Int,
        baseHz: Double,
        overtoneHz: Double,
        decayMs: Double,
        gain: Double,
    ): ShortArray {
        val sampleCount = SAMPLE_RATE * durationMs / 1000
        val attackSamples = (SAMPLE_RATE * 0.00045).toInt().coerceAtLeast(1)
        val decaySec = decayMs / 1000.0
        val transientDecaySec = 0.0009
        val out = ShortArray(sampleCount)
        for (i in 0 until sampleCount) {
            val t = i.toDouble() / SAMPLE_RATE
            val attack = if (i < attackSamples) i.toDouble() / attackSamples else 1.0
            val env = exp(-t / decaySec)
            val transientEnv = exp(-t / transientDecaySec)
            val tone = 0.62 * sin(2.0 * PI * baseHz * t) +
                0.28 * sin(2.0 * PI * overtoneHz * t) +
                0.22 * transientEnv * sin(2.0 * PI * (overtoneHz * 1.45) * t)
            val sample = (tone * env * attack * gain).coerceIn(-1.0, 1.0)
            out[i] = (sample * Short.MAX_VALUE).toInt().toShort()
        }
        return out
    }

    private fun loadSynthesizedWav(pool: SoundPool, fileName: String, pcm: ShortArray): Int {
        val file = File(cacheDir, fileName)
        val dataBytes = pcm.size * 2
        val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN).apply {
            put("RIFF".toByteArray())
            putInt(36 + dataBytes)
            put("WAVE".toByteArray())
            put("fmt ".toByteArray())
            putInt(16)
            putShort(1) // PCM
            putShort(1) // Mono
            putInt(SAMPLE_RATE)
            putInt(SAMPLE_RATE * 2)
            putShort(2)
            putShort(16)
            put("data".toByteArray())
            putInt(dataBytes)
        }
        val body = ByteBuffer.allocate(dataBytes).order(ByteOrder.LITTLE_ENDIAN)
        for (s in pcm) body.putShort(s)
        FileOutputStream(file).use { stream ->
            stream.write(header.array())
            stream.write(body.array())
        }
        return pool.load(file.absolutePath, 1)
    }

    override fun onDestroy() {
        soundPool?.release()
        soundPool = null
        super.onDestroy()
    }
}
