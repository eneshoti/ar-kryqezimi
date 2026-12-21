// ======================================================================
// LessonSession.swift
// Logjika e një mësimi, pa AR (mund të testohet më vete).
// Mban fazën (përgjigje / rezultat), prekjet e pranuara, gabimet, yjet dhe provimin (5 situata, kalohet me 80%).
// Funksioni kryesor: handleTap(_:) vendos nëse prekja është e saktë, e gabuar apo shumë e hershme.
// ======================================================================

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

    /// Replays the correct order after a lesson ("Shiko radhën").
    @Published private(set) var replayToken = UUID()
    /// "Hyr në kryqëzim": the scene grows around the user, who stands on the pavement.
    @Published private(set) var streetLevel = false
    /// Hand gestures in front of the camera (Vision hand pose).
    @Published var handGestures = false
    /// Real objects (walls, furniture, people, hands) hide the virtual scene behind them.
    @Published var occlusion = true
    /// Step of the AR explanation (0 = the rule, 1...n = each road user in order); nil when closed.
    @Published private(set) var explainStep: Int?

    var explainStepCount: Int { scenario.participants.count + 1 }

    /// Road users in the order they pass (stable for equal ranks).
    var explainOrder: [ARScenario.Participant] {
        scenario.participants.enumerated()
            .sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }
            .map { $0.element }
    }

    static let ordinals = ["I pari", "I dyti", "I treti", "I katërti", "I pesti"]

    /// True when the explanation was opened before answering ("Shiko si bëhet"): afterwards the learner
    /// practises a NEW variant of the same rule (worked example first, then own attempt).
    private(set) var explainBeforeAnswer = false

    func startExplanation() {
        guard scenario != .overtaking, phase == .finished || phase == .answering else { return }
        explainBeforeAnswer = phase == .answering
        explainStep = 0
    }

    func nextExplanation() {
        guard let step = explainStep else { return }
        explainStep = min(step + 1, explainStepCount - 1)
    }

    func previousExplanation() {
        guard let step = explainStep else { return }
        explainStep = max(step - 1, 0)
    }

    func endExplanation() {
        if explainBeforeAnswer {
            explainBeforeAnswer = false
            resetProgress()       // a fresh, different situation to try alone
            message = "Tani provo vetë. Situata është e re: " + scenario.prompt
            return
        }
        explainStep = nil
        restartToken = UUID()   // put the scene back to a clean state
        phase = .finished
    }

    /// Asks the UI to go to the next lesson (sent by a hand gesture).
    @Published private(set) var advanceToken = UUID()

    // MARK: - Exam

    struct ExamResult: Identifiable {
        let id = UUID()
        let scenario: ARScenario
        let stars: Int
        let mistakes: Int
    }

    /// Lessons of the running exam; empty when practising.
    @Published private(set) var examItems: [ARScenario] = []
    @Published private(set) var examIndex = 0
    @Published private(set) var examResults: [ExamResult] = []
    @Published private(set) var examFinished = false

    var isExam: Bool { !examItems.isEmpty }
    var examScore: Int { examResults.reduce(0) { $0 + $1.stars } }
    var examMaxScore: Int { examItems.count * 3 }
    var examPassed: Bool { examMaxScore > 0 && Double(examScore) / Double(examMaxScore) >= 0.8 }

    // SHPJEGIM: provimi = 5 mësime të rastësishme pa ndihmë; kalohet me 80% (shiko advance()).
    func startExam() {
        examItems = Array(ARScenario.allCases.shuffled().prefix(5))
        examIndex = 0
        examResults = []
        examFinished = false
        scenario = examItems[0]
        resetProgress()
    }

    func endExam() {
        examItems = []
        examResults = []
        examFinished = false
        resetProgress()
    }

    /// Next lesson in practice, next question in an exam, or the exam summary after the last one.
    func advance() {
        if let step = explainStep {
            if step + 1 < explainStepCount { nextExplanation() } else { endExplanation() }
            return
        }
        if isExam {
            if examFinished {
                endExam()
            } else if examIndex + 1 < examItems.count {
                examIndex += 1
                scenario = examItems[examIndex]
                resetProgress()
            } else {
                examFinished = true
            }
            return
        }
        let all = ARScenario.allCases
        let index = all.firstIndex(of: scenario) ?? 0
        scenario = all[(index + 1) % all.count]
        resetProgress()
    }

    func requestAdvance() { advanceToken = UUID() }

    func requestReplay() {
        guard phase == .finished, scenario != .overtaking else { return }
        replayToken = UUID()
    }

    func toggleStreetLevel() { streetLevel.toggle() }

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
        examItems = []
        examResults = []
        examFinished = false
        scenario = newScenario
        resetProgress()
    }

    func setPlaced(_ placed: Bool) {
        isPlaced = placed
        streetLevel = false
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
        explainStep = nil
        // A new situation every time: the same rule seen from another side (not for overtaking).
        ARScenario.variant = scenario == .overtaking ? 0 : Int.random(in: 0..<4)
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

    // SHPJEGIM (logjika kryesore e rregullave):
    // 1. Gjej rank-un më të ulët ndër ata që s'kanë kaluar ende: ai duhet të kalojë tani.
    // 2. Nëse makina e prekur ka rank më të lartë → GABIM (kthen arsyen e rregullit).
    // 3. Nëse ai para saj ende s'ka dalë nga kryqëzimi → "prit" (shumë herët, pa gabim).
    // 4. Përndryshe → SAKTË; ruajmë radhën dhe kur del nga kryqëzimi (clearAt).
    func handleTap(_ name: String, now: Date = Date()) -> TapOutcome {
        guard phase == .answering, explainStep == nil,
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
        guard phase == .answering, !isExam else { return }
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
        // Exam is strict: one mistake costs two stars.
        stars = isExam ? max(0, 3 - 2 * mistakes) : max(1, 3 - mistakes - (hintsUsed > 0 ? 1 : 0))
        phase = .finished
        message = scenario.explanation
        if isExam {
            examResults.append(ExamResult(scenario: scenario, stars: stars, mistakes: mistakes))
        }
        messageIsError = false
        if !isExam { onFinished?(scenario, stars) }
    }
}


enum AdjustCommand {
    case forward, back, left, right
    case rotateLeft, rotateRight, quarterTurn
    case bigger, smaller
    case faceMe
}
