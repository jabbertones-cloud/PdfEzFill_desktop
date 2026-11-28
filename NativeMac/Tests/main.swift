import Foundation
import PDFKit
let file = URL(fileURLWithPath:CommandLine.arguments[1])
let doc = try PDFInspection.open(file)
let fields = PDFInspection.fields(doc)
let expected = ["First Name":"José","Last Name":"Existing","City":"東京","Email Address":"synthetic@example.invalid","Spouse First Name":"","Unmapped":""]
let observed = Dictionary(uniqueKeysWithValues:fields.map{($0.name,$0.value)})
var reject = false
do { _ = try PDFInspection.open(file.deletingLastPathComponent().appendingPathComponent("does-not-exist.pdf")) } catch {reject = true}
let checks = [doc.pageCount == 1, fields.count == 6, observed == expected, Set(fields.map(\.id)).count == 6,reject]
print("RESULT \(checks.filter{$0}.count)/\(checks.count)")
guard checks.allSatisfy({$0}) else {exit(1)}
