import Foundation
import PDFKit
struct FieldInfo: Identifiable {
    let id: String, name: String, value: String
}
enum PDFInspection {
    static func open(_ url: URL) throws -> PDFDocument {
        guard let doc = PDFDocument(url: url) else { throw CocoaError(.fileReadCorruptFile) }
        guard !doc.isLocked else { throw CocoaError(.fileReadNoPermission) }
        return doc
    }
    static func fields(_ doc: PDFDocument) -> [FieldInfo] {
        (0..<doc.pageCount).flatMap { page in
            (doc.page(at: page)?.annotations ?? []).enumerated().compactMap { index, annotation in
                guard let name = annotation.fieldName, !name.isEmpty else { return nil }
                return FieldInfo(id: "\(page):\(index)", name: name, value: annotation.widgetStringValue ?? "")
            }
        }
    }
}
