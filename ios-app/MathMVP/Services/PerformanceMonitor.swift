import Foundation
import QuartzCore
import UIKit

struct PerformanceSnapshot: Equatable {
    let startupMilliseconds: Double
    let startupWithinBudget: Bool
    let memoryMB: Double
    let memoryWithinBudget: Bool
    let averageFPS: Double
    let fpsWithinBudget: Bool

    static let initial = PerformanceSnapshot(
        startupMilliseconds: 0,
        startupWithinBudget: true,
        memoryMB: 0,
        memoryWithinBudget: true,
        averageFPS: 60,
        fpsWithinBudget: true
    )
}

final class PerformanceMonitor {
    static let shared = PerformanceMonitor()

    private let startupStart = CFAbsoluteTimeGetCurrent()
    private let startupBudgetMs = 1800.0
    private let memoryBudgetMB = 260.0
    private let fpsBudget = 45.0

    private var startupCompletedAtMs: Double?

    private var displayLink: CADisplayLink?
    private var fpsSamples: [Double] = []
    private let lock = NSLock()

    private init() {}

    func markStartupCompleted() {
        lock.lock()
        defer { lock.unlock() }

        if startupCompletedAtMs == nil {
            startupCompletedAtMs = (CFAbsoluteTimeGetCurrent() - startupStart) * 1000
            AppLogger.app.info("startup complete ms=\(startupCompletedAtMs ?? 0)")
        }
    }

    func startFPSTracking() {
        lock.lock()
        defer { lock.unlock() }

        guard displayLink == nil else {
            return
        }

        let link = CADisplayLink(target: self, selector: #selector(handleDisplayLink(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func stopFPSTracking() {
        lock.lock()
        defer { lock.unlock() }
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func handleDisplayLink(_ link: CADisplayLink) {
        let fps = Double(link.preferredFramesPerSecond > 0 ? link.preferredFramesPerSecond : 60)
        lock.lock()
        fpsSamples.append(fps)
        if fpsSamples.count > 240 {
            fpsSamples.removeFirst(fpsSamples.count - 240)
        }
        lock.unlock()
    }

    func snapshot() -> PerformanceSnapshot {
        lock.lock()
        let startup = startupCompletedAtMs ?? ((CFAbsoluteTimeGetCurrent() - startupStart) * 1000)
        let fpsAverage = fpsSamples.isEmpty
            ? 60.0
            : fpsSamples.reduce(0, +) / Double(fpsSamples.count)
        lock.unlock()

        let memory = currentMemoryMB()
        return PerformanceSnapshot(
            startupMilliseconds: round(startup * 10) / 10,
            startupWithinBudget: startup <= startupBudgetMs,
            memoryMB: round(memory * 10) / 10,
            memoryWithinBudget: memory <= memoryBudgetMB,
            averageFPS: round(fpsAverage * 10) / 10,
            fpsWithinBudget: fpsAverage >= fpsBudget
        )
    }

    private func currentMemoryMB() -> Double {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        let result: kern_return_t = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                task_info(
                    mach_task_self_,
                    task_flavor_t(MACH_TASK_BASIC_INFO),
                    $0,
                    &count
                )
            }
        }
        if result == KERN_SUCCESS {
            return Double(info.resident_size) / (1024 * 1024)
        }
        return 0
    }
}
