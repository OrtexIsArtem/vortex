import ComposableArchitecture
import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt

/// The internal battery, as the power sources tell it.
public struct Battery: Equatable, Sendable {
  /// How full it is, 0 to 100.
  public var level: Int
  /// The Mac runs on it, unplugged.
  public var isOnBattery: Bool

  public init(level: Int, isOnBattery: Bool) {
    self.level = level
    self.isOnBattery = isOnBattery
  }
}

/// The Mac's power, as IOKit and ProcessInfo tell it, each change as it comes and never by polling: a power assertion
/// that keeps it awake while idle, its battery, its lid and its heat.
@DependencyClient
public struct PowerClient: Sendable {
  /// While on, the Mac doesn't sleep when idle; the display still may (an IOKit power assertion,
  /// `PreventUserIdleSystemSleep`). Off lets it go; asking twice for the same changes nothing. It ends with Vortex,
  /// however Vortex ends.
  public var preventIdleSleep: @Sendable (_ isOn: Bool) async -> Void
  /// The battery now, then at each change of the power sources; nothing on a Mac without one.
  public var battery: @Sendable () -> AsyncStream<Battery> = { .finished }
  /// Whether the lid is closed now, then at each change; nothing on a Mac without one.
  public var lidClosed: @Sendable () -> AsyncStream<Bool> = { .finished }
  /// Whether the Mac runs hot, ProcessInfo's thermal state critical: now, then at each change.
  public var isOverheating: @Sendable () -> AsyncStream<Bool> = { .finished }
}

extension PowerClient: DependencyKey {
  public static let liveValue = PowerClient(
    preventIdleSleep: { isOn in IdleSleepAssertion.shared.set(isOn) },
    battery: { PowerSources.batteries() },
    lidClosed: { Clamshell.states() },
    isOverheating: {
      AsyncStream { continuation in
        let yield: @Sendable () -> Void = { continuation.yield(ProcessInfo.processInfo.thermalState == .critical) }
        yield()
        let observer = NotificationCenter.default.addObserver(
          forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: nil
        ) { _ in yield() }
        let token = UncheckedSendable(observer)
        continuation.onTermination = { _ in NotificationCenter.default.removeObserver(token.value) }
      }
    }
  )

  public static let testValue = PowerClient()
}

extension DependencyValues {
  public var powerClient: PowerClient {
    get { self[PowerClient.self] }
    set { self[PowerClient.self] = newValue }
  }
}

/// The one assertion Vortex holds while it keeps the Mac awake; `pmset -g assertions` names it.
final class IdleSleepAssertion: Sendable {
  static let shared = IdleSleepAssertion()
  private let held = LockIsolated<IOPMAssertionID?>(nil)

  func set(_ isOn: Bool) {
    held.withValue { held in
      if isOn, held == nil {
        var id = IOPMAssertionID(0)
        let result = IOPMAssertionCreateWithName(
          kIOPMAssertPreventUserIdleSystemSleep as CFString,
          IOPMAssertionLevel(kIOPMAssertionLevelOn),
          "Vortex: Stay Awake" as CFString,
          &id
        )
        if result == kIOReturnSuccess { held = id }
      } else if !isOn, let id = held {
        IOPMAssertionRelease(id)
        held = nil
      }
    }
  }
}

/// What a C callback of IOKit gets back as its context: the stream it tells.
private final class Listener<Value: Sendable>: Sendable {
  let continuation: AsyncStream<Value>.Continuation

  init(_ continuation: AsyncStream<Value>.Continuation) {
    self.continuation = continuation
  }
}

/// The power sources' notifications, which come at any change of a source: its level, its state, its estimates.
enum PowerSources {
  static func batteries() -> AsyncStream<Battery> {
    AsyncStream { continuation in
      let listener = Unmanaged.passRetained(Listener(continuation))
      let made = IOPSNotificationCreateRunLoopSource({ context in
        guard let context, let battery = PowerSources.current() else { return }
        Unmanaged<Listener<Battery>>.fromOpaque(context).takeUnretainedValue().continuation.yield(battery)
      }, listener.toOpaque())
      guard let source = made?.takeRetainedValue() else {
        listener.release()
        continuation.finish()
        return
      }
      CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
      if let battery = current() { continuation.yield(battery) }
      let token = UncheckedSendable(source)
      continuation.onTermination = { _ in
        // On the main thread, where the callback runs, so none is under way as its listener goes.
        DispatchQueue.main.async {
          CFRunLoopRemoveSource(CFRunLoopGetMain(), token.value, .defaultMode)
          listener.release()
        }
      }
    }
  }

  /// The internal battery in the power sources now; nil without one.
  static func current() -> Battery? {
    let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
    let sources = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
    let descriptions = sources.compactMap { source in
      IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any]
    }
    return battery(in: descriptions)
  }

  /// The internal battery among the power sources' descriptions: its level from its capacity now and at most, and
  /// whether it powers the Mac; nil without one.
  static func battery(in descriptions: [[String: Any]]) -> Battery? {
    guard let battery = descriptions.first(where: { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType }),
          let capacity = battery[kIOPSCurrentCapacityKey] as? Int,
          let maximum = battery[kIOPSMaxCapacityKey] as? Int, maximum > 0
    else { return nil }
    let level = Int((Double(capacity) * 100 / Double(maximum)).rounded())
    return Battery(
      level: min(max(level, 0), 100),
      isOnBattery: battery[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue
    )
  }
}

/// The lid, as the power manager's root tells it: its state now in `AppleClamshellState`, each change in a message to
/// whoever listens to it.
enum Clamshell {
  /// The message as the lid opens or closes: `kIOPMMessageClamshellStateChange`, a macro Swift doesn't import,
  /// `iokit_family_msg(sub_iokit_powermanagement, 0x100)`.
  static let stateChange: UInt32 = 0xE003_4100
  /// The bit of its argument that says the lid is closed (`kClamshellStateBit`).
  static let closedBit = 1

  static func states() -> AsyncStream<Bool> {
    AsyncStream { continuation in
      let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
      guard root != 0, let port = IONotificationPortCreate(kIOMainPortDefault) else {
        if root != 0 { IOObjectRelease(root) }
        continuation.finish()
        return
      }
      defer { IOObjectRelease(root) }
      let listener = Unmanaged.passRetained(Listener(continuation))
      let queue = DispatchQueue(label: "io.github.ortexisartem.vortex.lid")
      IONotificationPortSetDispatchQueue(port, queue)
      var notifier: io_object_t = 0
      let result = IOServiceAddInterestNotification(port, root, kIOGeneralInterest, { context, _, message, argument in
        guard message == Clamshell.stateChange, let context else { return }
        let isClosed = Int(bitPattern: argument) & Clamshell.closedBit != 0
        Unmanaged<Listener<Bool>>.fromOpaque(context).takeUnretainedValue().continuation.yield(isClosed)
      }, listener.toOpaque(), &notifier)
      guard result == KERN_SUCCESS else {
        IONotificationPortDestroy(port)
        listener.release()
        continuation.finish()
        return
      }
      let state = IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)
      if let isClosed = state?.takeRetainedValue() as? Bool { continuation.yield(isClosed) }
      let token = UncheckedSendable((port, notifier))
      continuation.onTermination = { _ in
        // On the queue the messages come on, so none is under way as its listener goes.
        queue.async {
          IOObjectRelease(token.value.1)
          IONotificationPortDestroy(token.value.0)
          listener.release()
        }
      }
    }
  }
}
