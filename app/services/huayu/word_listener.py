import json
import sys

import mlx.core as mx
import mlx_whisper
from mlx_whisper.audio import SAMPLE_RATE, load_audio

MODEL = "mlx-community/whisper-large-v3-turbo"
HINTS = ("以下是臺灣的國語。", None)
LEADS = (0, SAMPLE_RATE * 2 // 5)


def hear(audio, lead, hint):
    result = mlx_whisper.transcribe(
        mx.pad(audio, (lead, 0)),
        path_or_hf_repo=MODEL,
        language="zh",
        temperature=0.0,
        condition_on_previous_text=False,
        initial_prompt=hint,
    )
    return result["text"]


def versions(path):
    audio = load_audio(path)
    return [hear(audio, lead, hint) for lead in LEADS for hint in HINTS]


print(json.dumps([versions(path) for path in sys.argv[1:]]))
