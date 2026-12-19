#include "MushafMp3.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// lieff/minimp3 1e6bba12c4e0a9dbe6f6df3f2b63948afd408a13 (CC0).
// Compile once per platform. Do not export a second copy of the codec API.
#define MINIMP3_IMPLEMENTATION
#define MINIMP3_ONLY_MP3
#define mp3dec_init mushaf_internal_mp3dec_init
#define mp3dec_decode_frame mushaf_internal_mp3dec_decode_frame
#include "minimp3.inc"

enum { maxBytes = 8 * 1024 * 1024, maxOverlap = 32, history = 16 };
typedef struct {
    uint8_t *data;
    int *offsets;
    int count, rate, bitrate;
} Clip;

struct MushafMp3 {
    mp3dec_t decoder;
    Clip clip;
    int verse, index, warm, overlap;
    int16_t last[2];
    int haveLast;
};

static void release_clip(Clip *clip) {
    free(clip->data);
    free(clip->offsets);
    memset(clip, 0, sizeof(*clip));
}

MushafMp3 *mushaf_mp3_create(void) {
    return calloc(1, sizeof(MushafMp3));
}

void mushaf_mp3_destroy(MushafMp3 *s) {
    if (s) release_clip(&s->clip);
    free(s);
}

static const uint8_t *packet(const Clip *c, int i) {
    return c->data + c->offsets[i];
}

static const uint8_t *side(const uint8_t *p) {
    return p + 4 + (HDR_IS_CRC(p) ? 2 : 0);
}

static int back_pointer(const uint8_t *p) {
    const uint8_t *b = side(p);
    return HDR_TEST_MPEG1(p) ? (b[0] << 1) | (b[1] >> 7) : b[0];
}

// MPEG Layer III part2_3_length specifies the number of main-data bits used
// by each granule/channel. Only an exact reservoir match can continue a cut.
static int remaining_bytes(const Clip *c, int frame) {
    const uint8_t *p = packet(c, frame), *b = side(p);
    int mono = HDR_IS_MONO(p), v1 = HDR_TEST_MPEG1(p);
    int bits = v1 ? (mono ? 18 : 20) : (mono ? 9 : 10);
    int size = v1 ? (mono ? 17 : 32) : (mono ? 9 : 17);
    int used = 0;
    for (int i = 0; i < (mono ? 1 : 2) * (v1 ? 2 : 1); ++i) {
        int n = bits / 8;
        int value = (b[n] << 16) | (b[n+1] << 8);
        if (n+2 < size) value |= b[n+2];
        used += (value >> (12 - (bits & 7))) & 4095;
        bits += v1 ? 59 : 63;
    }
    return (int)(packet(c, frame+1) - b) - size + back_pointer(p) - (used+7)/8;
}

static int compatible(const uint8_t *a, const uint8_t *b) {
    return hdr_compare(a, b) && HDR_IS_MONO(a) == HDR_IS_MONO(b)
        && HDR_IS_CRC(a) == HDR_IS_CRC(b)
        && hdr_bitrate_kbps(a) == hdr_bitrate_kbps(b);
}

// Only complete constant-rate Layer III cuts at native or half output rate.
// Never strip per-file gapless metadata. Leave other encodings to the OS.
static int load_clip(Clip *c, const char *path) {
    FILE *fp = fopen(path, "rb");
    if (!fp) return 0;
    long bytes = fseek(fp, 0, SEEK_END) == 0 ? ftell(fp) : -1;
    if (bytes < 64 || bytes > maxBytes || fseek(fp, 0, SEEK_SET) != 0) {
        fclose(fp);
        return 0;
    }
    uint8_t *data = c->data = malloc((size_t)bytes);
    int ok = data && fread(data, 1, (size_t)bytes, fp) == (size_t)bytes;
    fclose(fp);
    if (!ok) return 0;
    int start = 0, end = (int)bytes;
    if (!memcmp(data, "ID3", 3)) {
        int tag = 0;
        for (int k = 6; k < 10; ++k) {
            if (data[k] & 128) return 0;
            tag = tag * 128 + data[k];
        }
        start = 10 + tag + ((data[5] & 16) ? 10 : 0);
        if (start > end-64) return 0;
        for (int k = 10; k <= start-8; ++k) {
            if (!memcmp(data+k, "iTunSMPB", 8)) return 0;
        }
    }
    if (end >= 128 && !memcmp(data + end-128, "TAG", 3)) end -= 128;
    if (start > end-64) return 0;
    const uint8_t *first = data + start;
    // 0xfb/fa = MPEG-1, 0xf3/f2 = MPEG-2, Layer III, with/without CRC.
    if (!hdr_valid(first) || (first[1] & 0xf6) != 0xf2 || !(first[2] >> 4)) return 0;
    c->rate = (int)hdr_sample_rate_hz(first);
    if (c->rate != 44100 && c->rate != 22050) return 0;
    c->bitrate = (int)hdr_bitrate_kbps(first);
    int minSize = hdr_frame_bytes(first, 0);
    if (minSize < 48) return 0;
    for (int k = 4; k <= 40; ++k) {
        if (!memcmp(first+k,"Xing",4) || !memcmp(first+k,"Info",4)
            || !memcmp(first+k,"VBRI",4)) return 0;
    }
    int limit = (end-start)/minSize;
    c->offsets = malloc((size_t)(limit+1) * sizeof(int));
    if (!c->offsets) return 0;
    int pos = start;
    while (pos < end) {
        if (!data[pos] && end-pos <= 2048) {
            for (int k = pos; k < end; ++k) if (data[k]) return 0;
            break;
        }
        if (pos > end-4 || c->count >= limit || !compatible(first, data+pos)) return 0;
        int size = minSize + hdr_padding(data+pos);
        if (size > end-pos) return 0;
        c->offsets[c->count++] = pos;
        pos += size;
    }
    c->offsets[c->count] = pos;
    for (int i = 0; i < c->count; ++i) {
        if (remaining_bytes(c,i) < 0) return 0;
    }
    return c->count >= history;
}

// A continuous CBR encoder alternates frame sizes on a fixed fractional
// byte clock. Check phase across the join, in addition to the reservoir.
// Two arbitrary adjacent MP3s with similar headers are not sufficient.
static int cadence(const Clip *a, int start, int *phase, int *lo, int *hi) {
    for (int i = start; i < a->count; ++i) {
        *phase += (a->offsets[i+1] - a->offsets[i])*44100 - 144000*a->bitrate;
        if (*phase < *lo) *lo = *phase;
        if (*phase > *hi) *hi = *phase;
        if (*hi - *lo >= 44100) return 0;
    }
    return 1;
}

// Some encoders leave an ancillary byte before the next granule. Accept that
// layout only when the exact frame sizes, unused bytes and next back pointer
// recur inside BOTH files. A one-byte tolerance alone can hide a bad splice.
static int has_ancillary_pattern(const Clip *c, int left, int right, int back) {
    int matches = 0;
    for (int i = 0; i+1 < c->count; ++i) {
        if (c->offsets[i+1]-c->offsets[i] == left &&
            c->offsets[i+2]-c->offsets[i+1] == right &&
            back_pointer(packet(c,i+1)) == back && remaining_bytes(c,i) == back+1 &&
            ++matches == 2) return 1;
    }
    return 0;
}

static int join(const Clip *a, const Clip *b) {
    if (!a->count || !compatible(packet(a,0), packet(b,0))
        || !back_pointer(packet(b,0))) return -1;
    if (a->count == b->count && a->offsets[a->count]-a->offsets[0] ==
        b->offsets[b->count]-b->offsets[0] &&
        !memcmp(packet(a,0), packet(b,0), (size_t)(a->offsets[a->count]-a->offsets[0]))) return -1;
    int overlap = 0;
    for (int n = 1; n <= maxOverlap && n < a->count && n < b->count; ++n) {
        int bytes = b->offsets[n] - b->offsets[0];
        if (a->offsets[a->count] - a->offsets[a->count-n] == bytes
            && memcmp(packet(a,a->count-n), packet(b,0), (size_t)bytes) == 0) {
            if (overlap) return -1; // Ambiguous repeating pattern.
            overlap = n;
        }
    }
    int back = back_pointer(packet(b,overlap));
    int available = remaining_bytes(a,a->count-1);
    if (!back || available < back) return -1;
    int phase = 0, lo = 0, hi = 0;
    if (!cadence(a,0,&phase,&lo,&hi) || !cadence(b,overlap,&phase,&lo,&hi)) return -1;
    // The MPEG-1 reservoir has a nine-bit address, MPEG-2 only eight.
    int limit = HDR_TEST_MPEG1(packet(a,0)) ? 511 : 255;
    if (available == back || back == limit) return overlap;
    if (available != back+1) return -1;
    int left = a->offsets[a->count]-a->offsets[a->count-1];
    int right = b->offsets[overlap+1]-b->offsets[overlap];
    return has_ancillary_pattern(a,left,right,back) &&
           has_ancillary_pattern(b,left,right,back) ? overlap : -1;
}

static int decode(MushafMp3 *s, const Clip *c, int i, int16_t *pcm) {
    mp3dec_frame_info_t info = {0};
    int bytes = c->offsets[i+1] - c->offsets[i];
    int n = mp3dec_decode_frame(&s->decoder, packet(c,i), bytes, pcm, &info);
    if (!n || info.frame_bytes != bytes || info.frame_offset || info.hz != c->rate
        || n != (c->rate == 44100 ? 1152 : 576)) return 0;
    if (info.channels == 1) {
        for (int k = n-1; k >= 0; --k) pcm[2*k+1] = pcm[2*k] = pcm[k];
    }
    if (c->rate == 22050) {
        // Retain interpolation history across file boundaries.
        int16_t last[] = { pcm[2*n-2], pcm[2*n-1] };
        for (int k = n-1; k >= 0; --k) {
            for (int ch = 1; ch >= 0; --ch) {
                int x = pcm[2*k+ch];
                int before = k ? pcm[2*k+ch-2] : (s->haveLast ? s->last[ch] : x);
                pcm[4*k+ch+2] = (int16_t)x;
                pcm[4*k+ch] = (int16_t)((before+x)/2);
            }
        }
        memcpy(s->last, last, sizeof(last));
        s->haveLast = 1;
    }
    return 1;
}

// Only needed after a cold start or seek. Discard the injected history,
// never a guessed amount of silence or any samples of the requested verse.
static int prime(MushafMp3 *s, const Clip *c, int end) {
    if (end < history) return 0;
    int16_t scratch[2304];
    int good = 0;
    memset(&s->decoder, 0, sizeof(s->decoder));
    s->haveLast = 0;
    for (int i = end-history; i < end; ++i) {
        good = decode(s,c,i,scratch) ? good+1 : 0;
    }
    return good >= 3;
}

int mushaf_mp3_begin(MushafMp3 *s, const char *path, int verse, const char *previous) {
    if (!s) return 0;
    s->overlap = 0;
    Clip next = {0};
    if (!verse || !path || !load_clip(&next, path)) {
        release_clip(&next);
        release_clip(&s->clip);
        s->verse = s->warm = 0;
        return 0;
    }
    int resume = s->warm && s->index == s->clip.count && verse == s->verse+1
        && verse/1000 == s->verse/1000;
    int skip = resume ? join(&s->clip, &next) : -1;
    int ready = skip >= 0 && s->decoder.reserv >= back_pointer(packet(&next,skip));
    if (!ready) {
        memset(&s->decoder, 0, sizeof(s->decoder));
        s->haveLast = 0;
        skip = 0;
        int phase = 0, lo = 0, hi = 0;
        ready = verse%1000 == 1 && !back_pointer(packet(&next,0))
            && cadence(&next,0,&phase,&lo,&hi);
        if (!ready && previous && *previous && !s->verse && verse%1000 > 1) {
            Clip prior = {0};
            if (load_clip(&prior, previous)) {
                int repeated = join(&prior,&next);
                ready = repeated >= 0 && prime(s,&prior,prior.count-repeated)
                    && s->decoder.reserv >= back_pointer(packet(&next,0));
            }
            release_clip(&prior);
        }
    }
    release_clip(&s->clip);
    s->clip = next;
    s->verse = verse;
    s->index = ready ? skip : next.count;
    s->overlap = skip * 1152;
    // The original platform player owns an unverified opening, but a
    // verified successor can still use this file's exact tail as context.
    s->warm = ready || prime(s,&s->clip,s->clip.count);
    return ready;
}

int mushaf_mp3_overlap(const MushafMp3 *s) {
    return s ? s->overlap : 0;
}

int mushaf_mp3_read(MushafMp3 *s, int16_t *out, int capacity) {
    if (!s || !out || capacity < 1152 || !s->warm) return -1;
    int written = 0;
    while (s->index < s->clip.count && written <= capacity-1152) {
        if (!decode(s, &s->clip, s->index, out+2*written)) {
            s->warm = 0;
            return -1;
        }
        written += 1152;
        ++s->index;
    }
    return written;
}
