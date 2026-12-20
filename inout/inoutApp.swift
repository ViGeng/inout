//
//  inoutApp.swift
//  inout
//
//  Created by Wei GENG on 23.06.25.
//

import SwiftUI

@main
struct inoutApp: App {
    @StateObject private var persistenceController = PersistenceController.shared

    @Environment(\.scenePhase) private var scenePhase

    private func generateTransactions() {
        guard persistenceController.loadError == nil else { return }
        do {
            try SubscriptionManager.generateTransactions(in: persistenceController.container.viewContext)
        } catch {
            persistenceController.container.viewContext.rollback()
            print("Subscription generation failed: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            if let error = persistenceController.loadError {
                VStack(spacing: 16) {
                    Image(systemName: "externaldrive.badge.exclamationmark")
                        .font(.largeTitle)
                    Text("Couldn’t open your data").font(.title2.bold())
                    Text(error.localizedDescription).foregroundColor(.secondary)
                    Text("Check available storage and file access, then try again. No database was reset.")
                    if let backup = persistenceController.backupURL {
                        ShareLink("Export pre-migration database", item: backup)
                    }
                    Button("Try Again", action: persistenceController.loadStore)
                        .buttonStyle(.borderedProminent)
                }
                .multilineTextAlignment(.center)
                .padding()
            } else {
                ContentView()
                    .environment(\.managedObjectContext, persistenceController.container.viewContext)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        if PersistenceController.isSampleSession {
                            Text("Sample data resets when you quit.")
                                .font(.subheadline.bold())
                                .padding(6)
                                .frame(maxWidth: .infinity)
                                .background(.yellow.opacity(0.25))
                                .accessibilityIdentifier("sample.banner")
                        }
                    }
                    .onAppear(perform: generateTransactions)
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active { generateTransactions() }
        }
    }
}
