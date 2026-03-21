import SwiftUI

struct NFCandQRShortcutsSection: View {
    @Binding var physicalUnblockNFCTagId: String?
    @Binding var showingGeneratedQRCode: Bool
    @EnvironmentObject private var themeManager: ThemeManager

    let isBlocking: Bool
    let onWriteProfile: (@escaping (String) -> Void) -> Void

    var body: some View {
        Section("NFC & QR Shortcuts") {
            // 1. Write NFC Tag
            Button(action: {
                Analytics.track("Settings.Shortcuts.WriteNFC.Tapped")
                onWriteProfile({ tagId in
                    Analytics.track("Settings.Shortcuts.WriteNFC.Completed")
                    physicalUnblockNFCTagId = tagId
                })
            }) {
                Label("Write New NFC Tag", systemImage: "tag.fill")
            }
            .foregroundColor(themeManager.themeColor)
            .disabled(isBlocking)

            // 2. Show QR Code
            Button(action: {
                Analytics.track("Settings.Shortcuts.ShowQRCode.Tapped")
                showingGeneratedQRCode = true
            }) {
                Label("Show QR Code", systemImage: "qrcode")
            }
            .foregroundColor(themeManager.themeColor)
            .disabled(isBlocking)

            Text("Using these shortcuts will toggle your sleep status or wake you up if strict mode is enabled.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
