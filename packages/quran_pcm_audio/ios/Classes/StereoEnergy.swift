enum StereoCorrection: String {
    case original, inverted, leftOnly
}

/// Quiet passages contribute in proportion to their energy instead of getting
/// a separate vote on the polarity of the whole recording.
struct StereoEnergy {
    private(set) var frames = 0
    private var leftSum = 0.0
    private var rightSum = 0.0
    private var power = 0.0
    private var sumPower = 0.0

    mutating func add(left: UnsafePointer<Float>, right: UnsafePointer<Float>, count: Int) {
        for i in 0..<count {
            let l = Double(left[i]), r = Double(right[i])
            leftSum += l
            rightSum += r
            power += l * l + r * r
            sumPower += (l + r) * (l + r)
        }
        frames += count
    }

    /// Fraction of the original stereo energy that survives averaging the
    /// channels. Remove DC independently so silence or bias cannot opt in.
    private func retainedPower(sampleRate: Double) -> Double? {
        let count = Double(frames)
        guard count >= 0.9 * sampleRate, count > 0 else { return nil }
        let stereo = (power - (leftSum * leftSum + rightSum * rightSum) / count) / 2
        guard stereo >= count * 0.0001 else { return nil } // -40 dBFS
        let sum = leftSum + rightSum
        let mono = (sumPower - sum * sum / count) / 4
        return mono / stereo
    }

    func correction(sampleRate: Double, tail: StereoEnergy? = nil) -> StereoCorrection {
        guard let first = retainedPower(sampleRate: sampleRate) else { return .original }
        // At least 10 dB of cancellation, including the 22.05 kHz 4:88–99 files.
        let opposed = 0.1
        if let last = tail?.retainedPower(sampleRate: sampleRate) {
            // 6:94 changes polarity mid-recording. A whole-file flip would
            // cancel the beginning. One intact channel preserves both parts.
            if (first >= 0.8 && last <= opposed) || (last >= 0.8 && first <= opposed) {
                return .leftOnly
            }
            guard last <= opposed else { return .original }
        }
        return first <= opposed ? .inverted : .original
    }
}
