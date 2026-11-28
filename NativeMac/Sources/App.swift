import SwiftUI
@main struct PdfEzFillApp:App {
    var body:some Scene {
        WindowGroup{TabView{DocumentReview().tabItem{Label("Inspect PDF",systemImage:"doc")};LicensedFormsView().tabItem{Label("Fill and export",systemImage:"square.and.pencil")}}.frame(minWidth:820,minHeight:500)}
    }
}
