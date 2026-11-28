import Foundation
import PDFKit
extension DesktopFormsClient {
    func upload(_ url:URL) async throws -> DesktopUploadReply {
        let info=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
        guard info.isRegularFile==true,info.isSymbolicLink != true,let size=info.fileSize,(1...25_000_000).contains(size),let doc=PDFDocument(url:url),!doc.isLocked,doc.pageCount>0 else{throw DesktopServiceError.document}
        let boundary="SMAT-"+UUID().uuidString
        var data=Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"pdf\"; filename=\"document.pdf\"\r\nContent-Type: application/pdf\r\n\r\n".utf8)
        data.append(try Data(contentsOf:url,options:.mappedIfSafe));data.append(Data("\r\n--\(boundary)--\r\n".utf8))
        let response=try await http.data("api/forms/upload",method:"POST",body:data,type:"multipart/form-data; boundary="+boundary)
        let result=try JSONDecoder().decode(DesktopUploadReply.self,from:response)
        _=try DesktopHTTP.segment(result.formId)
        guard result.status=="processing" || result.status=="ready" else{throw DesktopServiceError.invalid}
        return result
    }
}
