import Foundation

@testable import FeatureOutages

/// The feature's Fixtures folder, next to Sources and Tests: real answers its README says where and when were recorded.
private let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
  .appending(path: "Fixtures")

/// A recorded answer, read by its file name.
func fixture(_ name: String) throws -> Data {
  try Data(contentsOf: fixtures.appending(path: name))
}

/// 2 December 2026, 12:20 in Kyiv: when the fixtures were recorded.
let recorded = KyivDay(year: 2026, month: 12, day: 2)!.time(12 * 60 + 20)!
