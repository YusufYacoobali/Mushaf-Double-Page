#import "StereoAudioMix.h"
#import <MediaToolbox/MediaToolbox.h>

typedef struct {
    AudioStreamBasicDescription format;
    BOOL useLeftChannel;
} StereoTapState;

static void initialize(MTAudioProcessingTapRef tap, void *info, void **storage) {
    StereoTapState *state = calloc(1, sizeof(StereoTapState));
    if (state) state->useLeftChannel = info != NULL;
    *storage = state;
}

static void finalize(MTAudioProcessingTapRef tap) {
    free(MTAudioProcessingTapGetStorage(tap));
}

static void prepare(MTAudioProcessingTapRef tap, CMItemCount maxFrames, const AudioStreamBasicDescription *format) {
    StereoTapState *state = MTAudioProcessingTapGetStorage(tap);
    if (state) state->format = *format;
}

static void process(MTAudioProcessingTapRef tap, CMItemCount requested, MTAudioProcessingTapFlags flags,
                    AudioBufferList *buffers, CMItemCount *frames, MTAudioProcessingTapFlags *flagsOut) {
    *frames = 0;
    *flagsOut = 0;
    if (MTAudioProcessingTapGetSourceAudio(tap, requested, buffers, flagsOut, NULL, frames) != noErr) return;
    const StereoTapState *state = MTAudioProcessingTapGetStorage(tap);
    if (!state) return;
    const AudioStreamBasicDescription *format = &state->format;
    if (format->mFormatID != kAudioFormatLinearPCM || format->mChannelsPerFrame != 2 || !format->mBytesPerFrame ||
        (format->mFormatFlags & kAudioFormatFlagIsBigEndian) || *frames <= 0) return;
    const BOOL planar = (format->mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0;
    if (buffers->mNumberBuffers != (planar ? 2 : 1)) return;
    const AudioBuffer left = buffers->mBuffers[0], right = buffers->mBuffers[planar ? 1 : 0];
    const size_t stride = planar ? 1 : 2, start = planar ? 0 : 1;
    if (!right.mData || right.mNumberChannels != stride) return;
    size_t count = MIN((size_t)*frames, right.mDataByteSize / format->mBytesPerFrame);
    if (state->useLeftChannel) {
        if (!left.mData || left.mNumberChannels != stride) return;
        count = MIN(count, left.mDataByteSize / format->mBytesPerFrame);
    }
    if ((format->mFormatFlags & kAudioFormatFlagIsFloat) && format->mBitsPerChannel == 32 &&
        format->mBytesPerFrame == stride * sizeof(float)) {
        const float *source = left.mData;
        float *samples = right.mData;
        for (size_t i = 0; i < count * stride; i += stride) {
            samples[i + start] = state->useLeftChannel ? source[i] : -samples[i + start];
        }
    } else if ((format->mFormatFlags & kAudioFormatFlagIsSignedInteger) && format->mBitsPerChannel == 16 &&
               format->mBytesPerFrame == stride * sizeof(int16_t)) {
        const int16_t *source = left.mData;
        int16_t *samples = right.mData;
        for (size_t i = 0; i < count * stride; i += stride) {
            samples[i + start] = state->useLeftChannel ? source[i] : (int16_t)MIN(INT16_MAX, -samples[i + start]);
        }
    }
}

void JAInstallStereoPolarityMix(AVPlayerItem *item, BOOL useLeftChannel) {
    AVAssetTrack *track = [item.asset tracksWithMediaType:AVMediaTypeAudio].firstObject;
    if (!track) return;
    // MediaToolbox packs this struct on 4-byte boundaries. Assign the callbacks
    // at runtime so the arm64 linker never needs unaligned pointer fixups.
    MTAudioProcessingTapCallbacks callbacks = {0};
    callbacks.version = kMTAudioProcessingTapCallbacksVersion_0;
    static char leftChannelMarker;
    callbacks.clientInfo = useLeftChannel ? &leftChannelMarker : NULL;
    callbacks.init = initialize;
    callbacks.finalize = finalize;
    callbacks.prepare = prepare;
    callbacks.process = process;
    MTAudioProcessingTapRef tap = NULL;
    if (MTAudioProcessingTapCreate(kCFAllocatorDefault, &callbacks, kMTAudioProcessingTapCreationFlag_PreEffects, &tap) != noErr) return;
    AVMutableAudioMixInputParameters *input = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
    input.audioTapProcessor = tap;
    CFRelease(tap);
    AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
    mix.inputParameters = @[input];
    item.audioMix = mix;
}
