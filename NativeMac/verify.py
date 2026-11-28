import argparse, base64, hashlib, json, os, pathlib as P, plistlib, platform, shutil, subprocess as S, sys, tempfile, sqlite3, re, socket, time, urllib.request
HERE=P.Path(__file__).resolve().parent
META=json.loads((HERE/"candidate.json").read_text())
ARCH=platform.machine()
assert ARCH in ("arm64","x86_64"), "Requires an Apple Silicon or Intel Mac"
FLAGS=["-target",ARCH+"-apple-macos14.0"]
def run(args,**kwargs):
    S.run([str(a) for a in args],check=True,**kwargs)
def compile_swift(paths, output, app=False):
    run(["xcrun","--sdk","macosx","swiftc",*FLAGS,*(["-parse-as-library"] if app else []),*[str(HERE/p) for p in paths],"-o",str(output)])
def build(output):
    if output.suffix!=".app" or output.exists():raise ValueError("Pass a new .app output path")
    output.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".native-build-",dir=output.parent) as tmp:
        bundle=P.Path(tmp)/"Build.app";contents=bundle/"Contents";mac=contents/"MacOS";mac.mkdir(parents=True)
        slug=META["slug"];compile_swift([str(p.relative_to(HERE)) for p in sorted((HERE/"Sources").glob("*.swift"))],mac/slug,True)
        (contents/"Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier":"com.smatdesign.nativewitness."+slug,"CFBundleExecutable":slug,"CFBundleName":META["name"]+" Native Test","CFBundlePackageType":"APPL","CFBundleVersion":"1","CFBundleShortVersionString":"0.1","LSMinimumSystemVersion":"14.0"}))
        run(["codesign","--force","--sign","-",bundle]);run(["codesign","--verify","--strict","--deep",bundle])
        if output.exists():raise FileExistsError(output)
        shutil.move(str(bundle),str(output))
    print("LOCAL_TEST_BUNDLE",output,flush=True)
def probe(work,name,source,tests,args=()):
    exe=work/name;compile_swift(source+[tests],exe);run([exe,*args],timeout=30)
def database_fixture(work):
    db=work/"fixture.sqlite";root=HERE.parent
    with sqlite3.connect(db) as c:
        if META["app"]=="morningops-desktop":
            source=(root/"src/lib/migrations.ts").read_text()
            migrations=re.findall(r"up:\s*\x60(.*?)\x60",source,re.S);assert len(migrations)==4
            c.execute("PRAGMA foreign_keys=ON")
            for sql in migrations:c.executescript(sql)
            c.execute("INSERT INTO app_state VALUES ('device_id','synthetic-existing-device')")
            for aid in ["a","b"]:c.execute("INSERT INTO accounts(id,provider,created_at) VALUES(?,?,?)",(aid,"gmail","2026-11-28"))
            c.execute("INSERT INTO emails(id,account_id,subject,synced_at) VALUES ('shared-provider-id','a','synthetic A','2026-11-28')")
            c.execute("INSERT INTO emails(id,account_id,subject,synced_at) VALUES ('unique-b','b','synthetic B','2026-11-28')")
        else:
            source=(root/"db.js").read_text()
            schemas=[s for s in re.findall(r"db\.run\(\x60(.*?)\x60\)",source,re.S) if "CREATE TABLE IF NOT EXISTS" in s];assert len(schemas)==5
            for sql in schemas:c.executescript(sql)
            c.execute("INSERT INTO local_disputes(bureau,issue_type,issue_title,response_due_date) VALUES ('synthetic','test','Fixture dispute','2027-01-15')")
            c.execute("INSERT INTO local_scores(bureau,score,recorded_date) VALUES ('synthetic',700,'2026-11-28')")
            c.execute("INSERT INTO local_todos(title,due_date) VALUES ('Fixture task','2027-01-15')")
            c.execute("INSERT INTO local_timeline_events(event_type,title,event_date) VALUES ('fixture','Fixture timeline','2026-11-28')")
    return db
def test(work):
    app=META["app"];build(work/"NativeTest.app")
    if app=="macos-app":
        probe(work,"local",["Sources/LocalFiles.swift"],"Tests/main.swift")
        probe(work,"remote",["Sources/RemoteCommand.swift"],"Tests/remote/main.swift")
        probe(work,"lifecycle",["Sources/RemoteCommand.swift","Sources/EngineSession.swift"],"Tests/lifecycle/main.swift")
    elif app=="PdfEzFill_desktop":
        fixture=work/"fixture.pdf";fixture.write_bytes(base64.b64decode((HERE/"Tests/fixture.pdf.b64").read_text()));before=hashlib.sha256(fixture.read_bytes()).hexdigest()
        probe(work,"pdf",["Sources/PDFInspection.swift"],"Tests/main.swift",[fixture]);assert hashlib.sha256(fixture.read_bytes()).hexdigest()==before
        compile_swift(["Sources/DesktopServiceModels.swift","Sources/DesktopHTTP.swift","Sources/DesktopFormsClient.swift","Sources/DesktopUpload.swift","Tests/licensed/main.swift"],work/"licensed")
        run([sys.executable,HERE/"Tests/licensed/fixture.py",work/"licensed",fixture,work/"filled.pdf"],timeout=45)
    elif app=="desktop-aicc":
        compile_swift(["Sources/Pipeline.swift","Tests/main.swift"],work/"get")
        compile_swift(["Sources/Pipeline.swift","Sources/LocalCampaign.swift","Tests/campaign/main.swift"],work/"action")
        run([sys.executable,HERE/"Tests/service_fixture.py",os.environ["AICC_SERVER_SOURCE"],os.environ["AICC_NODE_MODULES"],work,work/"get",work/"action"],timeout=80)
    else:
        fixture=database_fixture(work);before=hashlib.sha256(fixture.read_bytes()).hexdigest()
        model="InboxSnapshot" if app=="morningops-desktop" else "CreditSnapshot"
        probe(work,"sqlite",["Sources/SnapshotQuery.swift","Sources/"+model+".swift"],"Tests/main.swift",[fixture])
        assert hashlib.sha256(fixture.read_bytes()).hexdigest()==before
if __name__=="__main__":
    parser=argparse.ArgumentParser(description="Isolated native candidate build and fixture checks")
    parser.add_argument("--output",type=P.Path);args=parser.parse_args()
    if args.output:build(args.output.resolve())
    else:
        with tempfile.TemporaryDirectory(prefix="smat-native-witness-") as tmp:test(P.Path(tmp))
