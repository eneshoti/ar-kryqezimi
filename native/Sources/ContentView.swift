// ======================================================================
// ContentView.swift
// Ndërfaqja kryesore (SwiftUI): ekrani i parë, shiriti i mësimit në AR, panelet poshtë.
// Rrjedha: Kreu → "Hap laboratorin AR" → vendos kryqëzimin → përgjigju → rezultati → mësimi tjetër.
// "Mëso sot" ruan rezultatet në pajisje (AppStorage) dhe zgjedh mësimin që duhet përsëritur (përsëritje me intervale).
// Kjo pjesë vetëm SHFAQ gjendjen; logjika e mësimit është te LessonSession, AR-i te ARExperienceView.
// ======================================================================

import SwiftUI

struct ContentView: View {
    @State private var selectedTab: AppTab = .home
    @State private var isARActive = false
    @State private var isDepthDiagnosticActive = false
    @State private var isSimulatorActive = false
    @State private var depthDiagnosticStatus = "Duke përgatitur Metal dhe LiDAR…"
    @State private var status = "Lëviz telefonin ngadalë për të skanuar sipërfaqen."
    @State private var isPlaced = false
    @StateObject private var lesson = LessonSession()
    @State private var resetID = UUID()
    @State private var selectedAnswer: Int?
    @State private var hasAnswered = false
    @AppStorage("arKryqezimi.homeXP") private var score = 0
    @AppStorage("arKryqezimi.completedScenarioIDs") private var completedIDs = ""
    @AppStorage("arKryqezimi.totalCorrectAnswers") private var totalCorrectAnswers = 0
    @AppStorage("soundMuted") private var soundMuted = false
    /// "index:stars:day" per lesson, for the "Mëso sot" recommendation (weakest and longest-unseen first).
    @AppStorage("arKryqezimi.lessonMemory") private var lessonMemory = ""

    private let ink = Color(red: 0.055, green: 0.09, blue: 0.15)
    private let accent = Color(red: 0.23, green: 0.82, blue: 0.66)

    var body: some View {
        ZStack {
            ink.ignoresSafeArea()
            if isSimulatorActive {
                DrivingSimulatorView { isSimulatorActive = false }
            } else if isDepthDiagnosticActive {
                depthDiagnosticExperience
            } else if isARActive {
                arExperience
            } else {
                mainExperience
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if let trail = CrashTrail.previousTrail {
                crashTrailText = trail
                showCrashTrail = true
            }
        }
        .alert("Aplikacioni u mbyll herën e kaluar", isPresented: $showCrashTrail) {
            Button("Kopjo") {
                UIPasteboard.general.string = crashTrailText
                CrashTrail.clearPrevious()
            }
            Button("Mbyll", role: .cancel) { CrashTrail.clearPrevious() }
        } message: {
            Text("Hapat e fundit para mbylljes:\n\n" + crashTrailText)
        }
    }

    @State private var showCrashTrail = false
    @State private var crashTrailText = ""

    private var mainExperience: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    if selectedTab == .home {
                        homeContent
                    } else if selectedTab == .learn {
                        learnContent
                    } else {
                        progressContent
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            bottomNavigation
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13)
                        .fill(accent)
                        .frame(width: 42, height: 42)
                    Image(systemName: "car.side.fill")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(ink)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("AR KRYQËZIMI")
                        .font(.system(size: 16, weight: .black, design: .rounded))
                        .tracking(1.1)
                    Text("MËSO. VËZHGO. VENDOS.")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.35)
                        .foregroundStyle(.white.opacity(0.48))
                }
            }
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: "flame.fill")
                    .foregroundStyle(accent)
                Text("\(score) XP")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(.white.opacity(0.08), in: Capsule())
        }
    }

    private var homeContent: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 10) {
                Text("PËRGATITU PËR RRUGËN")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(2)
                    .foregroundStyle(accent)
                Text("Vendimet e sakta\nfillojnë këtu.")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .tracking(-0.8)
                    .lineSpacing(1)
                Text("Mëso rregullat e përparësisë përmes skenarëve interaktivë dhe realitetit të shtuar.")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineSpacing(4)
            }

            Button {
                isARActive = true
            } label: {
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 24)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.12, green: 0.43, blue: 0.40), Color(red: 0.08, green: 0.20, blue: 0.27)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    GeometryReader { proxy in
                        Image(systemName: "viewfinder")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 150, height: 150)
                            .foregroundStyle(.white.opacity(0.09))
                            .position(x: proxy.size.width - 48, y: 66)
                        Image(systemName: "car.2.fill")
                            .font(.system(size: 74, weight: .light))
                            .foregroundStyle(.white.opacity(0.15))
                            .rotationEffect(.degrees(-22))
                            .position(x: proxy.size.width - 75, y: 145)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 7) {
                            Circle().fill(accent).frame(width: 7, height: 7)
                            Text("PËRVOJË IMMERSIVE")
                                .font(.system(size: 9, weight: .bold))
                                .tracking(1.5)
                                .foregroundStyle(accent)
                        }
                        Text("Hap laboratorin AR")
                            .font(.system(size: 23, weight: .bold, design: .rounded))
                        Text("Vendose kryqëzimin në ambientin tënd real.")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.72))
                        HStack(spacing: 8) {
                            Text("Fillo tani")
                                .font(.system(size: 12, weight: .bold))
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundStyle(ink)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 10)
                        .background(accent, in: Capsule())
                    }
                    .padding(22)
                }
                .frame(height: 220)
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(.white.opacity(0.09), lineWidth: 1))
            }
            .buttonStyle(.plain)

            Button {
                lesson.select(recommendedLesson)
                isARActive = true
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("MËSO SOT").font(.system(size: 9, weight: .black)).tracking(1.5).foregroundStyle(accent)
                        Spacer()
                        Text(recommendedLesson.rawValue).font(.system(size: 11, weight: .bold)).foregroundStyle(.white.opacity(0.7))
                    }
                    Label(recommendedLesson.memory, systemImage: "brain.head.profile")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Zgjedhur për ty: mësimi që s'e ke bërë ende, ose ai ku gabove më shumë.")
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
                }
                .padding(15)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(accent.opacity(0.25), lineWidth: 1))
            }
            .buttonStyle(.plain)

            Button {
                isSimulatorActive = true
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "car.side.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(ink)
                        .frame(width: 48, height: 48)
                        .background(accent, in: RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Simulatori · Ulqin")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                        Text("Dritare AR · timon, pedale, marshe manuale · provim praktik")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    Spacer()
                    Image(systemName: "arrow.up.right").foregroundStyle(accent)
                }
                .padding(15)
                .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(accent.opacity(0.35), lineWidth: 1))
            }
            .buttonStyle(.plain)

            HStack(spacing: 10) {
                statCard(value: "\(ARScenario.allCases.count)", label: "Skenarë", icon: "signpost.right.fill")
                statCard(value: "AR", label: "3D interaktiv", icon: "arkit")
                statCard(value: "\(score)", label: "Pikë", icon: "trophy.fill")
            }

            Button {
                isDepthDiagnosticActive = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "sensor.tag.radiowaves.forward.fill")
                        .foregroundStyle(accent)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Diagnostika LiDAR · Metal")
                            .font(.system(size: 13, weight: .bold))
                        Text("Test laboratorik i hartës së thellësisë")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(accent)
                }
                .padding(15)
                .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(accent.opacity(0.25), lineWidth: 1))
            }
            .buttonStyle(.plain)

            Button {
                selectedTab = .learn
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "book.closed.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 44, height: 44)
                        .background(accent.opacity(0.13), in: RoundedRectangle(cornerRadius: 13))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Vazhdo mësimin")
                            .font(.system(size: 15, weight: .bold))
                        Text("\(ARScenario.allCases.count) skenarë interaktivë · progres i ruajtur")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer()
                    Image(systemName: "arrow.right")
                        .foregroundStyle(accent)
                }
                .padding(15)
                .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 17))
                .overlay(RoundedRectangle(cornerRadius: 17).stroke(accent.opacity(0.2), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private var quizCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("PYETJE PRAKTIKE")
                    .font(.system(size: 9, weight: .black))
                    .tracking(1.5)
                    .foregroundStyle(accent)
                Spacer()
                Text("01 / 04")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
            }
            Text("Në një kryqëzim pa shenja dhe pa semafor, cilin rregull duhet të kontrollosh?")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 8) {
                answerButton("Të drejtën e përparësisë nga e djathta", index: 0)
                answerButton("Vetëm madhësinë e automjetit", index: 1)
                answerButton("Shpejtësinë e automjetit tjetër", index: 2)
            }
            if hasAnswered {
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: selectedAnswer == 0 ? "checkmark.circle.fill" : "info.circle.fill")
                        .foregroundStyle(selectedAnswer == 0 ? accent : .orange)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(selectedAnswer == 0 ? "Saktë! +10 XP" : "Përgjigjja e saktë është alternativa e parë.")
                            .font(.system(size: 12, weight: .bold))
                        Text("Ky është një ushtrim demonstrues. Rregullat dhe skenarët finalë do të verifikohen sipas legjislacionit të Malit të Zi.")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.58))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                Button {
                    selectedAnswer = nil
                    hasAnswered = false
                } label: {
                    Text("Provo përsëri")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(accent)
                }
            }
        }
        .padding(17)
        .background(Color(red: 0.09, green: 0.15, blue: 0.20), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(accent.opacity(0.22), lineWidth: 1))
    }

    private func answerButton(_ title: String, index: Int) -> some View {
        let isSelected = selectedAnswer == index
        return Button {
            guard !hasAnswered else { return }
            selectedAnswer = index
            hasAnswered = true
            if index == 0 { score += 10 }
        } label: {
            HStack(spacing: 10) {
                Text(["A", "B", "C"][index])
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(isSelected ? ink : accent)
                    .frame(width: 25, height: 25)
                    .background(isSelected ? accent : accent.opacity(0.12), in: Circle())
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if hasAnswered && isSelected {
                    Image(systemName: index == 0 ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(index == 0 ? accent : .orange)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.3))
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? accent.opacity(0.12) : .white.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(isSelected ? accent.opacity(0.5) : .white.opacity(0.06), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(hasAnswered)
    }

    private var learnContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            LearningCenterView()
            Button {
                isARActive = true
            } label: {
                Label("Hap laboratorin AR", systemImage: "arkit")
                    .font(.system(size: 14, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(accent, in: RoundedRectangle(cornerRadius: 16))
                    .foregroundStyle(ink)
            }
        }
    }

    private var completedScenarioCount: Int {
        Set(completedIDs.split(separator: ",").compactMap { Int($0) }).count
    }

    private var progressContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            pageTitle("Progresi yt", subtitle: "Përcille përgatitjen dhe rezultatet e tua.")
            ZStack {
                RoundedRectangle(cornerRadius: 24).fill(Color.white.opacity(0.06))
                VStack(spacing: 8) {
                    Text("\(score)")
                        .font(.system(size: 48, weight: .bold, design: .rounded))
                        .foregroundStyle(accent)
                    Text("PIKË TË FITUARA")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.8)
                        .foregroundStyle(.white.opacity(0.55))
                }
                .padding(30)
            }
            .frame(height: 160)
            sectionHeading("Përmbledhja", trailing: "E RUAJTUR")
            HStack {
                summaryMetric("\(completedScenarioCount)/\(ARScenario.allCases.count)", "Skenarë të provuar")
                summaryMetric("\(totalCorrectAnswers)", "Përgjigje të sakta")
            }
            .padding(18)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18))
            Text("Pikët dhe rezultatet ruhen lokalisht në këtë pajisje dhe mbeten edhe pasi ta mbyllësh aplikacionin.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.45))
        }
    }

    private var depthDiagnosticExperience: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            DepthDiagnosticView(status: $depthDiagnosticStatus)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                HStack {
                    Button {
                        isDepthDiagnosticActive = false
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 15, weight: .bold))
                            .frame(width: 42, height: 42)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    Spacer()
                    VStack(spacing: 3) {
                        Text("DIAGNOSTIKA LiDAR")
                            .font(.system(size: 11, weight: .black))
                            .tracking(1.3)
                        Text("METAL · DEPTH MAP")
                            .font(.system(size: 8, weight: .bold))
                            .tracking(1.2)
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer()
                    Image(systemName: "wave.3.right")
                        .foregroundStyle(Color(red: 0.23, green: 0.82, blue: 0.66))
                        .frame(width: 42, height: 42)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)

                Text(depthDiagnosticStatus)
                    .font(.system(size: 11, weight: .medium))
                    .lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal, 18)

                Spacer()

                Text("Pamja bardh e zi paraqet distancën e matur nga LiDAR. Kjo fazë teston vetëm depth map; kryqëzimi AR nuk shfaqet këtu.")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.72))
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal, 18)
                    .padding(.bottom, 12)
            }
        }
    }

    private var completedScenarioIndexes: Set<Int> {
        Set(completedIDs.split(separator: ",").compactMap { Int($0) })
    }

    private struct LessonRecord { var stars: Int; var day: Int }

    private var lessonRecords: [Int: LessonRecord] {
        var out: [Int: LessonRecord] = [:]
        for item in lessonMemory.split(separator: ",") {
            let parts = item.split(separator: ":").compactMap { Int($0) }
            if parts.count == 3 { out[parts[0]] = LessonRecord(stars: parts[1], day: parts[2]) }
        }
        return out
    }

    private static var today: Int { Int(Date().timeIntervalSince1970 / 86_400) }

    /// Spaced repetition in its simplest form: never-done lessons first, then the weakest result,
    /// then the one not practised for the longest time.
    private var recommendedLesson: ARScenario {
        let records = lessonRecords
        let all = ARScenario.allCases
        if let fresh = all.indices.first(where: { records[$0] == nil }) { return all[fresh] }
        let ranked = all.indices.sorted { a, b in
            let ra = records[a]!, rb = records[b]!
            let scoreA = ra.stars * 3 - (ContentView.today - ra.day)
            let scoreB = rb.stars * 3 - (ContentView.today - rb.day)
            return scoreA < scoreB
        }
        return all[ranked.first ?? 0]
    }

    private func rememberResult(_ scenario: ARScenario, stars: Int) {
        guard let index = ARScenario.allCases.firstIndex(of: scenario) else { return }
        var records = lessonRecords
        // Keep the latest result (not the best): a lesson done badly today should come back soon.
        records[index] = LessonRecord(stars: stars, day: ContentView.today)
        lessonMemory = records.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value.stars):\($0.value.day)" }.joined(separator: ",")
    }

    private func recordLessonResult(_ scenario: ARScenario, stars: Int) {
        rememberResult(scenario, stars: stars)
        guard let index = ARScenario.allCases.firstIndex(of: scenario) else { return }
        let completed = completedScenarioIndexes
        guard !completed.contains(index) else { return }
        score += stars * 10
        totalCorrectAnswers += 1
        completedIDs = completed.union([index]).sorted().map(String.init).joined(separator: ",")
    }

    private func leaveAR() {
        isARActive = false
        isPlaced = false
        lesson.setPlaced(false)
    }

    private func replaceScene() {
        resetID = UUID()
        isPlaced = false
        lesson.setPlaced(false)
        status = "Skanimi u rifillua. Drejtoje kamerën te një sipërfaqe e sheshtë."
    }

    private func nextLesson() {
        lesson.advance()
    }

    private var arExperience: some View {
        ZStack {
            ARExperienceView(resetID: resetID, status: $status, isPlaced: $isPlaced, session: lesson)
                .ignoresSafeArea()

            // Time of day: the camera image cannot be darkened in RealityKit, so a tint does it.
            let tint = lesson.environment.tint
            Color(red: tint.red, green: tint.green, blue: tint.blue)
                .opacity(isPlaced ? tint.opacity : 0)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .animation(.easeInOut(duration: 0.6), value: lesson.environment)

            // Soft top and bottom shading keeps the HUD readable over any camera image.
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 170)
                Spacer()
                LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 300)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 10) {
                arTopBar
                if showAdjust && isPlaced { arAdjustCard }
                Spacer()
                if lesson.phase == .scanning { arScanCoach }
                if lesson.handGestures && isPlaced && lesson.phase != .scanning { handGestureHint }
                arPanel
            }
        }
        .onChange(of: lesson.advanceToken) { _, _ in
            lesson.advance()
        }
        .onAppear {
            isPlaced = false
            lesson.setPlaced(false)
            lesson.onFinished = { scenario, stars in
                recordLessonResult(scenario, stars: stars)
            }
        }
    }

    @State private var showAdjust = false

    private var arTopBar: some View {
        VStack(spacing: 8) {
            HStack {
                Button { leaveAR() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .bold))
                        .frame(width: 42, height: 42)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .accessibilityLabel("Mbyll AR")
                Spacer()
                Menu {
                    Section("Mësime") {
                        ForEach(ARScenario.allCases) { scenario in
                            Button {
                                lesson.select(scenario)
                            } label: {
                                let index = ARScenario.allCases.firstIndex(of: scenario) ?? 0
                                Label(scenario.rawValue, systemImage: completedScenarioIndexes.contains(index) ? "checkmark.circle.fill" : "circle")
                            }
                        }
                    }
                    Section("Provim") {
                        Button {
                            lesson.startExam()
                        } label: {
                            Label("Fillo provimin (5 pyetje)", systemImage: "graduationcap.fill")
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(lesson.isExam ? "Provim \(min(lesson.examIndex + 1, lesson.examItems.count))/\(lesson.examItems.count)" : lesson.scenario.rawValue)
                            .font(.system(size: 12, weight: .bold))
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 42)
                    .background(.ultraThinMaterial, in: Capsule())
                }
                .accessibilityLabel("Zgjidh mësimin")
                Spacer()
                if isPlaced {
                    Button { withAnimation(.easeOut(duration: 0.2)) { showAdjust.toggle() } } label: {
                        Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                            .font(.system(size: 14, weight: .bold))
                            .frame(width: 42, height: 42)
                            .foregroundStyle(showAdjust ? ink : .white)
                            .background(showAdjust ? AnyShapeStyle(accent) : AnyShapeStyle(Material.ultraThinMaterial), in: Circle())
                    }
                    .accessibilityLabel("Rregullo pozicionin")
                }
                // Everything else lives in one menu, so the screen stays calm while learning.
                Menu {
                    if isPlaced {
                        Button { lesson.toggleStreetLevel() } label: {
                            Label(lesson.streetLevel ? "Dil nga kryqëzimi" : "Hyr në kryqëzim", systemImage: "figure.walk")
                        }
                        Button { lesson.handGestures.toggle() } label: {
                            Label(lesson.handGestures ? "Fik gjestet me dorë" : "Gjestet me dorë", systemImage: "hand.raised.fill")
                        }
                    }
                    Button { soundMuted.toggle() } label: {
                        Label(soundMuted ? "Ndiz tingullin" : "Fik tingullin", systemImage: soundMuted ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    }
                    Button { replaceScene() } label: {
                        Label("Vendose kryqëzimin sërish", systemImage: "arrow.triangle.2.circlepath.camera")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16, weight: .bold))
                        .frame(width: 42, height: 42)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .accessibilityLabel("Më shumë")
            }
            if !isPlaced {
            HStack(spacing: 7) {
                Circle().fill(isPlaced ? Color.green : Color.orange).frame(width: 7, height: 7)
                Text(status)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(.ultraThinMaterial, in: Capsule())
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
    }

    private var arAdjustCard: some View {
        VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 18) {
                VStack(spacing: 6) {
                    adjustButton("chevron.up") { lesson.sendAdjust(.forward) }
                    HStack(spacing: 6) {
                        adjustButton("chevron.left") { lesson.sendAdjust(.left) }
                        adjustButton("chevron.down") { lesson.sendAdjust(.back) }
                        adjustButton("chevron.right") { lesson.sendAdjust(.right) }
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        adjustButton("rotate.left") { lesson.sendAdjust(.rotateLeft) }
                        adjustButton("rotate.right") { lesson.sendAdjust(.rotateRight) }
                        adjustButton("square.on.square") { lesson.sendAdjust(.quarterTurn) }
                    }
                    HStack(spacing: 6) {
                        adjustButton("minus") { lesson.sendAdjust(.smaller) }
                        adjustButton("plus") { lesson.sendAdjust(.bigger) }
                        adjustButton("person.fill.viewfinder") { lesson.sendAdjust(.faceMe) }
                    }
                }
            }
            HStack {
                Text("Lëviz · Rrotullo (15°, 90°) · Madhësia · Kthe nga unë")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                Button("Gati") { withAnimation { showAdjust = false } }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(accent, in: Capsule())
                    .foregroundStyle(ink)
            }
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
        .padding(.horizontal, 18)
        .transition(.opacity)
    }

    private func adjustButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .frame(width: 44, height: 40)
                .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }

    private var arScanCoach: some View {
        VStack(spacing: 10) {
            Image(systemName: "viewfinder")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(accent)
            Text("Drejtoje kamerën nga një tavolinë")
                .font(.system(size: 15, weight: .bold, design: .rounded))
            Text("Lëvize telefonin ngadalë. Kur sipërfaqja njihet, prek ekranin për ta vendosur kryqëzimin.")
                .font(.system(size: 12))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.75))
                .padding(.horizontal, 36)
        }
        .padding(.bottom, 14)
        .transition(.opacity)
    }

    @ViewBuilder
    private var arPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            if lesson.explainStep != nil {
                arExplainPanel
            } else {
            switch lesson.phase {
            case .scanning:
                Text("Zgjidh mësimin lart (menuja), pastaj prek tavolinën për ta vendosur kryqëzimin.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
            case .answering:
                arAnsweringPanel
            case .finished:
                if lesson.isExam && lesson.examFinished {
                    arExamSummary
                } else {
                    arResultPanel
                }
            }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.08), lineWidth: 1))
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: lesson.phase)
    }

    private var arAnsweringPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(lesson.isExam
                     ? "PROVIM · PYETJA \(lesson.examIndex + 1) NGA \(lesson.examItems.count) · \(lesson.scenario.rawValue.uppercased())"
                     : "HAPI \(min(lesson.accepted.count + 1, lesson.total)) NGA \(lesson.total) · \(lesson.scenario.rawValue.uppercased())")
                    .font(.system(size: 9, weight: .black))
                    .tracking(1.3)
                    .foregroundStyle(accent)
                Spacer()
                Text("\(lesson.accepted.count)/\(lesson.total)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
            }
            Text(lesson.scenario.prompt)
                .font(.system(size: 14, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
            if !lesson.isExam {
                Label(lesson.scenario.memory, systemImage: "brain.head.profile")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(accent)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                ForEach(0..<lesson.total, id: \.self) { index in
                    let done = index < lesson.accepted.count
                    Text("\(index + 1)")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .foregroundStyle(done ? ink : .white.opacity(0.5))
                        .frame(width: 30, height: 30)
                        .background(done ? accent : Color.white.opacity(0.12), in: Circle())
                }
                Spacer()
            }

            if !lesson.message.isEmpty && lesson.message != lesson.scenario.prompt {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: lesson.messageIsError ? "xmark.octagon.fill" : "checkmark.circle.fill")
                        .foregroundStyle(lesson.messageIsError ? Color.orange : Color.green)
                    Text(lesson.message)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(lesson.messageIsError ? Color.orange : Color.white)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .transition(.opacity)
            }

            HStack(spacing: 10) {
                if !lesson.isExam {
                    if lesson.scenario != .overtaking && lesson.accepted.isEmpty {
                        arSecondaryButton("Shiko si", icon: "play.fill") { lesson.startExplanation() }
                    } else {
                        arSecondaryButton("Ndihmë", icon: "lightbulb.fill") { lesson.requestHint() }
                    }
                    Button { lesson.restart() } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 13, weight: .bold))
                            .frame(width: 38, height: 38)
                            .background(Color.white.opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Nga e para")
                }
                arSecondaryButton(lesson.driverView == nil ? "Shoferi" : "Mbyll", icon: "steeringwheel") {
                    lesson.cycleDriverView()
                }
                Spacer()
            }
        }
        .animation(.easeOut(duration: 0.2), value: lesson.message)
        .onAppear { CrashTrail.mark("UI: paneli i mësimit") }
    }

    private var arResultPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                ForEach(1...3, id: \.self) { index in
                    Image(systemName: index <= lesson.stars ? "star.fill" : "star")
                        .font(.system(size: 22))
                        .foregroundStyle(index <= lesson.stars ? Color.yellow : Color.white.opacity(0.3))
                }
                Spacer()
                Text(lesson.stars == 3 ? "Perfekt!" : (lesson.stars == 2 ? "Mirë!" : (lesson.stars == 1 ? "Provo për më shumë yje" : "Gabim")))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
            }
            Label(lesson.scenario.memory, systemImage: "brain.head.profile")
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(accent)
                .fixedSize(horizontal: false, vertical: true)
            if !lesson.isExam { recallQuestion }
            if lesson.isExam || recallChoice != nil {
                Text("Pse kështu?")
                    .font(.system(size: 10, weight: .black))
                    .tracking(1.2)
                    .foregroundStyle(accent)
                Text(lesson.scenario.explanation)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                if lesson.scenario != .overtaking {
                    arSecondaryButton("Shpjegimi në AR", icon: "play.rectangle.fill") { lesson.startExplanation() }
                }
                if !lesson.isExam {
                    arSecondaryButton("Provo", icon: "arrow.counterclockwise") { lesson.restart() }
                }
                Button { nextLesson() } label: {
                    Label(lesson.isExam
                          ? (lesson.examIndex + 1 < lesson.examItems.count ? "Pyetja tjetër" : "Rezultati")
                          : "Tjetri", systemImage: "arrow.right")
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .background(accent, in: Capsule())
                        .foregroundStyle(ink)
                }
                Spacer()
            }
        }
    }

    @State private var recallChoice: Int?

    /// One quick question right after the lesson: recalling the rule makes it stick.
    private var recallQuestion: some View {
        let recall = lesson.scenario.recall
        return VStack(alignment: .leading, spacing: 6) {
            Text("PYETJE KUJTESE").font(.system(size: 9, weight: .black)).tracking(1.3).foregroundStyle(.white.opacity(0.6))
            Text(recall.question).font(.system(size: 12, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            ForEach(Array(recall.options.enumerated()), id: \.offset) { index, option in
                Button {
                    if recallChoice == nil {
                        recallChoice = index
                        UINotificationFeedbackGenerator().notificationOccurred(index == recall.correct ? .success : .error)
                    }
                } label: {
                    HStack {
                        Text(option).font(.system(size: 12, weight: .medium)).multilineTextAlignment(.leading)
                        Spacer()
                        if recallChoice != nil && index == recall.correct {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        } else if recallChoice == index {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.orange)
                        }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(Color.white.opacity(recallChoice == index ? 0.18 : 0.08), in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
        .onChange(of: lesson.restartToken) { _, _ in recallChoice = nil }
        .onChange(of: lesson.scenario) { _, _ in recallChoice = nil }
    }

    /// Controls for the step-by-step explanation shown in AR.
    private var arExplainPanel: some View {
        let step = lesson.explainStep ?? 0
        let count = lesson.explainStepCount
        let order = lesson.explainOrder
        let text: String = step == 0
            ? lesson.scenario.rule
            : (step - 1 < order.count ? order[step - 1].why : "")
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("SHPJEGIMI NË AR · HAPI \(step + 1) NGA \(count)")
                    .font(.system(size: 9, weight: .black))
                    .tracking(1.3)
                    .foregroundStyle(accent)
                Spacer()
                Button { lesson.endExplanation() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 30, height: 30)
                        .background(Color.white.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Mbyll shpjegimin")
            }
            Text(step == 0 ? "Shiko kartën mbi kryqëzim, pastaj shko hap pas hapi." : "Kartat mbi rrugë tregojnë pse kalon ky tani.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
            Text(text)
                .font(.system(size: 14, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                arSecondaryButton("Mbrapa", icon: "chevron.left") { lesson.previousExplanation() }
                    .disabled(step == 0)
                    .opacity(step == 0 ? 0.4 : 1)
                Button {
                    if step + 1 < count { lesson.nextExplanation() } else { lesson.endExplanation() }
                } label: {
                    Label(step + 1 < count ? "Para" : "Mbaro", systemImage: step + 1 < count ? "chevron.right" : "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .background(accent, in: Capsule())
                        .foregroundStyle(ink)
                }
                Spacer()
            }
        }
    }

    private var arExamSummary: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: lesson.examPassed ? "checkmark.seal.fill" : "xmark.seal.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(lesson.examPassed ? Color.green : Color.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(lesson.examPassed ? "Provimi u kalua" : "Provimi nuk u kalua")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                    Text("\(lesson.examScore) nga \(lesson.examMaxScore) pikë · kufiri 80%")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                }
                Spacer()
            }
            ForEach(lesson.examResults) { result in
                HStack {
                    Text(result.scenario.rawValue).font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text(result.mistakes == 0 ? "pa gabime" : "\(result.mistakes) gabime")
                        .font(.system(size: 11))
                        .foregroundStyle(result.mistakes == 0 ? Color.green : Color.orange)
                    HStack(spacing: 2) {
                        ForEach(1...3, id: \.self) { index in
                            Image(systemName: index <= result.stars ? "star.fill" : "star")
                                .font(.system(size: 10))
                                .foregroundStyle(index <= result.stars ? Color.yellow : Color.white.opacity(0.3))
                        }
                    }
                }
            }
            HStack(spacing: 10) {
                arSecondaryButton("Provo prapë", icon: "arrow.counterclockwise") { lesson.startExam() }
                Button { lesson.endExam() } label: {
                    Label("Mbyll provimin", systemImage: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .background(accent, in: Capsule())
                        .foregroundStyle(ink)
                }
                Spacer()
            }
        }
    }

    /// Right-hand tool rail: street level and hand gestures.
    private var arToolRail: some View {
        HStack {
            Spacer()
            VStack(spacing: 8) {
                railButton(icon: "figure.walk", active: lesson.streetLevel,
                           label: lesson.streetLevel ? "Dil nga kryqëzimi" : "Hyr në kryqëzim") {
                    lesson.toggleStreetLevel()
                }
                railButton(icon: "hand.raised.fill", active: lesson.handGestures,
                           label: lesson.handGestures ? "Fik gjestet me dorë" : "Ndiz gjestet me dorë") {
                    lesson.handGestures.toggle()
                }
            }
        }
        .padding(.horizontal, 18)
    }

    private func railButton(icon: String, active: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .frame(width: 44, height: 44)
                .foregroundStyle(active ? ink : .white)
                .background(active ? AnyShapeStyle(accent) : AnyShapeStyle(Material.ultraThinMaterial), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var handGestureHint: some View {
        HStack(spacing: 14) {
            Label("Pëllëmbë e hapur = tjetri", systemImage: "hand.raised.fill")
            Label("Gisht mbi makinë = zgjidh", systemImage: "hand.point.up.left.fill")
        }
        .font(.system(size: 10, weight: .semibold))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.ultraThinMaterial, in: Capsule())
    }

    private func arSecondaryButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.12), in: Capsule())
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }

    private var bottomNavigation: some View {
        HStack(spacing: 0) {
            navItem(.home, title: "Kryefaqja", icon: "square.grid.2x2.fill")
            navItem(.learn, title: "Mësimi", icon: "book.closed.fill")
            navItem(.progress, title: "Progresi", icon: "chart.bar.fill")
        }
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(ink.opacity(0.97))
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.08)).frame(height: 1) }
    }

    private func navItem(_ tab: AppTab, title: String, icon: String) -> some View {
        Button {
            selectedTab = tab
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                Text(title).font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(selectedTab == tab ? accent : .white.opacity(0.42))
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func pageTitle(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 29, weight: .bold, design: .rounded))
            Text(subtitle).font(.system(size: 13)).foregroundStyle(.white.opacity(0.58))
        }
        .padding(.top, 12)
    }

    private func sectionHeading(_ title: String, trailing: String) -> some View {
        HStack {
            Text(title).font(.system(size: 17, weight: .bold, design: .rounded))
            Spacer()
            Text(trailing).font(.system(size: 9, weight: .bold)).tracking(1).foregroundStyle(accent)
        }
    }

    private func statCard(value: String, label: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(accent)
            Text(value).font(.system(size: 21, weight: .bold, design: .rounded))
            Text(label).font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 17))
        .overlay(RoundedRectangle(cornerRadius: 17).stroke(.white.opacity(0.06), lineWidth: 1))
    }

    private func lessonCard(number: String, title: String, subtitle: String, tag: String, progress: CGFloat) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(accent.opacity(0.12))
                Text(number).font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(accent)
            }
            .frame(width: 48, height: 52)
            VStack(alignment: .leading, spacing: 5) {
                Text(tag).font(.system(size: 8, weight: .black)).tracking(1.2).foregroundStyle(accent)
                Text(title).font(.system(size: 14, weight: .bold))
                Text(subtitle).font(.system(size: 10)).foregroundStyle(.white.opacity(0.52))
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.09))
                        Capsule().fill(accent).frame(width: proxy.size.width * progress)
                    }
                }
                .frame(height: 3)
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(.white.opacity(0.35))
        }
        .padding(14)
        .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.06), lineWidth: 1))
    }

    private func summaryMetric(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(value).font(.system(size: 24, weight: .bold, design: .rounded)).foregroundStyle(accent)
            Text(label).font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.55))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private enum AppTab {
    case home
    case learn
    case progress
}
