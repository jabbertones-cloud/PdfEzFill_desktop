import Foundation
import PDFKit
guard CommandLine.arguments.count == 5, let port = Int(CommandLine.arguments[1]) else { exit(2) }
let fixture = URL(fileURLWithPath: CommandLine.arguments[2])
let work = URL(fileURLWithPath: CommandLine.arguments[3], isDirectory:true)
let mode = CommandLine.arguments[4]
let client = DesktopFormsClient(port:port)
struct ProfileInput:Encodable {
    let label="Synthetic native test"
    let fullName="Native Fixture"
    let email="fixture@example.invalid"
    let city="Tempe"
    let customFields=["firstName":"Native","lastName":"Fixture"]
}
struct TestFailure:Error {let message:String}
func require(_ condition:Bool,_ message:String)throws {if !condition {throw TestFailure(message:message)};print("PASS",message)}
func awaitForm(_ id:String)async throws->DesktopForm {
    for _ in 0..<90 {
        let form=try await client.form(id)
        if form.status=="ready" || form.status=="completed" {return form}
        if form.status=="error" {throw TestFailure(message:"Backend processing failed")}
        try await Task.sleep(for:.seconds(1))
    }
    throw TestFailure(message:"Backend processing timed out")
}
func field(_ form:DesktopForm,_ name:String)throws->String {
    guard let f=form.fields.first(where:{$0.label.caseInsensitiveCompare(name) == .orderedSame}) else {
        throw TestFailure(message:"Missing field "+name+"; available: "+form.fields.map{$0.label}.joined(separator:", "))
    }
    return f.id
}
do {
    let initial=try await client.license()
    try require(initial.status=="unactivated" && initial.trialRemaining==3,"fresh three-document trial")
    let profile:DesktopProfile=try await client.http.json("api/profiles",method:"POST",body:JSONEncoder().encode(ProfileInput()))
    let profiles=try await client.profiles()
    try require(profiles.contains(where:{$0.id==profile.id}),"real profile API readback")
    var ids:[String]=[]
    for i in 1...3 {
        let upload=try await client.upload(fixture)
        ids.append(upload.formId)
        let form=try await awaitForm(upload.formId)
        try require(form.fields.count>=6,"document \(i): actual field extraction")
        let first=try field(form,"First Name"),last=try field(form,"Last Name"),city=try field(form,"City")
        let spouse=try field(form,"Spouse First Name"),unmapped=try field(form,"Unmapped")
        let pre=try await client.save(form,answers:[last:"Preserve me"])
        var filled:DesktopForm
        do {
            filled=try await client.autofill(pre,profile:profile.id)
            try require(mode != "baseline" || i != 3,"document \(i): profile autofill accepted")
            try require(filled.answers?[first]=="Native","document \(i): first name populated")
            try require(filled.answers?[last]=="Preserve me","document \(i): manual answer preserved")
            try require(filled.answers?[city]=="Tempe","document \(i): city populated")
            try require(filled.answers?[spouse]==nil && filled.answers?[unmapped]==nil,"document \(i): no inappropriate matches")
        } catch DesktopServiceError.entitlement {
            guard mode=="baseline",i==3 else {throw TestFailure(message:"Unexpected profile autofill denial")}
            print("REPRODUCED_THIRD_TRIAL_AUTOFILL_402")
            filled=try await client.save(pre,answers:[first:"Native",last:"Preserve me",city:"Tempe"])
        }
        var answers=filled.answers ?? [:]
        answers[first]="Native \(i)"
        let saved=try await client.save(filled,answers:answers)
        let output=work.appendingPathComponent("filled-\(i).pdf")
        try await client.generate(saved,to:output)
        let license=try await client.license()
        try require(license.trialRemaining==3-i,"document \(i): trial accounting")
        try require(FileManager.default.fileExists(atPath:output.path),"document \(i): real PDF artifact")
    }
    do{_=try await client.upload(fixture);throw TestFailure(message:"Fourth upload unexpectedly permitted")}
    catch DesktopServiceError.entitlement {print("PASS fourth upload denied")}
    let final=try await client.license()
    try require(final.trialRemaining==0,"trial remains exhausted")
    try JSONEncoder().encode(ids).write(to:work.appendingPathComponent("form-ids.json"))
    print("REAL_NATIVE_CHAIN",mode,"PASS")
} catch {
    print("REAL_NATIVE_CHAIN",mode,"FAIL",String(describing:error))
    exit(1)
}
