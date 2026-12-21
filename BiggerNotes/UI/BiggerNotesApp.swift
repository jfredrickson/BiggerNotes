//
//  BiggerNotesApp.swift
//  BiggerNotes
//
//  Created by Jeff Fredrickson on 7/30/22.
//

import SwiftUI
import CoreData

@main
struct BiggerNotesApp: App {
    @Environment(\.scenePhase) var scenePhase
    @StateObject var noteStore = NoteStore.shared
    @StateObject var appSettings = AppSettings()
    @StateObject var textSettings = TextSettings()
    @StateObject var newNoteRequest = NewNoteRequest.shared
    
    init() {
        let args = ProcessInfo.processInfo.arguments
        
        if args.contains("-resetData") {
            NoteStore.shared.deleteAll()
        }
        
        // Permanently delete trashed notes at launch, when there can't be a pending undo
        NoteStore.shared.deleteAll(onlyTrashed: true)
        NoteStore.shared.prune()
        
        if args.contains("-loadScreenshotData") {
            NoteStore.shared.loadScreenshotData()
        }
        
        if args.contains("-screenshotVariation1") {
            let textSettings = TextSettings()
            textSettings.resetToDefaults()
            textSettings.useCustomColors = true
            textSettings.fontName = "American Typewriter"
            textSettings.textSize = 60
            textSettings.textWeight = .regular
            textSettings.textColor = SettingsColor(.white)
            textSettings.backgroundColor = SettingsColor(.black)
        }
        
        if args.contains("-screenshotVariation2") {
            let textSettings = TextSettings()
            textSettings.resetToDefaults()
            textSettings.useCustomColors = true
            textSettings.fontName = "Noteworthy"
            textSettings.textSize = 60
            textSettings.textWeight = .bold
            textSettings.textColor = SettingsColor(Color(red: 1/255, green: 47/255, blue: 123/255))
            textSettings.backgroundColor = SettingsColor(Color(red: 254/255, green: 252/255, blue: 221/255))
        }
        
        if args.contains("-screenshotVariation3") {
            let textSettings = TextSettings()
            textSettings.resetToDefaults()
            textSettings.textSize = 100
        }
    }
    
    var body: some Scene {
        WindowGroup {
            NoteList()
                .environmentObject(noteStore)
                .environmentObject(appSettings)
                .environmentObject(textSettings)
                .environmentObject(newNoteRequest)
                .environment(\.managedObjectContext, PersistenceController.shared.container.viewContext)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background {
                // Trashed notes are kept, since the user may still come back and undo
                noteStore.save()
            }
        }
    }
}
