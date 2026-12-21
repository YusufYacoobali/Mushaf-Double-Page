#import <AVFoundation/AVFoundation.h>

/// For verified cancellation, invert the right channel or copy the left to both
/// outputs when polarity changes within the recording.
void JAInstallStereoPolarityMix(AVPlayerItem *item, BOOL useLeftChannel);
