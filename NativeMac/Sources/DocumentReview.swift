import SwiftUI
import PDFKit
struct DocumentReview: View {
    @State private var document: PDFDocument?
    @State private var fields: [FieldInfo] = []
    @State private var status = "Open a PDF to inspect its existing fields."
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("PdfEzFill").font(.largeTitle.bold()); Spacer()
                Button("Open PDF") { if let u = NativePicker.choose(types:[.pdf]) { open(u) } }
            }
            Text(status)
            HSplitView {
                if let document { PDFPreview(document: document).frame(minWidth: 380) }
                else { ContentUnavailableView("No document",systemImage:"doc") }
                List(fields) { field in
                    VStack(alignment:.leading) {
                        Text(field.name).font(.headline)
                        Text(field.value.isEmpty ? "Blank" : field.value).textSelection(.enabled)
                    }
                }.frame(minWidth:220)
            }
            Text("Inspection only. Automated filling, export and existing trial/license integration are not enabled. Original files are not written.").font(.caption).foregroundStyle(.secondary)
        }.padding()
    }
    private func open(_ url: URL) {
        document = nil; fields = []
        do { let doc = try PDFInspection.open(url); document = doc; fields = PDFInspection.fields(doc)
            status = "\(doc.pageCount) pages • \(fields.count) named widgets"
        } catch { status = "Unable to open PDF: " + error.localizedDescription }
    }
}
