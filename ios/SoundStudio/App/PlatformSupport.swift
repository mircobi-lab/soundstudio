import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#endif

// Piccoli adattatori per usare lo stesso codice su iPhone, iPad e Mac.
extension View {
    @ViewBuilder
    func inlineNavigationTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    @ViewBuilder
    func urlInput() -> some View {
        #if os(iOS)
        self.keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        #else
        self.autocorrectionDisabled()
        #endif
    }

    @ViewBuilder
    func plainTextInput() -> some View {
        #if os(iOS)
        self.textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        #else
        self.autocorrectionDisabled()
        #endif
    }

    @ViewBuilder
    func halfSheet() -> some View {
        #if os(iOS)
        self.presentationDetents([.medium, .large])
        #else
        self
        #endif
    }

    /// Sul Mac i fogli modali non si ridimensionano da soli.
    @ViewBuilder
    func macSheetSize(width: CGFloat = 520, height: CGFloat = 560) -> some View {
        #if os(macOS)
        self.frame(minWidth: width, minHeight: height)
        #else
        self
        #endif
    }

    @ViewBuilder
    func sidebarWidth() -> some View {
        #if os(macOS)
        self.navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 360)
        #else
        self
        #endif
    }
}

extension UTType {
    static let chordPro = UTType(filenameExtension: "cho", conformingTo: .plainText) ?? .plainText
}

/// Documento usato dal pannello "Salva" del Mac.
struct ExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf, .chordPro, .plainText] }
    static var writableContentTypes: [UTType] { [.pdf, .chordPro, .plainText] }

    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

#if os(iOS)
/// Foglio di condivisione di iOS (Mail, AirDrop, File…).
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#else
/// Sul Mac l'esportazione usa il pannello "Salva": questa vista non viene mai mostrata.
struct ActivityView: View {
    let items: [Any]
    var body: some View { EmptyView() }
}
#endif
