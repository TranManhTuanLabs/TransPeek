import ProjectDescription

let project = Project(
    name: "TransPeek",
    settings: .settings(
        base: [
            "INFOPLIST_KEY_LSUIElement": "YES",
            "INFOPLIST_KEY_NSAccessibilityUsageDescription":
                // Hover block detection (Manh 2026-11-21) reads the text
                // under the cursor too — same permission, wider wording.
                "TransPeek needs accessibility access to read text you hover over or select.",
            "INFOPLIST_KEY_NSScreenCaptureUsageDescription":
                "TransPeek needs screen capture for OCR translation.",
            "SWIFT_STRICT_CONCURRENCY": "complete",
        ],
        configurations: [
            .debug(name: "Debug", xcconfig: "Configurations/Signing.xcconfig"),
            .release(name: "Release", xcconfig: "Configurations/Signing.xcconfig"),
        ]
    ),
    targets: [
        .target(
            name: "TransPeek",
            destinations: .macOS,
            product: .app,
            bundleId: "com.tranmanhtuanlabs.transpeek",
            deploymentTargets: .macOS("15.0"),
            infoPlist: .extendingDefault(with: [
                "CFBundleDevelopmentRegion": "en",
                "CFBundleDisplayName": "TransPeek",
                "CFBundleName": "TransPeek",
                "CFBundleShortVersionString": "$(MARKETING_VERSION)",
                "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
                "SUFeedURL": "https://github.com/TranManhTuanLabs/TransPeek/releases/latest/download/appcast.xml",
                "SUPublicEDKey": "$(SPARKLE_ED_PUBLIC_KEY)",
                // Opt out of Sparkle's "check for updates automatically?"
                // permission prompt on 2nd launch: automatic checks run
                // silently in the background instead, so the app never
                // shows a "no update available" alert on first launch
                // without the user asking. The user can still turn
                // automatic checks off in Settings → About.
                // NOTE: must be a Bool, not the string "YES" — a string
                // value made Sparkle's manual check show nothing at all
                // (no update prompt, no "up to date" alert) on 0.1.2/161.
                "SUEnableAutomaticChecks": true,
                "CFBundleURLTypes": [
                    [
                        "CFBundleURLName": "com.tranmanhtuanlabs.transpeek",
                        "CFBundleURLSchemes": ["transpeek"],
                    ],
                ],
            ]),
            sources: ["Sources/**"],
            resources: ["Resources/**"],
            entitlements: .file(path: "Entitlements/TransPeek.entitlements"),
            scripts: [
                // Purpose: embed/sign native engines inside the app bundle.
                .post(script: "/bin/sh \"$SRCROOT/Scripts/embed-vieneu-vendor.sh\"", name: "Embed VieNeu vendor engines",
                      basedOnDependencyAnalysis: false),
            ],
            dependencies: [
                .external(name: "KeyboardShortcuts"),
                .external(name: "Defaults"),
                .external(name: "Sparkle"),
                .external(name: "Textual"),
                // Tesseract OCR engine (fallback, Manh 2026-11-20): the
                // Swift overlay over the XCFramework binary target.
                .external(name: "TesseractSwift"),
                // VieNeu Nano native bridge: ONNX Runtime + sea-g2p are
                // bundled engines, loaded by the bridge at runtime.
                .target(name: "VieNeuNative"),
            ],
            settings: .settings(
                base: [
                    "CODE_SIGN_STYLE": "$(TRANSPEEK_CODE_SIGN_STYLE)",
                    "CODE_SIGN_IDENTITY": "$(TRANSPEEK_CODE_SIGN_IDENTITY)",
                    "DEVELOPMENT_TEAM": "$(TRANSPEEK_DEVELOPMENT_TEAM)",
                    // Classic icon fallback for Xcode 16; Xcode 26 uses AppIcon.icon.
                    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
                    "MARKETING_VERSION": "0.1.18",
                    "CURRENT_PROJECT_VERSION": "1",
                    // Purpose: link zlib for VieNeuNative npz inflate (CI #547).
                    "OTHER_LDFLAGS": "-lz $(inherited)",
                ],
                configurations: [
                    .debug(name: "Debug", xcconfig: "Configurations/Signing.xcconfig"),
                    .release(name: "Release", xcconfig: "Configurations/Signing.xcconfig"),
                ]
            )
        ),
        .target(
            name: "VieNeuNative",
            destinations: .macOS,
            // Purpose: static framework so Swift can import the C module (CI #545).
            product: .staticFramework,
            bundleId: "com.tranmanhtuanlabs.transpeek.VieNeuNative",
            deploymentTargets: .macOS("15.0"),
            sources: ["Native/VieNeuNative/**/*.c"],
            headers: .headers(public: "Native/VieNeuNative/include/**/*.h"),
            scripts: [
                // Purpose: fetch ORT header/engines before compiling this target.
                // Via /bin/sh: repo scripts have no exec bit (CI #544).
                .pre(script: "/bin/sh \"$SRCROOT/Scripts/fetch-vieneu-vendor.sh\"", name: "Fetch VieNeu vendor engines",
                     basedOnDependencyAnalysis: false),
            ],
            settings: .settings(base: [
                // Purpose: ORT C header comes from the pinned vendor fetch.
                "HEADER_SEARCH_PATHS": "$(SRCROOT)/VendorGenerated/onnxruntime/include $(SRCROOT)/Native/VieNeuNative/include",
                "CLANG_ENABLE_MODULES": "YES",
                "DEFINES_MODULE": "YES",
                "OTHER_LDFLAGS": "-lz",
            ])
        ),
        .target(
            name: "TransPeekTests",
            destinations: .macOS,
            product: .unitTests,
            bundleId: "com.tranmanhtuanlabs.transpeekTests",
            deploymentTargets: .macOS("15.0"),
            sources: ["Tests/**"],
            // Tesseract test data (Manh 2026-11-20): the bundled
            // eng/vie traineddata, so the OCR tests can run Tesseract
            // without the app bundle. Same files as Resources/tessdata.
            resources: ["Resources/tessdata/**"],
            dependencies: [
                .target(name: "TransPeek"),
            ]
        ),
    ]
)
