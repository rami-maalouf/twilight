import SwiftUI

struct NFCandQRShortcutsSection: View {
    @Binding var useStrictWakeTag: Bool
    @Binding var physicalUnblockNFCTagId: String?
    @Binding var physicalUnblockQRCodeId: String?
    @Binding var showingGeneratedQRCode: Bool
    @Binding var showingPhysicalUnblockView: Bool

    let isBlocking: Bool
    let physicalReader: PhysicalReader
    let onWriteProfile: ((String) -> Void) -> Void

    var body: some View {
        Section("NFC & QR Shortcuts") {
            Toggle("Use separate tag to wake up", isOn: Binding(
                get: { useStrictWakeTag },
                set: { newValue in
                    useStrictWakeTag = newValue
                    if !newValue {
                        // Reset strict tags when disabling
                        physicalUnblockNFCTagId = nil
                        physicalUnblockQRCodeId = nil
                    }
                }
            ))
            .disabled(isBlocking)

            if !useStrictWakeTag {
                // Single Tag Mode
                if let _ = physicalUnblockNFCTagId {
                    HStack {
                        Label("Tag Configured", systemImage: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Spacer()
                        Button(action: { physicalUnblockNFCTagId = nil }) {
                            Image(systemName: "trash")
                                .foregroundColor(.red)
                        }
                    }
                } else {
                    Button(action: {
                        // Write URL AND Register Tag ID in one session
                        onWriteProfile({ tagId in
                            physicalUnblockNFCTagId = tagId
                        })
                    }) {
                        Label("Write & Register Tag", systemImage: "tag")
                    }
                    .disabled(isBlocking)
                }

                Button(action: { showingGeneratedQRCode = true }) {
                    Label("Show QR Code", systemImage: "qrcode")
                }
                .disabled(isBlocking)
            } else {
                // Separate Tags Mode

                // Sleep Tag (Just Write URL, no strict check needed usually)
                Button(action: { onWriteProfile { _ in } }) {
                    Label("Write Sleep Tag", systemImage: "tag")
                }
                .disabled(isBlocking)

                Button(action: { showingGeneratedQRCode = true }) {
                    Label("Show Sleep QR Code", systemImage: "qrcode")
                }
                .disabled(isBlocking)

                // Wake Tag (Strict Check)
                if let _ = physicalUnblockNFCTagId {
                    HStack {
                        Label("Wake Tag Configured", systemImage: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Spacer()
                        Button(action: { physicalUnblockNFCTagId = nil }) {
                            Image(systemName: "trash")
                                .foregroundColor(.red)
                        }
                    }
                } else {
                    Button(action: {
                        // Write URL + Register ID
                        onWriteProfile({ tagId in
                            physicalUnblockNFCTagId = tagId
                        })
                    }) {
                        Label("Write & Register Wake Tag", systemImage: "tag.fill")
                    }
                    .disabled(isBlocking)
                }

                // Wake QR (Strict Check)
                if let _ = physicalUnblockQRCodeId {
                    HStack {
                        Label("Wake QR Configured", systemImage: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Spacer()
                        Button(action: { physicalUnblockQRCodeId = nil }) {
                            Image(systemName: "trash")
                                .foregroundColor(.red)
                        }
                    }
                } else {
                    Button(action: {
                        showingPhysicalUnblockView = true
                    }) {
                        Label("Register Wake QR", systemImage: "qrcode.viewfinder")
                    }
                    .disabled(isBlocking)
                }

                Button(action: { showingGeneratedQRCode = true }) {
                    Label("Show Wake QR Code", systemImage: "qrcode")
                }
                .disabled(isBlocking)
            }
        }
    }
}
