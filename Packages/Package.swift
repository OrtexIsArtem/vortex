// swift-tools-version: 6.0
import PackageDescription

// Features shipped in the app, by folder name in Features/.
// Adding one: copy Features/_Template to Features/<Name>, add "<Name>" here, register it in Features/Registry
// and add its tests to `testTargets` in project.yml. Removing one: delete its folder and those lines, and its
// widgets in Features/Registry's HomeLayouts.swift — everything else must still build.
let features: [String] = [
  "Agents", "AirAlerts", "Clipboard", "Home", "KeepAwake", "KeyboardCleaning", "Outages", "ScreenText", "Secrets", "Shelf",
  "Tasks", "Timer",
]

let composableArchitecture: Target.Dependency = .product(
  name: "ComposableArchitecture",
  package: "swift-composable-architecture"
)
let keyboardShortcuts: Target.Dependency = .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts")
let grdb: Target.Dependency = .product(name: "GRDB", package: "GRDB.swift")
/// For tests alone: it brings IssueReportingTestSupport, without which every read of a `@Dependency` in a test looks for it in
/// all loaded libraries, twice. Its own package, swift-issue-reporting, can't be named here: for Xcode 26 the other libraries
/// take it as xctest-dynamic-overlay, and the two names at once don't resolve.
let testSupport: Target.Dependency = .product(name: "DependenciesTestSupport", package: "swift-dependencies")

/// Every feature depends on this base and nothing else — never on another feature.
let featureBase: [Target.Dependency] = ["VortexCore", "VortexPlatform", composableArchitecture, grdb]

let featureTargets: [Target] = features.flatMap { name -> [Target] in
  [
    .target(
      name: "Feature\(name)",
      dependencies: featureBase,
      path: "Features/\(name)/Sources",
      resources: [.process("Resources")]
    ),
    .testTarget(
      name: "Feature\(name)Tests",
      dependencies: [.target(name: "Feature\(name)"), testSupport] + featureBase,
      path: "Features/\(name)/Tests"
    ),
  ]
}

let package = Package(
  name: "VortexKit",
  defaultLocalization: "en",
  platforms: [.macOS(.v14)],
  products: [
    .library(name: "VortexShell", targets: ["VortexShell"]),
  ],
  dependencies: [
    .package(url: "https://github.com/pointfreeco/swift-composable-architecture", from: "1.26.2"),
    .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", from: "3.1.0"),
    .package(url: "https://github.com/groue/GRDB.swift", from: "7.11.1"),
    .package(url: "https://github.com/pointfreeco/swift-dependencies", from: "1.17.1"),
  ],
  targets: [
    .target(
      name: "VortexCore",
      dependencies: [composableArchitecture, grdb],
      path: "Core/Sources",
      resources: [.process("Resources")]
    ),
    .testTarget(
      name: "VortexCoreTests",
      dependencies: ["VortexCore", grdb, testSupport],
      path: "Core/Tests"
    ),
    .target(
      name: "VortexPlatform",
      dependencies: ["VortexCore", composableArchitecture, keyboardShortcuts],
      path: "Platform/Sources"
    ),
    .testTarget(
      name: "VortexPlatformTests",
      dependencies: ["VortexPlatform", composableArchitecture, testSupport],
      path: "Platform/Tests",
      // Pictures the reading tests read, crops of the screens QA's tester drew.
      resources: [.copy("Fixtures")]
    ),
    .target(
      name: "VortexShell",
      dependencies: ["VortexCore", "VortexPlatform", "FeatureRegistry", composableArchitecture],
      path: "Shell/Sources",
      resources: [.process("Resources")]
    ),
    .testTarget(
      name: "VortexShellTests",
      dependencies: ["VortexShell", "FeatureRegistry", composableArchitecture, testSupport],
      path: "Shell/Tests"
    ),
    .target(
      name: "FeatureRegistry",
      dependencies: ["VortexCore"] + features.map { Target.Dependency.target(name: "Feature\($0)") },
      path: "Features/Registry/Sources"
    ),
    .target(
      name: "FeatureTemplate",
      dependencies: featureBase,
      path: "Features/_Template/Sources",
      resources: [.process("Resources")]
    ),
    .testTarget(
      name: "FeatureTemplateTests",
      dependencies: ["FeatureTemplate", testSupport] + featureBase,
      path: "Features/_Template/Tests"
    ),
    // The template for a utility: one clear action and no tab. Not registered, as the feature template isn't.
    .target(
      name: "FeatureUtilityTemplate",
      dependencies: featureBase,
      path: "Features/_UtilityTemplate/Sources",
      resources: [.process("Resources")]
    ),
    .testTarget(
      name: "FeatureUtilityTemplateTests",
      dependencies: ["FeatureUtilityTemplate", testSupport] + featureBase,
      path: "Features/_UtilityTemplate/Tests"
    ),
  ] + featureTargets
)
