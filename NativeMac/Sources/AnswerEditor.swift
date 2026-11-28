import SwiftUI
struct AnswerEditor:View {
    let fields:[DesktopField]
    @Binding var answers:[String:String]
    var body:some View {
        List(fields){field in
            VStack(alignment:.leading,spacing:4){
                Text(field.label).font(.headline)
                let value=Binding(get:{answers[field.id] ?? ""},set:{answers[field.id]=$0})
                if ["text","textarea","number","date","email","phone"].contains(field.type) {
                    TextField("Answer",text:value,axis:.vertical).lineLimit(1...4)
                } else if ["select","radio"].contains(field.type),let options=field.options {
                    Picker("Answer",selection:value){Text("Not selected").tag("");ForEach(options,id:\.self){Text($0).tag($0)}}
                } else {Text(value.wrappedValue.isEmpty ? "No answer • edit this field in the existing app" : "Existing answer preserved").font(.caption).foregroundStyle(.secondary)}
            }
        }
    }
}
