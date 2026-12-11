import AppKit
import Defaults
import KeyboardShortcuts
import SwiftUI

/// Content for the menu bar dropdown.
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
            Label("Fast Read (RSVP)", systemImage: "book.pages")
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
            Label("Focus & Rest", systemImage: "timer")
        }

        Divider()

        sectionHeadline("Text Capture from Screen")

        Button {
            appDelegate.performSmartTranslation()
        } label: {
            Label("Smart Translation", systemImage: "wand.and.stars")
        }
        .globalKeyboardShortcut(.smartTranslation)

        Button {
            guard let coordinator = appDelegate.coordinator,
                  let panelController = appDelegate.panelController else { return }
            appDelegate.cancelSmartTranslation()
            coordinator.prepareInputMode()
            panelController.showAtScreenCenter()
        } label: {
            Label("Manual Translation", systemImage: "keyboard")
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
            Label("OCR Screen Translate", systemImage: "text.viewfinder")
        }
        .globalKeyboardShortcut(.ocrScreenshot)

        Button {
            appDelegate.performSilentOCR()
        } label: {
            Label("OCR to Clipboard", systemImage: "doc.text.viewfinder")
        }
        .globalKeyboardShortcut(.silentOCR)

        Button {
            appDelegate.performSilentOCRTranslated()
        } label: {
            Label("OCR to Clipboard - Translated", systemImage: "text.bubble")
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
            Label("Translate Selection", systemImage: "text.cursor")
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
            Label("Translate Clipboard", systemImage: "doc.on.clipboard")
        }
        .globalKeyboardShortcut(.clipboardTranslation)

        Button {
            appDelegate.performScreenshotCopy()
        } label: {
            Label("Screenshot Copy", systemImage: "photo")
        }
        .globalKeyboardShortcut(.screenshotCopy)

        Divider()

        sectionHeadline("Barcodes / QR Codes")

        Button {
            appDelegate.performScanBarcodes()
        } label: {
            Label("Scan Barcodes/QR Codes", systemImage: "barcode.viewfinder")
        }
        .globalKeyboardShortcut(.scanBarcodes)

        Divider()

        Button {
            appDelegate.onboardingController.showWindow()
        } label: {
            Label("Permissions Guide...", systemImage: "questionmark.circle")
        }

        Button {
            appDelegate.updaterController.checkForUpdates()
        } label: {
            Label("Check for Updates...", systemImage: "arrow.triangle.2.circlepath")
        }
        .disabled(!appDelegate.updaterController.canCheckForUpdates)

        // Diagnose submenu (Manh 2026-12-03, learned from the
        // Windows tray Diagnose submenu): one log file per incident
        // type, each with its own Open item — CPU & memory goes to
        // `cpu.log`, read finishes go to `read.log`, highlight goes
        // to `highlight.log`, auto-switch goes to `autoswitch.log`.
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
                Label("Open CPU log", systemImage: "cpu")
            }
            Button {
                DiagnosticsLog.openReadLog()
            } label: {
                Label("Open read log", systemImage: "doc.text")
            }
            Button {
                DiagnosticsLog.openHighlightLog()
            } label: {
                Label("Open highlight log", systemImage: "highlighter")
            }
            Button {
                DiagnosticsLog.openAutoSwitchLog()
            } label: {
                Label("Open auto-switch log", systemImage: "speaker.wave.2")
            }
        } label: {
            Label("Diagnose", systemImage: "stethoscope")
        }

        Button {
            appDelegate.settingsController.showWindow()
        } label: {
            Label("Settings...", systemImage: "gearshape")
        }
        .keyboardShortcut(",")

        Divider()

        Button("Quit TransPeek") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
