import Foundation
import Combine

/// State of one interactive lesson: which entities the learner has tapped, in which order,
/// how many mistakes were made, and what the HUD should say. It contains NO RealityKit code:
/// the AR coordinator reports taps in and animates whatever the outcome says.
final class LessonSession: ObservableObject {
    enum Phase {
        case scanning   // waiting for the intersection to be placed
        case answering  // learner is tapping
        case finished   // result card is showing
    }

    enum TapOutcome {
        case ignored
        /// Right choice but a previous vehicle/pedestrian has not cleared the junction yet.
        case tooEarly
        case wrong(reason: String)
        case accepted(order: Int, completedRank: Int?, isLast: Bool)
    }

    @Published private(set) var scenario: ARScenario = .priority
    @Published private(set) var phase: Phase = .scanning
    @Published private(set) var accepted: [String] = []
    @Published private(set) var mistakes = 0
    @Published private(set) var hintsUsed = 0
    @Published private(set) var message = ""
    @Published private(set) var messageIsError = false
    @Published private(set) var stars = 0
    @Published private(set) var restartToken = UUID()
    @Published private(set) var environment: SceneEnvironment = .day
    /// Name of the vehicle whose windscreen view is shown in the corner, if any.
    @Published private(set) var driverView: String?
    @Published private(set) var hintToken = UUID()
    private(set) var hintNames: [String] = []
    /// Last repositioning command from the adjust panel (buttons only, no finger gestures).
    @Published private(set) var adjust: AdjustCommand?
    @Published private(set) var adjustToken = UUID()

    func sendAdjust(_ command: AdjustCommand) {
        adjust = command
        adjustToken = UUID()
    }

    /// Called once when a lesson is completed: (lesson, stars 1...3).
    var onFinished: ((ARScenario, Int) -> Void)?

    private var isPlaced = false
    private var clearAt: [String: Date] = [:]

    var total: Int { scenario.participants.count }

    // MARK: - Lifecycle

    func select(_ newScenario: ARScenario) {
        scenario = newScenario
        resetProgress()
    }

    func setPlaced(_ placed: Bool) {
        isPlaced = placed
        resetProgress()
    }

    func restart() {
        resetProgress()
    }

    /// Cycles through the lesson's vehicles, then switches the driver's view off.
    func cycleDriverView() {
        let names = scenario.participants.map { $0.name }.filter { $0.hasPrefix("Vehicle_") }
        guard !names.isEmpty else { return }
        if let current = driverView, let index = names.firstIndex(of: current) {
            driverView = index + 1 < names.count ? names[index + 1] : nil
        } else {
            driverView = names[0]
        }
    }

    private func resetProgress() {
        driverView = nil
        accepted = []
        mistakes = 0
        hintsUsed = 0
        stars = 0
        clearAt = [:]
        hintNames = []
        environment = environment.next(after: environment)
        phase = isPlaced ? .answering : .scanning
        message = isPlaced ? scenario.prompt : ""
        messageIsError = false
        restartToken = UUID()
    }

    // MARK: - Taps

    func handleTap(_ name: String, now: Date = Date()) -> TapOutcome {
        guard phase == .answering,
              let tapped = scenario.participants.first(where: { $0.name == name }),
              !accepted.contains(name) else { return .ignored }

        let remaining = scenario.participants.filter { !accepted.contains($0.name) }
        let lowestRank = remaining.map { $0.rank }.min() ?? 0

        if tapped.rank > lowestRank {
            mistakes += 1
            message = tapped.reason
            messageIsError = true
            return .wrong(reason: tapped.reason)
        }

        // Everything with a lower rank must have cleared the junction before this one may enter.
        let blocked = scenario.participants.contains { other in
            other.rank < tapped.rank && (clearAt[other.name] ?? .distantFuture) > now
        }
        if blocked {
            message = "Prit sa të kalojë plotësisht ai para teje."
            messageIsError = false
            return .tooEarly
        }

        accepted.append(name)
        clearAt[name] = now.addingTimeInterval(tapped.clearDelay)
        let order = accepted.count

        let sameRank = scenario.participants.filter { $0.rank == tapped.rank }
        let rankDone = sameRank.allSatisfy { accepted.contains($0.name) }
        let isLast = accepted.count == total

        message = isLast ? "Saktë. Shiko si përfundon situata." : "Saktë. Vazhdo me radhën e ardhshme."
        messageIsError = false
        return .accepted(order: order, completedRank: rankDone ? tapped.rank : nil, isLast: isLast)
    }

    /// A tap that is right in principle but at the wrong moment (overtaking into oncoming traffic).
    func registerMistake(_ reason: String) {
        guard phase == .answering else { return }
        mistakes += 1
        message = reason
        messageIsError = true
    }

    /// Names of the entities that may be tapped next.
    func nextNames() -> [String] {
        let remaining = scenario.participants.filter { !accepted.contains($0.name) }
        guard let lowest = remaining.map({ $0.rank }).min() else { return [] }
        return remaining.filter { $0.rank == lowest }.map { $0.name }
    }

    func requestHint() {
        guard phase == .answering else { return }
        hintsUsed += 1
        if scenario == .overtaking {
            hintNames = []
            message = "Ndihmë: prit derisa makina përballë të kalojë dhe mos ka tjetër të afërt. Pastaj prek makinën tënde."
            messageIsError = false
            hintToken = UUID()
            return
        }
        hintNames = nextNames()
        message = "Ndihmë: ai që po pulson ka përparësi tani."
        messageIsError = false
        hintToken = UUID()
    }

    func showResult() {
        guard phase == .answering else { return }
        stars = max(1, 3 - mistakes - (hintsUsed > 0 ? 1 : 0))
        phase = .finished
        message = scenario.explanation
        messageIsError = false
        onFinished?(scenario, stars)
    }
}


enum AdjustCommand {
    case forward, back, left, right
    case rotateLeft, rotateRight, quarterTurn
    case bigger, smaller
    case faceMe
}
