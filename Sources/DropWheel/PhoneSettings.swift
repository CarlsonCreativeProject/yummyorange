import AppKit
import CoreImage
import SwiftUI

/// Settings › iPhone: the Sync with iPhone switch (off until turned on), how the iPhone is linked while it is on, and
/// where to get the iPhone app (a code its camera reads, which also opens the App Store page when clicked).
struct PhoneSettingsPane: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject private var phone = PhoneSettingsModel.shared

    static let appStore = URL(string: "https://apps.apple.com/app/id6842053011")!

    var body: some View {
        Form {
            Section {
                Toggle(isOn: model.syncWithIPhone) {
                    SettingLabel("Sync with iPhone",
                                 "Copy on your iPhone, paste on this Mac, and the other way round. Both need the same Apple Account.")
                }
                if model.syncWithIPhone.wrappedValue {
                    LabeledContent {
                        Text(phone.status).foregroundStyle(.secondary)
                    } label: {
                        SettingLabel(phone.name, phone.why?.text)
                    }
                    if let why = phone.why, let fix = why.fix, let url = why.url {
                        HStack {
                            Spacer(minLength: 0)
                            Button(fix) { NSWorkspace.shared.open(url) }
                        }
                    }
                }
            }
            Section {
                HStack(spacing: 16) {
                    SettingLabel("YummyOrange for iPhone", "Free on the App Store. Point your iPhone’s camera at the code.")
                    Spacer(minLength: 0)
                    Button { NSWorkspace.shared.open(Self.appStore) } label: {
                        QRCode(url: Self.appStore).frame(width: 76, height: 76)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open YummyOrange for iPhone on the App Store")
                }
            }
        }
    }
}

/// What the pane shows of sync, following it only while Settings is open (a transfer changes it many times a second).
final class PhoneSettingsModel: ObservableObject {
    static let shared = PhoneSettingsModel()
    private var observer: NSObjectProtocol?

    private init() {
        observer = NotificationCenter.default.addObserver(forName: PhoneSync.changed, object: nil, queue: .main) { [weak self] _ in
            if SettingsModel.followsLiveChanges() { self?.objectWillChange.send() }
        }
    }

    var name: String { PhoneSync.shared.phoneName }
    /// "Wi-Fi", "Bluetooth", "Cable", "iCloud", or "Looking…".
    var status: String { PhoneSync.shared.status }
    /// Why it isn't linked, and where that's fixed. nil while linked.
    var why: PhoneSync.Why? { PhoneSync.shared.why }
}

/// A QR code, black on white with its quiet margin, sharp at any size (dark mode too: cameras need the light ground).
struct QRCode: View {
    let url: URL

    var body: some View {
        Group {
            if let image = Self.image(url) {
                Image(nsImage: image).interpolation(.none).resizable().padding(6).background(Color.white)
            } else {
                Color.white
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    static func image(_ url: URL) -> NSImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(url.absoluteString.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage,
              let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: cg, size: output.extent.size)
    }
}
