#!/usr/bin/env python3
"""生成随包附带的示例音频（16-bit 单声道 WAV）。

课程工程里的示例曲目必须能被 AVAudioFile 真正解码：早期用单字节占位文件时，
引擎解不出 PCM 流，播放相关的验证全部失效——所以这里合成真实波形。

用法：
    python3 scripts/make-sample-audio.py App/Resources/SampleAudio
"""

import math
import struct
import sys
import wave
from pathlib import Path

SAMPLE_RATE = 22_050

TRACKS = [
    # (文件名, 时长秒, 基频Hz)
    ("01-morning-light.wav", 12.0, 220.0),
    ("02-quiet-harbor.wav", 9.0, 277.18),
    ("03-night-train.wav", 15.0, 329.63),
]


def write_tone(path: Path, seconds: float, base_hz: float) -> None:
    frames = bytearray()
    total = int(seconds * SAMPLE_RATE)

    for index in range(total):
        t = index / SAMPLE_RATE
        # 主音 + 两个泛音，音量随时间缓慢起伏，避免听感像纯提示音
        envelope = 0.55 + 0.35 * math.sin(2 * math.pi * 0.25 * t)
        sample = (
            math.sin(2 * math.pi * base_hz * t)
            + 0.4 * math.sin(2 * math.pi * base_hz * 2 * t)
            + 0.2 * math.sin(2 * math.pi * base_hz * 3 * t)
        )
        value = int(32767 * 0.28 * envelope * sample / 1.6)
        frames += struct.pack("<h", max(-32768, min(32767, value)))

    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(SAMPLE_RATE)
        handle.writeframes(bytes(frames))


def main() -> int:
    target = Path(sys.argv[1] if len(sys.argv) > 1 else "App/Resources/SampleAudio")
    for name, seconds, hz in TRACKS:
        write_tone(target / name, seconds, hz)
        print(f"wrote {target / name} ({seconds:.0f}s @ {hz}Hz)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
