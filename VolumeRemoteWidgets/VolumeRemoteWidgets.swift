import WidgetKit
import SwiftUI

@main
struct VolumeRemoteWidgetsBundle: WidgetBundle {
    var body: some Widget {
        SmallVolumeWidget()
        SmallStatusWidget()
        MediumPlaybackWidget()
        MediumVolumeWidget()
        LockCircularVolumeWidget()
        LockRectangularVolumeWidget()
        LockRectangularPlaybackWidget()
        LockInlineVolumeWidget()
    }
}
