"""Makes build/narration.wav and build/timeline.json from narration.json.

Usage: python voice.py <kokoro-v1.0.onnx> <voices-v1.0.bin>   (needs kokoro-onnx and soundfile)
"""
import json, pathlib, sys
import numpy as np, soundfile as sf
from kokoro_onnx import Kokoro

SR, LEAD, LINE_GAP, CHAPTER_GAP, TAIL = 24000, 0.5, 0.35, 0.75, 1.5
here = pathlib.Path(__file__).parent
spec = json.loads((here / "narration.json").read_text())
tts = Kokoro(sys.argv[1], sys.argv[2])


def speak(text):
    spoken = text.replace("NutraVision", "Nootra Vision").replace("&", "and")
    audio, rate = tts.create(spoken, voice=spec["voice"], speed=spec["speed"], lang="en-us")
    assert rate == SR
    loud = np.flatnonzero(np.abs(audio) > 0.01)  # trim the silence Kokoro adds, so the gaps are ours
    return audio[max(loud[0] - 480, 0):loud[-1] + 1200]


out, t, chapters, lines = [np.zeros(int(LEAD * SR), np.float32)], LEAD, [], []
for n, chapter in enumerate(spec["chapters"]):
    chapters.append({"id": chapter["id"], "title": chapter["title"], "start": 0 if n == 0 else round(t - 0.35, 2)})
    for i, line in enumerate(chapter["lines"]):
        audio = speak(line["text"])
        lines.append({"id": line["id"], "text": line["text"], "start": round(t, 3), "end": round(t + len(audio) / SR, 3)})
        last = i == len(chapter["lines"]) - 1
        gap = int((CHAPTER_GAP if last else LINE_GAP) * SR)
        out += [audio, np.zeros(gap, np.float32)]
        t += (len(audio) + gap) / SR
out.append(np.zeros(int(TAIL * SR), np.float32))
audio = np.concatenate(out)
(here / "build").mkdir(exist_ok=True)
sf.write(here / "build/narration.wav", audio, SR)
timeline = {"duration": round(len(audio) / SR, 3), "chapters": chapters, "lines": lines}
(here / "build/timeline.json").write_text(json.dumps(timeline, indent=1))
print(timeline["duration"], [(c["title"], c["start"]) for c in chapters])
