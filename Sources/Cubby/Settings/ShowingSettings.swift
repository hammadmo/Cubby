import CubbyKit
import SwiftUI

/// Settings › Showing: how hidden apps come back, and when they leave again.
struct ShowingSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            Picker("Clicking the chevron", selection: Binding(
                get: { model.chevronOpensBar },
                set: { model.setChevronOpensBar($0) }
            )) {
                Text("Shows hidden apps in the menu bar").tag(false)
                Text("Opens the Cubby bar").tag(true)
            }
        } footer: {
            Text("The Cubby bar lists hidden apps under the menu bar, so they stay reachable on a crowded menu bar or next to the notch.")
                .foregroundStyle(.secondary)
        }
        Section {
            Toggle("Show hidden apps when hovering over the menu bar", isOn: Binding(
                get: { model.state.showOnHover },
                set: { model.setShowOnHover($0) }
            ))
        } footer: {
            Text("Rest the pointer on an empty part of the menu bar. Apps leave once the pointer moves away and Hide again after runs out.")
                .foregroundStyle(.secondary)
        }
        Section {
            Picker("Hide again after", selection: Binding(
                get: { model.state.hideAgainAfter },
                set: { model.setHideAgainAfter($0) }
            )) {
                ForEach(CubbyState.hideAgainChoices, id: \.self) { seconds in
                    Text(seconds == 0 ? "Never" : "\(seconds) seconds").tag(seconds)
                }
            }
        } footer: {
            Text("Cubby waits while the pointer is in the menu bar or a menu is open.")
                .foregroundStyle(.secondary)
        }
    }
}
