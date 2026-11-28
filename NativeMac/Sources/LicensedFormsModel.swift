import SwiftUI
import Observation
@MainActor @Observable final class LicensedFormsModel {
    var port=5000;var license:DesktopLicense?;var forms:[DesktopFormSummary]=[];var profiles:[DesktopProfile]=[]
    var form:DesktopForm?;var answers:[String:String]=[:];var formID="";var profileID="";var busy=false
    var status="Connect to the existing local PdfEzFill desktop service."
    private var connectedPort:Int?
    var client:DesktopFormsClient?{guard connectedPort==port else{return nil};return DesktopFormsClient(port:port)}
    func run(_ work:()async throws->Void)async {
        guard !busy else{return};busy=true;defer{busy=false}
        do{try await work()}catch{status=error.localizedDescription}
    }
    func connect()async {
        await run{license=nil;forms=[];profiles=[];form=nil;answers=[:];formID="";profileID="";connectedPort=nil
            let c=DesktopFormsClient(port:port);license=try await c.license();connectedPort=port
            status="Connected to local service. Existing entitlement rules apply."
            do{forms=try await c.forms();profiles=try await c.profiles()}catch{status="Connected. Library unavailable: "+error.localizedDescription}
        }
    }
    func load()async {await run{guard let client else{throw DesktopServiceError.invalid};form=nil;answers=[:];accept(try await client.form(formID))}}
    func upload(_ url:URL)async {await run{guard let client else{throw DesktopServiceError.invalid};form=nil;answers=[:];let r=try await client.upload(url);formID=r.formId;status="Uploaded. Refresh to check OCR progress.";accept(try await client.form(r.formId))}}
    func fill()async {await run{guard let client,let form,!profileID.isEmpty else{throw DesktopServiceError.invalid};accept(try await client.autofill(form,profile:profileID))}}
    func save()async {await run{guard let client,let form else{throw DesktopServiceError.invalid};accept(try await client.save(form,answers:answers))}}
    func export(_ url:URL)async {await run{guard let client,let form else{throw DesktopServiceError.invalid};let saved = answers == (form.answers ?? [:]) ? form : try await client.save(form,answers:answers);accept(saved);try await client.generate(saved,to:url);status="PDF exported through existing license gate."}}
    private func accept(_ value:DesktopForm){form=value;formID=value.id;answers=value.answers ?? [:];status=value.fileName+" • "+value.status}
}
