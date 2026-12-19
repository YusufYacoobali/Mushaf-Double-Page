#include <jni.h>
#include "MushafMp3.h"

#define BRIDGE(method) Java_com_quran_pcm_ContinuousMp3_##method
#define STREAM ((MushafMp3 *)(intptr_t)handle)

JNIEXPORT jlong JNICALL BRIDGE(nativeCreate)(JNIEnv *env, jobject instance) {
    return (jlong)(intptr_t)mushaf_mp3_create();
}

JNIEXPORT void JNICALL BRIDGE(nativeDestroy)(JNIEnv *env, jobject instance, jlong handle) {
    mushaf_mp3_destroy(STREAM);
}

JNIEXPORT jboolean JNICALL BRIDGE(nativeBegin)(JNIEnv *env, jobject instance, jlong handle,
                                              jstring path, jint verse, jstring previous) {
    const char *file = (*env)->GetStringUTFChars(env, path, NULL);
    if (!file) return JNI_FALSE;
    const char *prior = previous ? (*env)->GetStringUTFChars(env, previous, NULL) : NULL;
    int ok = (!previous || prior) && mushaf_mp3_begin(STREAM, file, verse, prior);
    if (prior) (*env)->ReleaseStringUTFChars(env, previous, prior);
    (*env)->ReleaseStringUTFChars(env, path, file);
    return ok ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT jint JNICALL BRIDGE(nativeOverlap)(JNIEnv *env, jobject instance, jlong handle) {
    return mushaf_mp3_overlap(STREAM);
}

JNIEXPORT jint JNICALL BRIDGE(nativeRead)(JNIEnv *env, jobject instance, jlong handle, jshortArray out) {
    enum { capacity = 3 * 1152 };
    int16_t pcm[capacity * 2];
    if ((*env)->GetArrayLength(env, out) < capacity * 2) return -1;
    int frames = mushaf_mp3_read(STREAM, pcm, capacity);
    if (frames > 0) (*env)->SetShortArrayRegion(env, out, 0, frames*2, pcm);
    return frames;
}
