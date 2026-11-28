import base64,hashlib,json,os,pathlib as P,secrets,socket,sqlite3,subprocess as S,sys,time,urllib.request,urllib.error
from pypdf import PdfReader
import argparse, shutil, tempfile, platform
here=P.Path(__file__).resolve().parent
parser=argparse.ArgumentParser(description="Run the real PDFEzFill backend with synthetic data and the actual native Swift client.")
parser.add_argument("--backend",type=P.Path,default=here.parents[2])
parser.add_argument("--work",type=P.Path)
args=parser.parse_args()
repo=args.backend.resolve()
app=here.parents[1]
mode="candidate"
if args.work:
 work=args.work.resolve();work.mkdir(exist_ok=False)
else:
 work=P.Path(tempfile.mkdtemp(prefix="pdfezfill-real-native-"))
assert (repo/"dist/index-desktop.cjs").is_file(), "Build the real server first"
print("ISOLATED_TEST_ARTIFACTS",work,flush=True)
fixture=work/"input.pdf"
fixture.write_bytes(base64.b64decode((app/"Tests/fixture.pdf.b64").read_text()))
initial=hashlib.sha256(fixture.read_bytes()).hexdigest()
node=shutil.which("node");py=sys.executable
assert node, "Node runtime required"
def new_port():
 with socket.socket() as s:s.bind(("127.0.0.1",0));return s.getsockname()[1]
def wait_ready(child,url):
 for _ in range(80):
  if child.poll() is not None:raise RuntimeError("service exited before readiness: "+str(child.returncode))
  try:
   with urllib.request.urlopen(url,timeout=1) as res:
    if res.status==200:return
  except (OSError,urllib.error.URLError):pass
  time.sleep(.25)
 raise RuntimeError("service readiness timed out")
def run():
 port,ocr=new_port(),new_port();assert port!=ocr
 env={"PATH":str(P.Path(node).parent)+":/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin","HOME":str(work),"TMPDIR":str(work),"NODE_ENV":"production","DESKTOP_MODE":"true","PORT":str(port),"SQLITE_DB_PATH":str(work/"test.db"),"LOCAL_STORAGE_PATH":str(work/"storage"),"LICENSE_KEY_PATH":str(work/"license.json"),"ENCRYPTION_SECRET":secrets.token_hex(32),"APP_ROOT":str(repo),"DETECTOR_SERVICE_URL":"http://127.0.0.1:"+str(ocr),"OCR_SERVICE_URL":"http://127.0.0.1:"+str(ocr),"OCR_PORT":str(ocr),"OCR_ENGINE":"tesseract","AUTO_FIELD_DETECTION":"true","VLM_ENABLED":"false","NO_PROXY":"127.0.0.1,localhost"}
 swift=work/"swift-probe";entry=work/"main.swift";entry.write_bytes((here/"main.swift").read_bytes())
 S.run(["swiftc","-target",platform.machine()+"-apple-macos14.0",*[str(app/"Sources"/(n+".swift")) for n in ["DesktopServiceModels","DesktopHTTP","DesktopFormsClient","DesktopUpload"]],str(entry),"-o",str(swift)],check=True,timeout=45)
 with (work/"ocr.log").open("w") as ocrlog,(work/"backend.log").open("w") as nlog:
  side=S.Popen([py,str(repo/"server/python/ocr_service.py")],cwd=repo/"server/python",env=env,stdout=ocrlog,stderr=S.STDOUT)
  backend=None
  try:
   wait_ready(side,env["OCR_SERVICE_URL"]+"/health")
   print("EXACT_PYTHON_SIDECAR_READY",flush=True)
   backend=S.Popen([node,str(repo/"dist/index-desktop.cjs")],cwd=repo,env=env,stdout=nlog,stderr=S.STDOUT)
   wait_ready(backend,"http://127.0.0.1:"+str(port)+"/api/license/status")
   print("REAL_PINNED_DESKTOP_BACKEND_READY",flush=True)
   proc=S.run([str(swift),str(port),str(fixture),str(work),"candidate"],capture_output=True,text=True,timeout=210)
   (work/"swift.log").write_text(proc.stdout+proc.stderr)
   print(proc.stdout,flush=True)
   if proc.returncode:raise RuntimeError("native chain failed")
   assert hashlib.sha256(fixture.read_bytes()).hexdigest()==initial
   ids=json.loads((work/"form-ids.json").read_text())
   records=[]
   with sqlite3.connect(work/"test.db") as db:
    count=db.execute("SELECT count(*) FROM forms").fetchone()[0];assert count==3,count
    assert db.execute("SELECT count(*) FROM forms WHERE status='completed'").fetchone()[0]==3
    assert db.execute("SELECT count(*) FROM license WHERE license_key IS NOT NULL").fetchone()[0]==0
    for i,fid in enumerate(ids,1):
     path=work/f"filled-{i}.pdf";r=PdfReader(path);fields=r.get_fields()
     wanted={"First Name":f"Native {i}","Last Name":"Preserve me","City":"Tempe"}
     observed={k:fields[k].get("/V") for k in wanted}
     assert observed==wanted,(i,observed)
     assert (fields["Spouse First Name"].get("/V") or "")==""
     assert (fields["Unmapped"].get("/V") or "")==""
     assert len(r.pages)==1
     row=db.execute("SELECT status,ocr_confidence,processing_details,field_schema FROM forms WHERE id=?",(fid,)).fetchone()
     fields=json.loads(row[3])
     assert len(fields)==6 and len({f["id"] for f in fields})==6
     assert all(f.get("acroName") and f["page"]==1 for f in fields)
     records.append({"document":i,"expected_fields":wanted,"independent_pypdf_match":True,"pages":len(r.pages),"sha256":hashlib.sha256(path.read_bytes()).hexdigest(),"status":row[0],"ocr_confidence":row[1],"processing_details":row[2]})
   # Verify real HTTP boundaries after the trial has been exhausted.
   def request(port,path,body,content_type="application/json"):
    req=urllib.request.Request(f"http://127.0.0.1:{port}"+path,data=body,headers={"Content-Type":content_type},method="POST")
    try:
     with urllib.request.urlopen(req,timeout=30) as response:
      return response.status,json.loads(response.read())
    except urllib.error.HTTPError as e:
     return e.code,json.loads(e.read())
   with sqlite3.connect(work/"test.db") as db:
    profile_id=db.execute("SELECT id FROM profiles").fetchone()[0]
   payload=lambda fid:json.dumps({"formId":fid,"profileId":profile_id}).encode()
   assert request(port,"/api/autofill/suggestions",payload(ids[2]))[0]==200
   assert request(port,"/api/autofill/apply",payload([]))[0]==400
   assert request(port,"/api/autofill/apply",payload("nonexistent-test-form"))[0]==404
   # An extra existing record is injected into this disposable DB only to
   # prove an out-of-allowance form cannot use the new route adapter.
   with sqlite3.connect(work/"test.db") as db:
    db.execute("INSERT INTO forms(id,user_id,original_pdf_path,file_name,status) VALUES (?,?,?,?,?)",("fourth-test-form","local-user","fixture-only","fixture.pdf","ready"))
   try:
    for endpoint in ("/api/autofill/apply","/api/autofill/suggestions"):
     assert request(port,endpoint,payload("fourth-test-form"))[0]==402
   finally:
    with sqlite3.connect(work/"test.db") as db:db.execute("DELETE FROM forms WHERE id=?",("fourth-test-form",))
   print("REAL_AUTOFILL_BOUNDARIES 5/5",flush=True)
   assert "Auto-detection complete:" in (work/"backend.log").read_text()
   assert 'POST /detect/fields HTTP/1.1" 200 OK' in (work/"ocr.log").read_text()
   def detect(endpoint,filename,data):
    boundary="native-fixture-"+secrets.token_hex(8)
    body=(f"--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"{filename}\"\r\nContent-Type: application/pdf\r\n\r\n").encode()+data+f"\r\n--{boundary}--\r\n".encode()
    return request(ocr,endpoint,body,"multipart/form-data; boundary="+boundary)
   for endpoint in ("/detect/fields","/detect/checkboxes","/detect/signatures"):
    status,result=detect(endpoint,"fixture.pdf",fixture.read_bytes())
    assert status==200 and isinstance(result.get("fields"),list),(endpoint,status)
    for f in result["fields"]:
     assert f["page"]==0 and len(f["bbox"])==4 and all(0<=x<=1 for x in f["bbox"])
    if endpoint=="/detect/fields":assert result["pageCount"]==1 and result["detectionMethod"]=="opencv"
    if endpoint=="/detect/checkboxes":assert all(f["fieldType"]=="checkbox" for f in result["fields"])
    if endpoint=="/detect/signatures":assert all(f["fieldType"]=="signature" for f in result["fields"])
   assert detect("/detect/fields","fixture.pdf",b"")[0]==400
   assert detect("/detect/fields","fixture.unsupported",b"x")[0]==400
   assert detect("/detect/fields","fixture.pdf",b"not a PDF")[0]==422
   print("REAL_DETECTOR_ENDPOINTS 6/6",flush=True)
   receipt={"mode":mode,"backend_sha256":hashlib.sha256((repo/"dist/index-desktop.cjs").read_bytes()).hexdigest(),"swift_client_sources":{n:hashlib.sha256((app/"Sources"/(n+".swift")).read_bytes()).hexdigest() for n in ["DesktopServiceModels","DesktopHTTP","DesktopFormsClient","DesktopUpload"]},"input_unchanged":True,"real_form_count":3,"license_rows":0,"autofill_boundary_checks":5,"detector_endpoint_checks":6,"native_fields_per_document":6,"records":records,"sidecar_log_sha256":hashlib.sha256((work/"ocr.log").read_bytes()).hexdigest(),"backend_log_sha256":hashlib.sha256((work/"backend.log").read_bytes()).hexdigest()}
   (work/"receipt.json").write_text(json.dumps(receipt,indent=2))
   print("INDEPENDENT_REAL_PDF_READBACK",len(records)*6,"checks, real SQLite count 3, no license activated",flush=True)
  finally:
   for p in [backend,side]:
    if p is not None and p.poll() is None:
     p.terminate()
     try:p.wait(timeout=7)
     except S.TimeoutExpired:p.kill();p.wait()
try:run()
except Exception as e:
 print("FAIL",str(e),flush=True)
 for f in ("backend.log","ocr.log","swift.log"):
  p=work/f
  if p.exists():print("=== "+f+"\n"+p.read_text(errors="replace")[-5000:],flush=True)
 raise
