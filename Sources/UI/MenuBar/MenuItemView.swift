import AppKit
import Defaults
import KeyboardShortcuts
import SwiftUI

/// Content for the menu bar dropdown. Labels opt into title-and-icon
/// so macOS does not strip their leading icons.
struct MenuItemView: View {
    let appDelegate: AppDelegate

    /// Diagnostics recording on/off (Manh 2026-12-03): the Diagnose
    /// submenu's toggle. Persisted, default OFF.
    @Default(.diagnosticsLoggingEnabled) private var diagnosticsLoggingEnabled

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    }

    /// CI build number (`CFBundleVersion`; CI sets it to the GitHub run
    /// number). Shown in the header so the current build can be checked at
    /// a glance without opening Settings. Hidden for local builds, where the
    /// build number is the default "1" (same rule as About's "Build CI #").
    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    private var headerTitle: String {
        buildNumber == "1"
            ? "TransPeek \(appVersion)"
            : "TransPeek \(appVersion) (\(buildNumber))"
    }

    /// Section headline: a plain Text (not a Button), dimmed so it reads as a
    /// greyed-out section header and is not clickable. No Divider between a
    /// headline and its first item.
    private func sectionHeadline(_ title: String) -> some View {
        Text(title)
            .foregroundStyle(.secondary)
    }

    var body: some View {
        Text(headerTitle)
            .font(.headline)

        Divider()

        sectionHeadline("Reading")

        Button {
            appDelegate.performFastRead()
        } label: {
            Label("Fast Read (RSVP)", systemImage: "book.pages").labelStyle(.titleAndIcon)
        }
        .globalKeyboardShortcut(.fastRead)

        // Focus & Rest (Manh 2026-11-21): opens the panel on the LEFT tab
        // (Focus & Rest card), cancelling any in-flight smart translation first.
        Button {
            guard let panelController = appDelegate.panelController else { return }
            appDelegate.cancelSmartTranslation()
            appDelegate.focusTimerStore.panelLeftRequest = true
            panelController.showAtCursor()
        } label: {
            Label("Focus & Rest", systemImage: "timer").labelStyle(.titleAndIcon)
        }

        Divider()

        sectionHeadline("Text Capture from Screen")

        Button {
            appDelegate.performSmartTranslation()
        } label: {
            Label("Smart Translation", systemImage: "wand.and.stars").labelStyle(.titleAndIcon)
        }
        .globalKeyboardShortcut(.smartTranslation)

        Button {
            guard let coordinator = appDelegate.coordinator,
                  let panelController = appDelegate.panelController else { return }
            appDelegate.cancelSmartTranslation()
            coordinator.prepareInputMode()
            panelController.showAtScreenCenter()
        } label: {
            Label("Manual Translation", systemImage: "keyboard").labelStyle(.titleAndIcon)
        }
        .globalKeyboardShortcut(.inputTranslation)

        Button {
            guard let coordinator = appDelegate.coordinator,
                  let panelController = appDelegate.panelController else { return }
            appDelegate.cancelSmartTranslation()
            Task {
                let outcome = await coordinator.ocrAndTranslate()
                if outcome.shouldPresent {
                    panelController.showAtCursor()
                }
            }
        } label: {
            Label("OCR Screen Translate", systemImage: "text.viewfinder").labelStyle(.titleAndIcon)
        }
        .globalKeyboardShortcut(.ocrScreenshot)

        Button {
            appDelegate.performSilentOCR()
        } label: {
            Label("OCR to Clipboard", systemImage: "doc.text.viewfinder").labelStyle(.titleAndIcon)
        }
        .globalKeyboardShortcut(.silentOCR)

        Button {
            appDelegate.performSilentOCRTranslated()
        } label: {
            Label("OCR to Clipboard - Translated", systemImage: "text.bubble").labelStyle(.titleAndIcon)
        }
        .globalKeyboardShortcut(.silentOCRTranslated)

        Button {
            guard let coordinator = appDelegate.coordinator,
                  let panelController = appDelegate.panelController else { return }
            Task { @MainActor in
                await appDelegate.cancelSmartTranslationAndWait()
                let outcome = await coordinator.translateSelection()
                if outcome.shouldPresent {
                    panelController.showAtCursor()
                }
            }
        } label: {
            Label("Translate Selection", systemImage: "text.cursor").labelStyle(.titleAndIcon)
        }
        .globalKeyboardShortcut(.translateSelection)

        Button {
            guard let coordinator = appDelegate.coordinator,
                  let panelController = appDelegate.panelController else { return }
            Task { @MainActor in
                await appDelegate.cancelSmartTranslationAndWait()
                await coordinator.translateClipboard()
                panelController.showAtCursor()
            }
        } label: {
            Label("Translate Clipboard", systemImage: "doc.on.clipboard").labelStyle(.titleAndIcon)
        }
        .globalKeyboardShortcut(.clipboardTranslation)

        Button {
            appDelegate.performScreenshotCopy()
        } label: {
            Label("Screenshot Copy", systemImage: "photo").labelStyle(.titleAndIcon)
        }
        .globalKeyboardShortcut(.screenshotCopy)

        Divider()

        sectionHeadline("Barcodes / QR Codes")

        Button {
            appDelegate.performScanBarcodes()
        } label: {
            Label("Scan Barcodes/QR Codes", systemImage: "barcode.viewfinder").labelStyle(.titleAndIcon)
        }
        .globalKeyboardShortcut(.scanBarcodes)

        Divider()

        Button {
            appDelegate.onboardingController.showWindow()
        } label: {
            Label("Permissions Guide...", systemImage: "questionmark.circle").labelStyle(.titleAndIcon)
        }

        Button {
            appDelegate.updaterController.checkForUpdates()
        } label: {
            Label("Check for Updates...", systemImage: "arrow.triangle.2.circlepath").labelStyle(.titleAndIcon)
        }
        .disabled(!appDelegate.updaterController.canCheckForUpdates)

        // Diagnose submenu (Manh 2026-12-03, learned from the
        // Windows tray Diagnose submenu): one log file per incident
        // type, each with its own Open item — CPU & memory goes to
        // `cpu.log`, read finishes go to `read.log`, and highlight +
        // auto-switch share `reading.log` on one timeline.
        Menu {
            // Record toggle: a native Toggle in a menu draws as a
            // checkmark item. The menu closes after a tap (same as
            // Windows): `.menuActionDismissBehavior(.disabled)` does
            // not compile on macOS, so the state shows on reopen.
            Toggle("Record diagnostics log", isOn: $diagnosticsLoggingEnabled)
                .onChange(of: diagnosticsLoggingEnabled) { _, enabled in
                    DiagnosticsLog.isEnabled = enabled
                }
            Button {
                DiagnosticsLog.openCPULog()
            } label: {
                Label("Open CPU log", systemImage: "cpu").labelStyle(.titleAndIcon)
            }
            Button {
                DiagnosticsLog.openReadLog()
            } label: {
                Label("Open read log", systemImage: "doc.text").labelStyle(.titleAndIcon)
            }
            Button {
                DiagnosticsLog.openReadingLog()
            } label: {
                Label("Open reading log", systemImage: "doc.text.magnifyingglass")
            }
        } label: {
            Label("Diagnose", systemImage: "stethoscope").labelStyle(.titleAndIcon)
        }

        Button {
            appDelegate.settingsController.showWindow()
        } label: {
            Label("Settings...", systemImage: "gearshape").labelStyle(.titleAndIcon)
        }
        .keyboardShortcut(",")

        Divider()

        Button {
            NSApplication.shared.terminate(nil)
        } label: {
            Label("Quit TransPeek", systemImage: "power").labelStyle(.titleAndIcon)
        }
        .keyboardShortcut("q")
    }
}
