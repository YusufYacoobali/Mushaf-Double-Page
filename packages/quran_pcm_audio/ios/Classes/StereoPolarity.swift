import AVFoundation

enum StereoPolarity {
    /// Read short recordings sequentially. Bound the probe for longer ayahs
    /// while checking both ends for a polarity change within the recording.
    static func correction(url: URL) throws -> StereoCorrection {
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = file.processingFormat
        guard file.fileFormat.streamDescription.pointee.mFormatID == kAudioFormatMPEGLayer3,
              format.channelCount == 2 else { return .original }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else {
            throw PcmError.invalidRecording
        }
        func measure(_ limit: Int) throws -> StereoEnergy {
            var energy = StereoEnergy()
            while energy.frames < limit {
                let request = min(Int(buffer.frameCapacity), limit - energy.frames)
                do {
                    try file.read(into: buffer, frameCount: AVAudioFrameCount(request))
                } catch let error as NSError where energy.frames > 0 &&
                    error.domain == NSOSStatusErrorDomain && error.code == Int(kAudioFileEndOfFileError) {
                    break // Core Audio can signal EOF after the final partial buffer.
                }
                if buffer.frameLength == 0 { break }
                guard let channels = buffer.floatChannelData else { throw PcmError.invalidRecording }
                energy.add(left: channels[0], right: channels[1], count: Int(buffer.frameLength))
            }
            guard energy.frames > 0 else { throw PcmError.emptyRecording }
            return energy
        }

        let rate = format.sampleRate
        let window = Int(rate * 6)
        if file.length <= Int64(2 * window) {
            return try measure(2 * window).correction(sampleRate: rate)
        }
        let first = try measure(window)
        file.framePosition = file.length - Int64(window)
        return first.correction(sampleRate: rate, tail: try measure(window))
    }

    static func restore(_ buffer: AVAudioPCMBuffer, correction: StereoCorrection) {
        guard correction != .original, buffer.format.channelCount == 2,
              let channels = buffer.floatChannelData else { return }
        let count = Int(buffer.frameLength)
        if correction == .leftOnly {
            channels[1].update(from: channels[0], count: count)
        } else {
            for frame in 0..<count { channels[1][frame] = -channels[1][frame] }
        }
    }
}
