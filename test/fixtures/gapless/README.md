The original transition fixtures are unmodified EveryAyah recordings from four production reciter collections.

`tool/audio_gap_samples.json` records source archive URLs, original folders and
filenames, hashes and upstream checksum state. The read-only PCM diagnostic in
`tool/audio_gap_diagnostic.py` uses these fixtures along with the production
Bismillah fixtures. See `docs/v5-gapless-validation.md` for measurements and limits.

The Al-Juhany 112:2 fixture exercises stereo polarity in the Android decoder.
Its source folder and checksum are recorded in [the Al-Juhany audit](../../../docs/v9-juhany-stereo.json).

The iOS [headphone regressions](../../../docs/v9-samsung-audio.md#earbud-playback-on-v2)
use these additional unmodified Al-Juhany originals. They belong to the test target only.

| Recording | Test case | SHA-256 |
| --- | --- | --- |
| 037164.mp3 | Missed between corrected ayahs | `43b6865168c8d25171226ea6b69a929db75664f6aa0fa4e217f0bb7e8ada1a3b` |
| 004088.mp3 | 22.05 kHz, weaker cancellation | `bf8061c85bf3c66634ac9295a8f329f1529cc14ad2a76054e23d6f1276340ba3` |
| 006094.mp3 | Polarity changes mid-ayah | `f49b5bf613fbb02c46ba9440e2f31a31eadd2421bf5d7b7d22c31e117c48caa3` |
