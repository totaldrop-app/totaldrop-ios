// SPDX-FileCopyrightText: 2026 The TotalDrop Contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
#if canImport(BackgroundTasks)
import BackgroundTasks
#endif
#if canImport(UIKit)
import UIKit
#endif

/// Minimal completion interface satisfied by `BGTask` on iOS and mock tasks in tests.
protocol BackgroundTaskCompletable: AnyObject {
    func setTaskCompleted(success: Bool)
}

#if os(iOS)
extension BGTask: BackgroundTaskCompletable {}
#endif

/// Thread-safe holder for the active background task and transfer-active flag so
/// launch, expiration, and cancellation callbacks synchronize atomically under one
/// lock without TOCTOU races or asynchronous `Task { @MainActor in ... }` hops.
final class ActiveBGTaskSlot: @unchecked Sendable {
    private let lock = NSLock()
    private var isActive = false
    private var entry: (token: UUID, task: any BackgroundTaskCompletable)?

    func setActive(_ value: Bool) {
        lock.lock()
        isActive = value
        lock.unlock()
    }

    /// Atomically verifies `isActive == true` and stores `task`, returning its token
    /// (or `nil` when no transfer is active, in which case the caller completes `task` immediately).
    func storeIfActive(_ task: any BackgroundTaskCompletable) -> UUID? {
        let token = UUID()
        let superseded: (any BackgroundTaskCompletable)?
        let accepted: Bool
        lock.lock()
        if isActive {
            superseded = entry?.task
            entry = (token, task)
            accepted = true
        } else {
            superseded = nil
            accepted = false
        }
        lock.unlock()
        superseded?.setTaskCompleted(success: false)
        return accepted ? token : nil
    }

    @discardableResult
    func completeCurrent(success: Bool) -> Bool {
        let current: (any BackgroundTaskCompletable)?
        lock.lock()
        current = entry?.task
        entry = nil
        lock.unlock()
        guard let current else { return false }
        current.setTaskCompleted(success: success)
        return true
    }

    @discardableResult
    func deactivateAndCompleteCurrent(success: Bool, completeTask: Bool) -> Bool {
        let current: (any BackgroundTaskCompletable)?
        lock.lock()
        isActive = false
        if completeTask {
            current = entry?.task
            entry = nil
        } else {
            current = nil
        }
        lock.unlock()
        guard let current else { return false }
        current.setTaskCompleted(success: success)
        return true
    }

    @discardableResult
    func complete(token: UUID, success: Bool) -> Bool {
        let matched: (any BackgroundTaskCompletable)?
        lock.lock()
        if entry?.token == token {
            matched = entry?.task
            entry = nil
        } else {
            matched = nil
        }
        lock.unlock()
        guard let matched else { return false }
        matched.setTaskCompleted(success: success)
        return true
    }

    func isCurrent(token: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return entry?.token == token
    }

    func resetForTesting() {
        lock.lock()
        isActive = false
        entry = nil
        lock.unlock()
    }
}

/// Coordinates all three iOS background transfer & wake-lock layers (`totaldrop#340`):
/// 1. Short-window `UIApplication.beginBackgroundTask` grace while switching apps;
/// 2. Screen wake-lock (`UIApplication.isIdleTimerDisabled`) strictly scoped to active transfers;
/// 3. `BGTaskScheduler` registration (`app.totaldrop.ios.transfer`, iOS 18 `BGProcessingTask`
///    and iOS 26+ `BGContinuedProcessingTask` ready) + Rust-verified App Group checkpointing.
@MainActor
public final class BackgroundTransferLifecycle {
    public static let shared = BackgroundTransferLifecycle()
    public static let taskIdentifier = "app.totaldrop.ios.transfer"
    public static let checkpointDirectoryName = "Checkpoints"
    public static let checkpointFileName = "checkpoint.json"
    private static let maxCheckpointBytes: UInt64 = 4 * 1024 * 1024
    private static var registered = false

    private var activeStopCallback: (@MainActor () -> Void)?
    nonisolated let activeTaskSlot = ActiveBGTaskSlot()
    public private(set) var isTransferActive: Bool = false {
        didSet {
            activeTaskSlot.setActive(isTransferActive)
        }
    }
    #if os(iOS)
    private var shortBackgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    #endif

    public init() {}

    func setTransferActiveForTesting(_ active: Bool) {
        isTransferActive = active
    }

    nonisolated func handleTaskLaunch(
        _ task: any BackgroundTaskCompletable,
        installExpirationHandler: (@escaping @Sendable () -> Void) -> Void
    ) {
        // Atomically verify a transfer is active and store the task under one lock
        // so cancellation cannot race between check and store; complete idle tasks immediately.
        guard let token = activeTaskSlot.storeIfActive(task) else {
            task.setTaskCompleted(success: true)
            return
        }
        installExpirationHandler { [weak self] in
            guard let lifecycle = self else { return }
            Task { @MainActor in
                guard lifecycle.activeTaskSlot.isCurrent(token: token) else { return }
                lifecycle.invokeSystemExpiration()
                lifecycle.activeTaskSlot.complete(token: token, success: false)
            }
        }
    }

    private func invokeSystemExpiration() {
        endShortBackgroundTask()
        setKeepScreenAwake(false)
        activeStopCallback?()
        activeTaskSlot.completeCurrent(success: false)
    }

    public func setSystemExpirationHandler(_ onSystemExpiration: @escaping @MainActor () -> Void) {
        self.activeStopCallback = onSystemExpiration
    }

    nonisolated static func makeLaunchHandler<T: BackgroundTaskCompletable>(
        for lifecycle: BackgroundTransferLifecycle,
        installExpiration: @escaping @Sendable (T, @escaping @Sendable () -> Void) -> Void
    ) -> @Sendable (T) -> Void {
        { @Sendable task in
            lifecycle.handleTaskLaunch(task) { onExpire in
                installExpiration(task, onExpire)
            }
        }
    }

    #if os(iOS)
    nonisolated static func makeBGTaskLaunchHandler(
        for lifecycle: BackgroundTransferLifecycle
    ) -> @Sendable (BGTask) -> Void {
        { @Sendable task in
            lifecycle.handleTaskLaunch(task) { onExpire in
                task.expirationHandler = onExpire
            }
        }
    }
    #endif

    public func register(onSystemExpiration: @escaping @MainActor () -> Void) {
        setSystemExpirationHandler(onSystemExpiration)
        #if os(iOS)
        guard !Self.registered else { return }
        Self.registered = true
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.taskIdentifier,
            using: nil,
            launchHandler: Self.makeBGTaskLaunchHandler(for: self)
        )
        #endif
    }

    /// Acquires short-window background execution time, keeps the screen awake,
    /// and schedules the `BGTaskScheduler` continuation request for an active transfer.
    public func submitContinuedTransferRequest(isSending: Bool) {
        isTransferActive = true
        setKeepScreenAwake(true)
        beginShortBackgroundTask()
        #if os(iOS)
        let request = BGProcessingTaskRequest(identifier: Self.taskIdentifier)
        request.requiresNetworkConnectivity = true
        request.requiresExternalPower = false
        try? BGTaskScheduler.shared.submit(request)
        #endif
        _ = isSending
    }

    /// Completes any retained `BGTask` with the given status once teardown or transfer ends.
    public func finishActiveTask(success: Bool = true) {
        activeTaskSlot.completeCurrent(success: success)
    }

    /// Releases the screen wake-lock, ends any active short background task, cancels
    /// pending `BGTaskScheduler` requests, and (unless `completeActiveTask` is false)
    /// completes any retained `BGTask`. The system-expiration path passes false because
    /// it completes the expiring task by its own token.
    public func cancelPendingRequests(taskSucceeded: Bool = true, completeActiveTask: Bool = true) {
        activeTaskSlot.deactivateAndCompleteCurrent(
            success: taskSucceeded,
            completeTask: completeActiveTask
        )
        isTransferActive = false
        setKeepScreenAwake(false)
        endShortBackgroundTask()
        #if os(iOS)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.taskIdentifier)
        #endif
    }

    /// Atomically persists a Rust-built `BackgroundTransferCheckpoint` JSON file
    /// inside `containerRoot/Checkpoints/checkpoint.json` (strictly isolated from `SharedInbox`).
    @discardableResult
    public func persistCheckpoint(
        isSending: Bool,
        doneBytes: UInt64,
        totalBytes: UInt64,
        expiredBySystem: Bool,
        preferredLanguages: [String],
        numericLocale: String?,
        bridge: any MobileBridgeProtocol,
        containerRoot: URL
    ) -> URL? {
        let direction = isSending ? "sending" : "receiving"
        guard let json = bridge.buildCheckpointJSON(
            direction: direction,
            doneBytes: doneBytes,
            totalBytes: totalBytes,
            expiredBySystem: expiredBySystem,
            preferredLanguages: preferredLanguages,
            numericLocale: numericLocale
        ),
            !json.isEmpty,
            bridge.parseCheckpoint(checkpointJSON: json)?.ok == true
        else {
            return nil
        }
        let checkpointsDir = containerRoot.appendingPathComponent(Self.checkpointDirectoryName, isDirectory: true)
        try? FileManager.default.createDirectory(at: checkpointsDir, withIntermediateDirectories: true)
        let dest = checkpointsDir.appendingPathComponent(Self.checkpointFileName)
        do {
            try Data(json.utf8).write(to: dest, options: [.atomic])
            return dest
        } catch {
            return nil
        }
    }

    /// Loads, Rust-validates, and removes any persisted `Checkpoints/checkpoint.json`
    /// from `containerRoot`.
    public func consumePersistedCheckpoint(
        bridge: any MobileBridgeProtocol,
        containerRoot: URL
    ) -> RustMobileCheckpoint? {
        let fm = FileManager.default
        let path = containerRoot
            .appendingPathComponent(Self.checkpointDirectoryName, isDirectory: true)
            .appendingPathComponent(Self.checkpointFileName)
        guard let attrs = try? fm.attributesOfItem(atPath: path.path),
              let fileType = attrs[.type] as? FileAttributeType
        else {
            return nil
        }
        guard fileType == .typeRegular,
              let size = (attrs[.size] as? NSNumber)?.uint64Value,
              size <= Self.maxCheckpointBytes
        else {
            try? fm.removeItem(at: path)
            return nil
        }
        guard let rawJSON = try? String(contentsOf: path, encoding: .utf8) else {
            try? fm.removeItem(at: path)
            return nil
        }
        try? fm.removeItem(at: path)
        guard let parsed = bridge.parseCheckpoint(checkpointJSON: rawJSON), parsed.ok else {
            return nil
        }
        return parsed
    }

    private func beginShortBackgroundTask() {
        #if os(iOS)
        guard shortBackgroundTaskID == .invalid else { return }
        let id = UIApplication.shared.beginBackgroundTask(withName: Self.taskIdentifier) { [weak self] in
            // UIKit invokes beginBackgroundTask's expiration handler synchronously on the main
            // thread and requires endBackgroundTask(_:) before this closure returns.
            MainActor.assumeIsolated {
                self?.invokeSystemExpiration()
            }
        }
        shortBackgroundTaskID = id
        #endif
    }

    private func endShortBackgroundTask() {
        #if os(iOS)
        guard shortBackgroundTaskID != .invalid else { return }
        let id = shortBackgroundTaskID
        shortBackgroundTaskID = .invalid
        UIApplication.shared.endBackgroundTask(id)
        #endif
    }

    private func setKeepScreenAwake(_ enabled: Bool) {
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = enabled
        #else
        _ = enabled
        #endif
    }
}
