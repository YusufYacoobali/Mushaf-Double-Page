# Progressive continuous EveryAyah playback

## Activation and delivery scope

On iOS a single, unrepeated ayah without a separate introduction goes directly
to the vendored `just_audio` player. The repository finishes and validates the
local MP3 and checks any required stereo correction before playback starts.
That selection never starts the PCM engine or waits for an engine failure.

Android and iOS selections with multiple recordings, including repeats and
separate introductions, use continuous PCM. Native setup, decode, output,
route or stall failures can hand off to the file player. Android also keeps
its PCM path for single ayahs. EveryAyah remains the recording provider.

The implementation covers the native engines, progressive producer, existing
cursor modes and fallback. **Physical iPhone/Android output, energy, thermal and
long-session performance acceptance is still required.** Default activation is
not a claim that those measurements have been performed. The Linux environment
cannot build or run the Apple implementation.

| Milestone | Implementation | Validation |
| --- | --- | --- |
| A: native engine | Shared Layer III decoder and platform decoders in `quran_pcm_audio`, with Android AudioTrack and iOS AVAudioEngine output | Native sample tests and Android compile checks. Apple XCTest requires macOS |
| B: progressive producer | Existing repository scheduler, first-recording startup, bounded native FIFO/scheduling and short-recording reuse | Delayed-next-download regression; native runtime tests below |
| C: playback modes | Existing controller/cursor, ranges, full surahs, queues, introductions, finite/infinite repeats, navigation, background handler and Journey | Existing regression suite plus continuous backend contract tests |
| D: reliability | Generation cancellation, paused intent, played-frame clock, bounded resources, dispose-before-fallback | Long repeat, boundary, startup, seek and fallback regressions |
| E: activation | Default for both mobile platforms, legacy fallback retained | Physical-device acceptance remains outstanding |

## Ownership and data flow

`QuranAudioController` remains the only selection, repetition and intent state
machine. `QuranAudioHandler` remains the sole audio_service/media-control bridge.
`AudioPlaybackBackend` exposes prepare, queue, finish, play, pause, stop, seek,
position/state/error streams and disposal. `JustAudioBackend` wraps the existing
vendored player. `ContinuousPcmBackend` transfers paths, occurrence IDs and
commands through a MethodChannel; PCM never crosses Flutter's UI isolate.

The controller requests the first recording and starts preparing its immediate
neighbour in parallel. If both are ready when native preparation begins, they
enter the same PCM queue together. Otherwise playback starts with the first
recording alone. The rolling window looks ahead three occurrences. The shared
two-request scheduler still reserves capacity for urgent playback.

Native workers decode and append incrementally. All native playback items are
PCM chunks within one output, rather than separate MP3 playback items. Ordinary
ayah/repeat/surah transitions do not call pause, play, seek, stop or prepare.
`finishQueue` distinguishes a finite selection's real EOF from a temporary shortage
of downloaded recordings. A shortage reports Buffering and retains the output.

## Formats and integrity

Both engines use a stable 44,100 Hz stereo output. Android uses signed 16-bit PCM;
iOS uses non-interleaved float PCM. Compatible recordings avoid resampling. Mono
and different rates are converted without recreating output.

### Joining EveryAyah cuts

Some files are consecutive sections of one encoded MP3. The opening frame of
an ayah may refer to compressed data stored at the end of the previous ayah.
Resetting the decoder at that boundary loses audio even with a full PCM queue.
Both producers use the same Layer III decoder for these joins. The vendored
[`minimp3`](https://github.com/lieff/minimp3/tree/1e6bba12c4e0a9dbe6f6df3f2b63948afd408a13)
source is CC0 and lives beside `MushafMp3.c` inside the CocoaPods source tree.
Android builds the same code with CMake and a small JNI bridge.

* Only consecutive numbered ayahs from the same surah can join. Introductions,
  per-ayah repeats, standalone selections and polarity-corrected files reset
  the decoder. A range loop starts a fresh stream.
* Inspect complete, constant-rate Layer III packets at 44.1 or 22.05 kHz.
  Require matching format, frame padding cadence and an exact match between
  addressable main data and the next frame's back pointer. Account for a single
  ancillary byte only if the same packet layout occurs twice inside each file.
  Leave independent
  encodes, gapless metadata and uncertain transitions to the platform.
* Count an unambiguous, byte-identical suffix and prefix of up to 32 packets
  once. Credit those samples to the next ayah's playhead without requeuing them.
  No quiet-audio trimming, fades, speed changes or silence insertion.
* On a mid-surah start, a cached predecessor may supply up to 16 packets of
  discarded decoder history. It is never downloaded for this purpose. If a
  start needs missing history, use the platform decoder for this file and
  prime from its tail for the next verified join.
* Keep just the previous and incoming compressed clips during a transition,
  each capped at 8 MiB plus packet offsets. Release the previous clip after
  validation. Emit up to 3,456 stereo frames per chunk. Context-dependent
  PCM bypasses the short-file cache. The original offline files are unchanged.

Run `python .github/scripts/tests/test_continuous_mp3.py` with a C compiler.
Set `DOSSARY_86` to a directory containing the original `086001.mp3` through
`086017.mp3` to include the optional At-Tariq regression. The fixture has ten
duplicated packets at the first join. After accounting for them once, the test
compares all 3,088,512 stereo frames with the verified single-stream input.

### Platform decoding

Android uses MediaExtractor and MediaCodec. Only extractor-declared encoder
delay/padding may be removed. Those values are zeroed in the codec configuration
so the explicit bounded trimmer is the sole owner. Streaming linear resampling retains
its phase and last source frame across codec chunks, and has an exact rational
output count. Device regressions compare native counts with independent FFmpeg
references from the existing unmodified EveryAyah fixtures. Decoder implementations
must still be compared on representative physical devices, especially their
gapless metadata handling and non-44.1 kHz output fidelity.

iOS uses Core Audio's incremental `AVAudioFile` MP3 decoder, including its native
packet-table priming/remainder handling. `AVAudioConverter` handles differing
formats; compatible stereo PCM is scheduled directly. Apple native decoder/count
and converter verification remains a macOS/device acceptance requirement.

The Stage-A WAV tool and proof target remain development-only reference
tools. They do not implement production startup or offline caching.

## Resource limits

The controller and native metadata queues retain at most six occurrences. The
default rolling budget is eight seconds, configurable in the backend constructor
from one to fifteen seconds. Long recordings are read incrementally; codec output
is handed off in chunks of at most 4,096 output frames.

Android has a bounded producer FIFO and a separate nonblocking AudioTrack writer.
AudioTrack's hardware-facing buffer is the greater of 100 ms or twice the native
minimum, rather than an eight-second startup threshold. iOS budgets all buffers
retained by AVAudioPlayerNode against the same rolling window. The decode worker
waits on a condition variable for capacity; neither platform blocks its real-time
rendering thread on download, conversion, channel traffic or Flutter work.

Each native generation also has an LRU cache of at most two seconds and eight
short recordings. Repetition reuses the same PCM arrays/buffers where eligible.
Longer recordings use the canonical MP3 cache and incremental re-decoding. Cache
and rolling limits are separate: the default retained PCM budget is approximately
ten seconds, plus one worker chunk and Android's hardware-facing buffer. This is
roughly 1.8 MB of Android PCM or 3.6 MB of iOS PCM; these are **calculated bounds,
not measured process RSS** and exclude codec/engine/framework overhead.

Stop, selection replacement, fallback and Flutter-engine teardown cancel producers,
wake blocked workers and release native output. Position timers stop when output
is absent. No temporary PCM files or persistent uncompressed cache are created.

## Timeline, clock and controls

Each native row contains an occurrence ID, exact starting output frame, actual
decoded frames and, after EOF, exclusive ending frame. The ID maps back to the
controller's reciter, recording identity, surah, ayah/introduction, verse repeat
and range cycle. A long recording's duration can remain unknown until its EOF is
decoded; no duration estimate is substituted. Consumed rows and source definitions
are pruned, including during infinite repetition.

The clock measures presentation rather than queue writes. Android prefers a
fresh AudioTimestamp, capped by played frames, with playback-head/wrap handling
and a frozen paused clock. Stale timestamps cannot extrapolate across an underrun.
iOS maps the player-node rendering clock through scheduled chunks, accounts for
downstream output latency and reconciles data-played-back callbacks. Actual
speaker/Bluetooth latency and route-dependent accuracy still need measurement.

iOS scheduling, completions and its 50 ms clock timer run on a dedicated serial
output queue; main only copies snapshots for Flutter telemetry. See
[iOS UI contention](ios-pcm-ui-contention.md) for thread ownership, diagnostics,
the Tasbeeh regression and outstanding device verification.

Position telemetry is throttled to 10 Hz. Half-open frame intervals select the
logical cursor; the UI inherits this update cadence, not per-sample notification
precision. Existing metadata, highlighting, page following and Journey consume
that same cursor. Repeated recordings retain distinct occurrence identities.

Manual navigation and in-ayah seeking may flush/reposition output. They re-decode
from cached compressed input, discard only frames before the requested seek point,
and preserve Play/Pause intent. They never require a full-selection decode or WAV.
Finite EOF is retained across a seek. Seeking within already-scheduled PCM is a
possible later optimization; current navigation favors a deterministic restart
from the requested recording and frame.

On iOS, playback activates the shared speech session before preparing the engine
so it connects to the active route. Pause and Stop invalidate a pending start.
The native plugins share the existing audio focus and foreground service.
Notification, lock-screen, Bluetooth, noisy-route and interruption commands
still reach the same controller. Interruption end does not grant permission to
resume. Route changes that invalidate Apple's scheduled output enter recovery.

## Recovery

The rendered occurrence, its repeat counters and the user’s play or pause intent
govern recovery. A stalled UI clock prompts a fresh sample of the native output
worker. An advancing clock or queue gets another watchdog interval. If the last
queued ayah has played completely and the next download is still in flight,
the repository owns the timeout. A failed download closes the playable prefix
so native completion triggers the normal retry at the missing ayah.

For an unfinished occurrence with a verified source and rendered frame, the
controller recreates the same decoder once and discards exactly the frames
already presented. A second failure, an install failure or an unavailable
checkpoint releases native output before handing the current occurrence to the
legacy player. For the same recording, the controller passes the last confirmed
playback time to that player, even if the replacement decoder failed while
discarding the prefix. Cross-decoder seeking is time-based and can differ by
samples. A new recording or an unavailable checkpoint starts at zero.
Cancellation generations reject late events and focus requests.

Development logs identify the recording, occurrence, counters, generation,
rendered position, queue depth, native error and recovery decision.
See the [v9 source and device measurements](v9-validation.md).

## Reproduce validation

```sh
flutter analyze
flutter test
git diff --check
python3 -m unittest discover -s tool -p 'test_*.py'
flutter build apk --debug
cd android
./gradlew :quran_pcm_audio:testDebugUnitTest
./gradlew :quran_pcm_audio:connectedDebugAndroidTest
```

The JVM suite checks exact equal-rate sample ordering, mono/quiet preservation,
chunk-independent resampling/counts, metadata trimming and cache bounds/reuse.
Android instrumentation uses the original repository fixtures, independently
computed FFmpeg frame counts and a real AudioTrack. It checks bounded PCM,
continuous occurrence frame ranges, played-frame progression, finite EOF and Pause.
It is not a speaker output capture or battery measurement.

On a macOS machine with Flutter/Xcode/CocoaPods:

```sh
flutter build ios --simulator --debug
xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:RunnerTests test CODE_SIGNING_ALLOWED=NO
```

Choose an installed simulator. RunnerTests includes incremental exact stereo/quiet
sample comparison, missing-input failure and an AVAudioEngine occurrence timeline
test. Then build/run on a physical iPhone; simulator output cannot certify routes.

For added-gap measurements, use `tool/everyayah_transition_probe.md`. The probe
now defaults to continuous PCM. `AUDIO_TRANSITION_LEGACY=true` selects the diagnostic
legacy baseline; `AUDIO_TRANSITION_CONTROL=true` plays the unsplit control through
just_audio. These selectors apply only to that synthetic test target. Its recorded
first-rendered event is a 10 Hz telemetry measurement, not an acoustic onset time.
Capture and analyze actual output using the existing Python landmark analyzer.

Before calling device acceptance complete, measure cold/cached first audible
startup, additional boundary gap against the decoded reference, CPU/RSS, decode
throughput, battery/thermal load and underruns on iPhone and Android. Include the
Yasser 55:1–10 proof originals, all 22 reciters' available recordings, different
source formats, Bismillah, repetitions, long Al-Baqarah/Surah Queues, seek, reciter
replacement, offline/error recovery, speaker/wired/Bluetooth routes, background
controls, calls, disconnection and both Mushaf editions. Preserve natural recorded
quiet; the acceptance metric is **additional output gap**, not total silence.

## Validation results for this delivery

Checks on 7 November 2026:

| Check | Result |
| --- | --- |
| `flutter analyze --no-pub` | No issues |
| Full `flutter test --no-pub` | **419 passed**, two existing artifact/product-mode checks skipped in the default run |
| Separate product-mode proof guard check | Passed; the old WAV proof remains development-only |
| Python audio tools | **8 passed** |
| Existing native C queue tests, ASan/UBSan | Passed |
| Android debug APK | Built, including generated registration of the new native plugin |
| Native Android JVM tests | **6 passed**; 0.198 s test runtime |
| Android 10/API 29 emulator instrumentation | **2 passed**; 69.936 s total reported runtime on software emulation |
| `git diff --check` | Clean |
| iOS build and XCTest | Unavailable: Linux host has no Xcode/macOS SDK |

Native Android decoding matched independent FFmpeg frame counts exactly for
Alafasy 112:1 (**128,639** frames), Husary 112:4 (**358,272**), Shaatree 113:5
(**201,600**) and Minshawy Mujawwad 112:3 (**546,048**). The real AudioTrack
test played three consecutive Alafasy occurrences through one output, ended at
**385,917** frames, retained exact adjacent occurrence bounds, stayed below
**66,150** queued frames with a one-second producer budget, and froze its clock
during a 250 ms Pause. Test runtime includes decoding, setup and software-emulator
overhead; it is not a production startup or decode-throughput measurement.

The first emulator runs could not query the device API level during slow software
boot. After boot, a session-only `ddmlib.getprop.timeout.sec=60` accommodated slow
property reads and both native tests completed. No such emulator setting is added
to the application. No physical phone, output capture, acoustic onset/gap, CPU,
battery or thermal measurements were available. Apple compilation and native
MP3/converter validation remain outstanding. Default activation follows the user
request; these device-validation limits remain explicit.
