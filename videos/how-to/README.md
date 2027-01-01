# How-to video

The video in the app (More › How to use the app): `ios/NutraVision/Resources/how-to.mp4` and its poster.

- `narration.json`: what the voice says, which is also the captions. `voice.py` turns it into speech and a timeline.
- `screens.js`: the app's screens. Four are simulator screenshots from `../nutravision-explainer/assets`; the others are
  drawn from the SwiftUI code. To use a screenshot instead, call `real('file')`, and give its taps a `point`.
- `shots.js`: which screen shows when, and where to tap. `page.html` draws a frame, `render.mjs` films it.

To make it again (needs Chrome and ffmpeg; the two voice files are on the
[kokoro-onnx releases page](https://github.com/thewh1teagle/kokoro-onnx/releases/tag/model-files-v1.0)):

```bash
pip install kokoro-onnx soundfile && npm install
python voice.py kokoro-v1.0.onnx voices-v1.0.bin
node render.mjs 12 40     # look at single moments first
node render.mjs
cp build/how-to.mp4 build/how-to-poster.jpg ../../ios/NutraVision/Resources/
```

Then copy the chapter times that `voice.py` prints to `HowToChapters.swift`.

Licences: Kokoro-82M voice Apache 2.0, Inter font SIL OFL 1.1 (`Inter-OFL.txt`), Lucide icons ISC. No music.
