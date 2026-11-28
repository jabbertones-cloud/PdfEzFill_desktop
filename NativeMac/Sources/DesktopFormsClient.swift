import Foundation
import PDFKit
struct DesktopFormsClient {
    let http:DesktopHTTP
    init(port:Int){http=DesktopHTTP(port:port)}
    func license() async throws -> DesktopLicense {
        let status:DesktopLicense=try await http.json("api/license/status")
        guard ["active","unactivated","expired","invalid"].contains(status.status),status.trialLimit==3,(0...3).contains(status.trialRemaining) else{throw DesktopServiceError.invalid}
        return status
    }
    func forms() async throws -> [DesktopFormSummary]{try await http.json("api/forms")}
    func profiles() async throws -> [DesktopProfile]{try await http.json("api/profiles")}
    func form(_ id:String) async throws -> DesktopForm {
        let value:DesktopForm=try await http.json("api/forms/"+DesktopHTTP.segment(id))
        guard value.id==id,Set(value.fields.map(\.id)).count==value.fields.count else{throw DesktopServiceError.invalid};return value
    }
    func autofill(_ form:DesktopForm,profile:String) async throws -> DesktopForm {
        guard form.status=="ready" || form.status=="completed" else{throw DesktopServiceError.notReady}
        let result:DesktopActionReply=try await http.json("api/autofill/apply",method:"POST",body:JSONEncoder().encode(DesktopAutofill(formId:form.id,profileId:profile)))
        guard result.success else{throw DesktopServiceError.invalid};return try await self.form(form.id)
    }
    func save(_ form:DesktopForm,answers:[String:String]) async throws -> DesktopForm {
        guard form.status=="ready" || form.status=="completed" else{throw DesktopServiceError.notReady}
        let body=try JSONEncoder().encode(DesktopAnswers(answers:answers,signatureData:form.signatureData,profileId:form.profileId))
        _=try await http.data("api/forms/"+DesktopHTTP.segment(form.id)+"/answers",method:"PUT",body:body)
        let saved=try await self.form(form.id)
        guard saved.answers==answers,saved.signatureData==form.signatureData else{throw DesktopServiceError.invalid};return saved
    }
    func generate(_ form:DesktopForm,to url:URL) async throws {
        guard form.status=="ready" || form.status=="completed" else{throw DesktopServiceError.notReady}
        let path="api/forms/"+(try DesktopHTTP.segment(form.id))
        let result:DesktopActionReply=try await http.json(path+"/generate",method:"POST")
        guard result.success,result.status=="completed" else{throw DesktopServiceError.invalid}
        let data=try await http.data(path+"/download")
        guard let pdf=PDFDocument(data:data),!pdf.isLocked,pdf.pageCount>0 else{throw DesktopServiceError.document}
        try data.write(to:url,options:[.withoutOverwriting])
    }
}
