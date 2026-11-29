import Foundation
import QuartzCore
import SnapshotTesting
import UIKit

@MainActor
final class SnapshotProfile {
    static let isEnabled = ProcessInfo.processInfo.environment["IDWALLET_SNAPSHOT_PROFILE"] == "1"
    @TaskLocal static var current: SnapshotProfile?

    private let start = CACurrentMediaTime()
    private let name: String
    private var times: [String: Double] = [:]

    init(file: StaticString, test: String, appearance: UIUserInterfaceStyle) {
        name = "\(URL(fileURLWithPath: String(describing: file)).deletingPathExtension().lastPathComponent)/\(test).\(appearance == .dark ? "dark" : "light")"
    }

    func didPrepare() {
        times["setup"] = CACurrentMediaTime() - start - times.values.reduce(0, +)
    }

    func measure<Result>(_ phase: String, _ body: () -> Result) -> Result {
        let start = CACurrentMediaTime()
        defer { times[phase, default: 0] += CACurrentMediaTime() - start }
        return body()
    }

    func instrument<Value>(_ strategy: Snapshotting<Value, UIImage>) -> Snapshotting<Value, UIImage> {
        var result = strategy
        result.snapshot = { value in
            Async { callback in
                let start = CACurrentMediaTime()
                strategy.snapshot(value).run { image in
                    self.times["capture", default: 0] += CACurrentMediaTime() - start
                    callback(image)
                }
            }
        }
        result.diffing.fromData = { data in self.measure("referenceDecode") { strategy.diffing.fromData(data) } }
        result.diffing.toData = { image in self.measure("encode") { strategy.diffing.toData(image) } }
        result.diffing.diffV2 = { reference, snapshot in
            self.measure("compare") { strategy.diffing.diffV2(reference, snapshot) }
        }
        return result
    }

    func finish(recorded: Bool) {
        let total = CACurrentMediaTime() - start
        times["other"] = total - times.values.reduce(0, +)
        times["total"] = total
        let data = try! JSONSerialization.data(withJSONObject: ["name": name, "seconds": times, "recorded": recorded], options: [.sortedKeys])
        print("SNAPSHOT_PROFILE \(String(decoding: data, as: UTF8.self))")
    }
}
