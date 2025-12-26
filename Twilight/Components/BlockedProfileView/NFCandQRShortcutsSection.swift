import SwiftUI

struct NFCandQRShortcutsSection: View {
    @Binding var physicalUnblockNFCTagId: String?
    @Binding var showingGeneratedQRCode: Bool

    let isBlocking: Bool
    let onWriteProfile: (@escaping (String) -> Void) -> Void

    var body: some View {
        Section("NFC & QR Shortcuts") {
            // 1. Write NFC Tag
            Button(action: {
                onWriteProfile({ tagId in
                    physicalUnblockNFCTagId = tagId
                })
            }) {
                Label("Write New NFC Tag", systemImage: "tag.fill")
            }
            .disabled(isBlocking)

            // 2. Show QR Code
            Button(action: { showingGeneratedQRCode = true }) {
                Label("Show QR Code", systemImage: "qrcode")
            }
            .disabled(isBlocking)

            Text("Using these shortcuts will toggle your sleep status or wake you up if strict mode is enabled.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
