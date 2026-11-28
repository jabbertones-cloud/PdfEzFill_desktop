import SwiftUI
import AppKit
struct LicensedFormsView:View {
    @State private var model=LicensedFormsModel()
    var body:some View {
        VStack(alignment:.leading,spacing:10){
            HStack{TextField("Local port",value:$model.port,format:.number.grouping(.never)).frame(width:100);Button("Connect"){Task{await model.connect()}}
                if let l=model.license{Text("License: "+l.status+" • Trial remaining: \(l.trialRemaining)").font(.caption)};Spacer()
                Button("Upload PDF"){if let u=NativePicker.choose(types:[.pdf]){Task{await model.upload(u)}}}.disabled(model.client==nil)}
            HStack{Picker("Existing form",selection:$model.formID){Text("Choose").tag("");ForEach(model.forms){Text($0.fileName+" ("+$0.status+")").tag($0.id)}}
                TextField("Form ID",text:$model.formID);Button("Open / refresh"){Task{await model.load()}}.disabled(model.client==nil || model.formID.isEmpty)}
            HStack{Picker("Profile",selection:$model.profileID){Text("Choose profile").tag("");ForEach(model.profiles){Text($0.label ?? "Profile").tag($0.id)}}
                Button("Autofill blanks"){Task{await model.fill()}}.disabled(!editable || model.profileID.isEmpty)
                Button("Save answers"){Task{await model.save()}}.disabled(!editable)
                Button("Export PDF"){if let u=destination(){Task{await model.export(u)}}}.disabled(!editable)}
            Text(model.status).textSelection(.enabled)
            if model.busy{ProgressView()}
            if let form=model.form{AnswerEditor(fields:form.fields,answers:$model.answers).disabled(!editable)}
            else{ContentUnavailableView("No form selected",systemImage:"doc")}
            Text("Uses the explicitly selected loopback service. Existing trial, license, OCR and renderer remain authoritative. Not a standalone sidecar yet.").font(.caption).foregroundStyle(.secondary)
        }.padding().disabled(model.busy)
    }
    private var editable: Bool { return !model.busy && model.client != nil && model.form?.id == model.formID && (model.form?.status=="ready" || model.form?.status=="completed")}
    @MainActor private func destination()->URL?{let p=NSSavePanel();p.nameFieldStringValue="Filled document.pdf";p.allowedContentTypes=[.pdf];return p.runModal() == .OK ? p.url:nil}
}
