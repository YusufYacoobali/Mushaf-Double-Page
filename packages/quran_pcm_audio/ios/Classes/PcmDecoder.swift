import AVFoundation

/// Core Audio decodes original MP3 packets and their declared packet-table
/// priming/remainder. No guessed delay or amplitude trimming is applied.
enum PcmDecoder {
    static func decode(stream: OpaquePointer, cancelled: () -> Bool, emit: (AVAudioPCMBuffer) -> Void) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        let capacity = 3 * 1152
        var samples = [Int16](repeating: 0, count: 2 * capacity)
        while !cancelled() {
            let frames = Int(mushaf_mp3_read(stream, &samples, Int32(capacity)))
            if frames == 0 { return }
            guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
                  let channels = buffer.floatChannelData else { throw PcmError.invalidRecording }
            buffer.frameLength = AVAudioFrameCount(frames)
            for i in 0..<frames {
                channels[0][i] = Float(samples[2*i]) / 32768
                channels[1][i] = Float(samples[2*i+1]) / 32768
            }
            emit(buffer)
        }
    }

    static func suffix(_ input: AVAudioPCMBuffer, dropping: AVAudioFrameCount) -> AVAudioPCMBuffer {
        let count = input.frameLength - dropping
        let result = AVAudioPCMBuffer(pcmFormat: input.format, frameCapacity: count)!
        result.frameLength = count
        for channel in 0..<Int(input.format.channelCount) {
            result.floatChannelData![channel].update(from: input.floatChannelData![channel].advanced(by: Int(dropping)), count: Int(count))
        }
        return result
    }
    static func decode(path: String, correction: StereoCorrection = .original, cancelled: @escaping () -> Bool, emit: (AVAudioPCMBuffer) -> Void) throws {
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: path), commonFormat: .pcmFormatFloat32, interleaved: false)
        let source = file.processingFormat
        guard source.channelCount == 1 || source.channelCount == 2 else { throw PcmError.invalidRecording }
        // AVAudioFile can report EOF either as zero frames or as OSStatus -39
        // on the read after the final buffer. Do not use file.length to trim
        // MP3s: it can be an estimate. Both paths must keep the last short read.
        var receivedAudio = false
        var atEnd = false
        func read(_ capacity: AVAudioFrameCount) throws -> AVAudioPCMBuffer? {
            guard !atEnd else { return nil }
            guard let buffer = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: capacity) else {
                throw PcmError.invalidRecording
            }
            do {
                try file.read(into: buffer, frameCount: capacity)
            } catch let error as NSError where receivedAudio &&
                error.domain == NSOSStatusErrorDomain && error.code == Int(kAudioFileEndOfFileError) {
                atEnd = true
                return nil
            }
            guard buffer.frameLength > 0 else {
                atEnd = true
                return nil
            }
            receivedAudio = true
            return buffer
        }
        // Only the queue probe opts a recording in. Never modify upmixed mono.
        let restore = correction != .original && source.channelCount == 2
        func deliver(_ buffer: AVAudioPCMBuffer) {
            if restore { StereoPolarity.restore(buffer, correction: correction) }
            emit(buffer)
        }
        let target = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        if source.sampleRate == target.sampleRate && source.channelCount == target.channelCount {
            while !cancelled() {
                let ended: Bool = try autoreleasepool {
                    guard let buffer = try read(4096) else { return true }
                    deliver(buffer)
                    return false
                }
                if ended { return }
            }
            return
        }
        guard let converter = AVAudioConverter(from: source, to: target) else { throw PcmError.invalidRecording }
        converter.primeMethod = .none
        var readError: Error?
        while !cancelled() {
            let ended: Bool = try autoreleasepool {
                let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: 4096)!
                var error: NSError?
                let status = converter.convert(to: output, error: &error) { requested, status in
                    if cancelled() { status.pointee = .endOfStream; return nil }
                    do {
                        guard let input = try read(min(requested, 4096)) else {
                            status.pointee = .endOfStream
                            return nil
                        }
                        status.pointee = .haveData
                        return input
                    } catch {
                        readError = error; status.pointee = .endOfStream; return nil
                    }
                }
                if let error = readError { throw error }
                if let error = error { throw error }
                if output.frameLength > 0 { deliver(output) }
                if status == .error { throw PcmError.invalidRecording }
                return status == .endOfStream
            }
            if ended { return }
        }
    }
}
