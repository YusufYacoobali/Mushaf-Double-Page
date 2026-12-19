#ifndef MUSHAF_MP3_H
#define MUSHAF_MP3_H

#include <stdint.h>

// One instance on the serial decode worker, never on the render thread.
// A zero verse marks an introduction, standalone file or unjoinable source.
typedef struct MushafMp3 MushafMp3;
MushafMp3 *mushaf_mp3_create(void);
void mushaf_mp3_destroy(MushafMp3 *stream);

// Returns 1 for the continuous decoder, 0 for the platform decoder. The
// optional previous file only supplies inaudible history on a cold start.
int mushaf_mp3_begin(MushafMp3 *stream, const char *path, int verse,
                     const char *previous);
// Frames already rendered as the preceding clip's tail, for the playhead.
int mushaf_mp3_overlap(const MushafMp3 *stream);

// 44.1 kHz interleaved stereo. Returns frames, 0 at EOF, -1 on decoder error.
int mushaf_mp3_read(MushafMp3 *stream, int16_t *out, int capacity);
#endif
