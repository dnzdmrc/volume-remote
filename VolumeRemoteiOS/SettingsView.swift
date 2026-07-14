import SwiftUI
import VolumeRemoteShared

struct SettingsView: View {
    @Environment(AppTheme.self) var ds
    @ObservedObject var vm: SettingsViewModel
    @Binding var mirrorMode: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if ds.cuteMode {
                    cuteModeSection
                    Divider()
                        .background(ds.hairline)
                        .padding(.vertical, 4)
                }

                appearanceSection
                Divider()
                    .background(ds.hairline)
                    .padding(.vertical, 4)
                behaviourSection
                Divider()
                    .background(ds.hairline)
                    .padding(.vertical, 4)
                diagnosticsHeader
                collectButton
                if vm.iosSnapshot != nil || vm.macSnapshot != nil {
                    HStack(alignment: .top, spacing: 12) {
                        iosCard
                        macCard
                    }
                }
                if case .failed(let msg) = vm.state {
                    Text(msg)
                        .font(.system(size: ds.captionSize + 1, design: ds.fontDesign))
                        .foregroundColor(ds.danger)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 4)
                }
                Spacer(minLength: 40)
            }
            .padding(20)
        }
        .background(ds.background.ignoresSafeArea())
        .preferredColorScheme(ds.colorScheme)
    }
}
