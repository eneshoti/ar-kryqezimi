import Foundation
import Darwin

/// Tiny "black box" for crashes on a sideloaded build where no crash report is available.
/// Every important step writes one line to a file and flushes it to disk immediately, so after a crash
/// the last line shows where the app died. Objective-C exceptions and fatal signals add their own line.
/// On the next launch the trail of an unfinished session is shown to the user (see ContentView).
enum CrashTrail {
    private static var fd: Int32 = -1
    private static let fileName = "crash_trail.txt"
    private static let cleanName = "crash_trail_clean"

    /// Trail of the previous session if it did not end cleanly (nil otherwise).
    private(set) static var previousTrail: String?

    private static var directory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static func start() {
        let file = directory.appendingPathComponent(fileName)
        let clean = directory.appendingPathComponent(cleanName)
        if FileManager.default.fileExists(atPath: file.path),
           !FileManager.default.fileExists(atPath: clean.path),
           let text = try? String(contentsOf: file, encoding: .utf8), !text.isEmpty {
            let lines = text.split(separator: "\n").suffix(14)
            previousTrail = lines.joined(separator: "\n")
        }
        try? FileManager.default.removeItem(at: clean)
        fd = open(file.path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)

        NSSetUncaughtExceptionHandler { exception in
            CrashTrail.mark("EXCEPTION \(exception.name.rawValue): \(exception.reason ?? "-")")
        }
        for sig in [SIGABRT, SIGTRAP, SIGSEGV, SIGBUS, SIGILL, SIGFPE] {
            signal(sig) { number in
                // Only async-signal-safe calls here.
                var text: StaticString = "SIGNAL (crash)\n"
                switch number {
                case SIGABRT: text = "SIGNAL SIGABRT (abort / RealityKit assertion)\n"
                case SIGTRAP: text = "SIGNAL SIGTRAP (Swift runtime error)\n"
                case SIGSEGV: text = "SIGNAL SIGSEGV (bad memory access)\n"
                case SIGBUS: text = "SIGNAL SIGBUS (bad memory access)\n"
                default: break
                }
                _ = write(CrashTrail.fd, text.utf8Start, text.utf8CodeUnitCount)
                fsync(CrashTrail.fd)
                signal(number, SIG_DFL)
                raise(number)
            }
        }
        mark("Aplikacioni u nis")
    }

    /// Writes one line and forces it to disk.
    static func mark(_ step: String) {
        guard fd >= 0 else { return }
        if step == "Aktiv" {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(cleanName))
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        let line = "\(formatter.string(from: Date()))  \(step)\n"
        line.withCString { pointer in
            _ = write(fd, pointer, strlen(pointer))
        }
        fsync(fd)
    }

    /// Called when the app goes to the background normally: the session is not a crash.
    static func markClean() {
        FileManager.default.createFile(atPath: directory.appendingPathComponent(cleanName).path, contents: Data())
    }

    static func clearPrevious() { previousTrail = nil }
}
