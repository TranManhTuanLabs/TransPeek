import Defaults
import SwiftUI

/// Developer/Testing card: one embed point, movable to About later.
struct DeveloperSettingsView: View {
    @Default(.paidFeaturesTestEnabled) private var paidFeaturesTestEnabled
    @Default(.appTextSize) private var appTextSize

    var body: some View {
        // Paid features test toggle with fixed description in both states.
        Section {
            Toggle("Paid features (test)", isOn: $paidFeaturesTestEnabled)
            Text("Turn on to test paid features as if they were unlocked. Turn off to test the free experience. This switch is for testing only.")
                .font(.settingsCaption(appTextSize: appTextSize))
                .foregroundStyle(.secondary)
        } header: {
            Text("Developer / Testing")
        }
    }
}

/// Shared gate read for paid-feature checks during testing.
enum PaidFeaturesTest {
    // ON behaves as unlocked for testing; OFF is the free experience.
    static var isUnlockedForTesting: Bool { Defaults[.paidFeaturesTestEnabled] }
}
