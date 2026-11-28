"""Synthetic HTTP contract fixture; not the real licensed desktop server."""
import http.server, json, pathlib, subprocess, sys, threading
probe, fixture, output = map(pathlib.Path,sys.argv[1:4])
pdf=fixture.read_bytes(); calls=[]; errors=[]
state={"id":"form-fixture","fileName":"Fixture","status":"ready","fieldSchema":[{"id":"first","label":"First","type":"text"},{"id":"last","label":"Last","type":"text"},{"id":"signature","label":"Signature","type":"signature"}],"answers":{"last":"Existing"},"signatureData":"fixture-signature","profileId":"profile-fixture"}
class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self,*args):pass
    def reply(self,obj,code=200):
        data=json.dumps(obj).encode();self.send_response(code);self.send_header("Content-Type","application/json");self.send_header("Content-Length",str(len(data)));self.end_headers();self.wfile.write(data)
    def handle_route(self,method):
        path=self.path;calls.append((method,path))
        body=self.rfile.read(int(self.headers.get("Content-Length","0")))
        if method=="GET" and path=="/api/license/status":return self.reply({"status":"unactivated","trialRemaining":2,"trialLimit":3})
        if method=="GET" and path=="/api/forms":return self.reply([{k:state[k] for k in ("id","fileName","status")}])
        if method=="GET" and path=="/api/profiles":return self.reply([{"id":"profile-fixture","label":"Synthetic"}])
        if method=="POST" and path=="/api/forms/upload":
            assert self.headers["Content-Type"].startswith("multipart/form-data; boundary=") and b'name="pdf"' in body and pdf in body
            return self.reply({"formId":"form-fixture","status":"processing"})
        if method=="GET" and path=="/api/forms/form-fixture":return self.reply(state)
        if method=="GET" and path=="/api/forms/blocked-fixture":return self.reply(dict(state,id="blocked-fixture",status="ready"))
        if method=="POST" and path=="/api/autofill/apply":
            assert json.loads(body)=={"formId":"form-fixture","profileId":"profile-fixture","overwriteExisting":False}
            state["answers"].setdefault("first","Synthetic");return self.reply({"success":True})
        if method=="PUT" and path=="/api/forms/form-fixture/answers":
            payload=json.loads(body);assert payload["signatureData"]=="fixture-signature" and payload["profileId"]=="profile-fixture" and payload["answers"]["last"]=="Existing"
            state["answers"]=payload["answers"];return self.reply({"success":True})
        if method=="POST" and path=="/api/forms/form-fixture/generate":
            assert state["answers"]["first"]=="Edited synthetic";state["status"]="completed";return self.reply({"success":True,"status":"completed"})
        if method=="POST" and path=="/api/forms/blocked-fixture/generate":return self.reply({"requiresLicense":True},402)
        if method=="GET" and path=="/api/forms/form-fixture/download":
            self.send_response(200);self.send_header("Content-Type","application/pdf");self.send_header("Content-Length",str(len(pdf)));self.end_headers();self.wfile.write(pdf);return
        raise AssertionError("Unexpected request "+method+" "+path)
    def dispatch(self,method):
        try:self.handle_route(method)
        except Exception as e:errors.append(str(e));self.reply({"error":"fixture mismatch"},500)
    def do_GET(self):self.dispatch("GET")
    def do_POST(self):self.dispatch("POST")
    def do_PUT(self):self.dispatch("PUT")
with http.server.ThreadingHTTPServer(("127.0.0.1",0),Handler) as server:
    thread=threading.Thread(target=server.serve_forever,daemon=True);thread.start()
    try:
        subprocess.run([str(probe),str(server.server_port),str(fixture),str(output)],check=True,timeout=35)
        assert not errors,errors
        assert output.read_bytes()==pdf
        assert ("GET","/api/forms/blocked-fixture/download") not in calls
        assert calls.count(("POST","/api/forms/form-fixture/generate"))==1
        print("INDEPENDENT_HTTP_EXPORT_READBACK 4/4")
    finally:server.shutdown()
