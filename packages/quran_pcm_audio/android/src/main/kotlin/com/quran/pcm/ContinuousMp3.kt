package com.quran.pcm

/** One decoder per serial producer. The playback thread only sees owned PCM. */
internal class ContinuousMp3 : java.io.Closeable {
    private external fun nativeCreate(): Long
    private external fun nativeDestroy(handle: Long)
    private external fun nativeBegin(handle: Long, path: String, verse: Int, previous: String?): Boolean
    private external fun nativeOverlap(handle: Long): Int
    private external fun nativeRead(handle: Long, samples: ShortArray): Int

    private var handle = if (available) nativeCreate() else 0L

    fun begin(path: String, verse: Int, previous: String?) =
        handle != 0L && nativeBegin(handle, path, verse, previous)

    val overlap: Long get() = nativeOverlap(handle).toLong()

    fun decode(cancelled: () -> Boolean, emit: (ShortArray) -> Unit) {
        val buffer = ShortArray(3 * 1152 * 2)
        while (!cancelled()) {
            val frames = nativeRead(handle, buffer)
            check(frames >= 0) { "Invalid continuous MP3 frame" }
            if (frames == 0) break
            emit(buffer.copyOf(frames * 2))
        }
    }

    override fun close() {
        if (handle != 0L) nativeDestroy(handle)
        handle = 0L
    }

    private companion object {
        val available = try {
            System.loadLibrary("mushaf_mp3")
            true
        } catch (_: UnsatisfiedLinkError) {
            false // MediaCodec remains available on unsupported ABIs.
        }
    }
}
