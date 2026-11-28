import Foundation
guard CommandLine.arguments.count==4,let port=Int(CommandLine.arguments[1]) else{exit(2)}
let fixture=URL(fileURLWithPath:CommandLine.arguments[2]),output=URL(fileURLWithPath:CommandLine.arguments[3])
let client=DesktopFormsClient(port:port)
let license=try await client.license()
let existing=try await client.forms()
let profiles=try await client.profiles()
let upload=try await client.upload(fixture)
let form=try await client.form(upload.formId)
let filled=try await client.autofill(form,profile:"profile-fixture")
var answers=filled.answers ?? [:];answers["first"]="Edited synthetic"
let saved=try await client.save(filled,answers:answers)
try await client.generate(saved,to:output)
let bytes=try Data(contentsOf:output)
var denied=false
do{let blocked=try await client.form("blocked-fixture");try await client.generate(blocked,to:output.deletingLastPathComponent().appendingPathComponent("blocked.pdf"))}catch DesktopServiceError.entitlement{denied=true}
let checks=[license.trialRemaining==2,existing.count==1,profiles.first?.id=="profile-fixture",upload.formId=="form-fixture",filled.answers?["first"]=="Synthetic",filled.answers?["last"]=="Existing",saved.answers?["first"]=="Edited synthetic",saved.signatureData=="fixture-signature",!bytes.isEmpty,denied,!FileManager.default.fileExists(atPath:output.deletingLastPathComponent().appendingPathComponent("blocked.pdf").path)]
print("LICENSED_CONTRACT \(checks.filter{$0}.count)/\(checks.count)")
guard checks.allSatisfy({$0}) else{exit(1)}

