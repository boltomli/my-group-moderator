"""
generate_placeholder_audio.py
生成群主模拟器所需的占位音频文件。
运行方式：python generate_placeholder_audio.py
需要：Python 3.8+，仅使用标准库，无需额外安装。
"""

import wave
import struct
import math
import os

OUTPUT_DIR = os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "resources", "audio"
)
os.makedirs(OUTPUT_DIR, exist_ok=True)

SAMPLE_RATE = 44100


def sine_wave(freq, duration, amplitude=0.4, sample_rate=SAMPLE_RATE):
    num_samples = int(sample_rate * duration)
    samples = []
    for i in range(num_samples):
        t = i / sample_rate
        fade = min(
            i / max(sample_rate * 0.01, 1),
            1.0,
            (num_samples - i) / max(sample_rate * 0.03, 1),
        )
        val = amplitude * fade * math.sin(2 * math.pi * freq * t)
        samples.append(max(-32767, min(32767, int(val * 32767))))
    return samples


def multi_tone(freqs, duration, amplitude=0.3, sample_rate=SAMPLE_RATE):
    num_samples = int(sample_rate * duration)
    samples = []
    for i in range(num_samples):
        t = i / sample_rate
        fade = min(
            i / max(sample_rate * 0.01, 1),
            1.0,
            (num_samples - i) / max(sample_rate * 0.05, 1),
        )
        val = sum(
            (amplitude / len(freqs)) * math.sin(2 * math.pi * f * t) for f in freqs
        )
        samples.append(max(-32767, min(32767, int(fade * val * 32767))))
    return samples


def write_wav(filename, samples, sample_rate=SAMPLE_RATE):
    path = os.path.join(OUTPUT_DIR, filename)
    with wave.open(path, "w") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(sample_rate)
        packed = struct.pack(f"<{len(samples)}h", *samples)
        f.writeframes(packed)
    print(f"  OK {filename}  ({len(samples) // sample_rate:.2f}s)")


print("=== 生成占位音效 ===")

# sfx_click - 短促高频点击音
write_wav("sfx_click.wav", sine_wave(800, 0.08, amplitude=0.3))

# sfx_notification - 双音通知提示
notif = sine_wave(523, 0.12, amplitude=0.35) + sine_wave(659, 0.15, amplitude=0.35)
write_wav("sfx_notification.wav", notif)

# sfx_achievement - 上升三音成就感
ach = sine_wave(523, 0.10) + sine_wave(659, 0.10) + sine_wave(784, 0.25)
write_wav("sfx_achievement.wav", ach)

# sfx_error - 低沉双音错误提示
err = sine_wave(200, 0.10, amplitude=0.4) + sine_wave(150, 0.15, amplitude=0.4)
write_wav("sfx_error.wav", err)

# sfx_positive - 明亮上升和弦
pos = multi_tone([392, 494, 587], 0.20, amplitude=0.35)
write_wav("sfx_positive.wav", pos)

# sfx_negative - 沉闷下降音
neg = sine_wave(220, 0.12, amplitude=0.4) + sine_wave(185, 0.18, amplitude=0.35)
write_wav("sfx_negative.wav", neg)

# bgm 占位 WAV（需手动转 OGG）
c4, e4, g4 = 261.63, 329.63, 392.00
bgm = []
for chord_freqs, dur in [
    ([c4, e4, g4], 1.0),
    ([c4 * 1.5, e4 * 1.5, g4 * 1.5], 1.0),
    ([c4, e4, g4], 0.5),
    ([c4 * 0.75, e4 * 0.75, g4 * 0.75], 0.5),
]:
    bgm.extend(multi_tone(chord_freqs, dur, amplitude=0.18))
write_wav("bgm_main_PLACEHOLDER.wav", bgm)

print()
print("=== 完成！===")
print()
print("[!] BGM 需要额外转换为 OGG 格式才能在 Godot 中使用：")
print("    方法A - 用 Audacity（图形界面，免费）：")
print("      1. https://www.audacityteam.org/ 下载安装")
print("      2. 打开 bgm_main_PLACEHOLDER.wav")
print("      3. 文件 -> 导出 -> 导出为 OGG Vorbis")
print("      4. 文件名填 bgm_main，保存到同一目录")
print()
print("    方法B - 用 ffmpeg（命令行）：")
print("      ffmpeg -i bgm_main_PLACEHOLDER.wav resources/audio/bgm_main.ogg")
