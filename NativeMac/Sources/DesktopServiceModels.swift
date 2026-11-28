import Foundation
struct DesktopLicense:Decodable {let status:String;let trialRemaining:Int;let trialLimit:Int}
struct DesktopFormSummary:Decodable,Identifiable {let id:String;let fileName:String;let status:String}
struct DesktopProfile:Decodable,Identifiable {let id:String;let label:String?}
struct DesktopField:Decodable,Identifiable {let id:String;let label:String;let type:String;let options:[String]?}
struct DesktopForm:Decodable {
    let id:String;let fileName:String;let status:String
    let fieldSchema:[DesktopField]?
    let effectiveFields:[DesktopField]?
    let answers:[String:String]?
    let signatureData:String?
    let profileId:String?
    var fields:[DesktopField]{effectiveFields ?? fieldSchema ?? []}
}
struct DesktopUploadReply:Decodable {let formId:String;let status:String}
struct DesktopActionReply:Decodable {let success:Bool;let status:String?}
struct DesktopAutofill:Encodable {let formId:String;let profileId:String;let overwriteExisting=false}
struct DesktopAnswers:Encodable {let answers:[String:String];let signatureData:String?;let profileId:String?}
enum DesktopServiceError:LocalizedError {
    case invalid,entitlement,response(Int),document,notReady
    var errorDescription:String? {
        switch self {
        case .invalid:"Choose a valid local service port or form."
        case .entitlement:"The existing PdfEzFill service requires a license or available trial."
        case .response(let code):"Local PdfEzFill service returned HTTP \(code)."
        case .document:"The service did not return a readable PDF."
        case .notReady:"The form is not ready. Refresh its processing status."
        }
    }
}
