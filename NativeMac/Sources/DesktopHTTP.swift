import Foundation
final class DesktopNoRedirect:NSObject,URLSessionTaskDelegate {
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping(URLRequest?)->Void){completionHandler(nil)}
}
struct DesktopHTTP {
    let port:Int
    private let session:URLSession
    init(port:Int) {
        self.port=port
        let c=URLSessionConfiguration.ephemeral;c.urlCache=nil;c.httpCookieStorage=nil;c.timeoutIntervalForRequest=60
        session=URLSession(configuration:c)
    }
    func data(_ path:String,method:String="GET",body:Data?=nil,type:String="application/json") async throws -> Data {
        guard (1024...65535).contains(port),let url=URL(string:"http://127.0.0.1:\(port)/"+path) else{throw DesktopServiceError.invalid}
        var request=URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData)
        request.httpMethod=method;request.httpBody=body
        if body != nil {request.setValue(type,forHTTPHeaderField:"Content-Type")}
        let (bytes,response)=try await session.data(for:request,delegate:DesktopNoRedirect())
        guard let http=response as? HTTPURLResponse,http.url==url else{throw DesktopServiceError.invalid}
        if http.statusCode==402{throw DesktopServiceError.entitlement}
        guard (200...299).contains(http.statusCode) else{throw DesktopServiceError.response(http.statusCode)}
        return bytes
    }
    func json<T:Decodable>(_ path:String,method:String="GET",body:Data?=nil) async throws -> T {
        try JSONDecoder().decode(T.self,from:await data(path,method:method,body:body))
    }
    static func segment(_ value:String)throws->String {
        guard value.range(of:#"^[A-Za-z0-9_-]{1,100}$"#,options:.regularExpression) != nil else{throw DesktopServiceError.invalid}
        return value
    }
}
