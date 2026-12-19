import SwiftUI

struct ContentView: View {
    @State private var selectedTab: AppTab = .home
    @State private var isARActive = false
    @State private var isDepthDiagnosticActive = false
    @State private var depthDiagnosticStatus = "Duke përgatitur Metal dhe LiDAR…"
    @State private var status = "Lëviz telefonin ngadalë për të skanuar sipërfaqen."
    @State private var isPlaced = false
    @State private var selectedARScenario: ARScenario = .priority
    @State private var selectedARAnswer: Int?
    @State private var hasSubmittedARAnswer = false
    @State private var resetID = UUID()
    @State private var selectedAnswer: Int?
    @State private var hasAnswered = false
    @AppStorage("arKryqezimi.homeXP") private var score = 0
    @AppStorage("arKryqezimi.completedScenarioIDs") private var completedIDs = ""
    @AppStorage("arKryqezimi.totalCorrectAnswers") private var totalCorrectAnswers = 0

    private let ink = Color(red: 0.055, green: 0.09, blue: 0.15)
    private let accent = Color(red: 0.23, green: 0.82, blue: 0.66)

    var body: some View {
        ZStack {
            ink.ignoresSafeArea()
            if isDepthDiagnosticActive {
                depthDiagnosticExperience
            } else if isARActive {
                arExperience
            } else {
                mainExperience
            }
        }
        .preferredColorScheme(.dark)
    }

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

            HStack(spacing: 10) {
                statCard(value: "05", label: "Skenarë", icon: "signpost.right.fill")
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
                        Text("5 skenarë interaktivë · progres i ruajtur")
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
                summaryMetric("\(completedScenarioCount)/5", "Skenarë të provuar")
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

    private var arExperience: some View {
        ZStack(alignment: .top) {
            ARExperienceView(resetID: resetID, status: $status, isPlaced: $isPlaced, selectedScenario: $selectedARScenario)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                HStack {
                    Button {
                        isARActive = false
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 15, weight: .bold))
                            .frame(width: 42, height: 42)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    Spacer()
                    VStack(spacing: 3) {
                        Text("LABORATORI AR")
                            .font(.system(size: 11, weight: .black))
                            .tracking(1.4)
                        Text("REALITYKIT · LIDAR")
                            .font(.system(size: 8, weight: .bold))
                            .tracking(1.2)
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer()
                    Circle()
                        .fill(isPlaced ? Color.green : Color.orange)
                        .frame(width: 9, height: 9)
                        .padding(16)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)

                HStack(spacing: 10) {
                    Image(systemName: isPlaced ? "checkmark.circle.fill" : "viewfinder")
                        .foregroundStyle(isPlaced ? .green : accent)
                    Text(status)
                        .font(.system(size: 12, weight: .medium))
                        .lineSpacing(3)
                    Spacer(minLength: 0)
                }
                .padding(15)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                .padding(.horizontal, 18)
                Spacer()
                VStack(alignment: .leading, spacing: 8) {
                    Text("ZGJIDH SKENARIN AR")
                        .font(.system(size: 9, weight: .black))
                        .tracking(1.3)
                        .foregroundStyle(accent)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(ARScenario.allCases) { scenario in
                                Button {
                                    selectedARScenario = scenario
                                    status = scenario.subtitle
                                    selectedARAnswer = nil
                                    hasSubmittedARAnswer = false
                                } label: {
                                    Text(scenario.rawValue)
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(selectedARScenario == scenario ? ink : .white)
                                        .padding(.horizontal, 13)
                                        .padding(.vertical, 10)
                                        .background(selectedARScenario == scenario ? accent : Color.white.opacity(0.12), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 18)
                VStack(alignment: .leading, spacing: 8) {
                    Text(selectedARScenario.question)
                        .font(.system(size: 12, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(selectedARScenario.answers.indices, id: \.self) { index in
                        let answer = selectedARScenario.answers[index]
                        Button {
                            guard !hasSubmittedARAnswer else { return }
                            selectedARAnswer = index
                            hasSubmittedARAnswer = true
                            if index == selectedARScenario.correctIndex,
                               let scenarioIndex = ARScenario.allCases.firstIndex(of: selectedARScenario) {
                                let completed = Set(completedIDs.split(separator: ",").compactMap { Int($0) })
                                if !completed.contains(scenarioIndex) {
                                    score += 10
                                    totalCorrectAnswers += 1
                                    completedIDs = (completed.union([scenarioIndex]).sorted().map(String.init)).joined(separator: ",")
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Text(["A", "B", "C"][index])
                                    .font(.system(size: 10, weight: .black))
                                    .frame(width: 22, height: 22)
                                    .background(Color.white.opacity(0.12), in: Circle())
                                Text(answer)
                                    .font(.system(size: 10, weight: .medium))
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                if hasSubmittedARAnswer && selectedARAnswer == index {
                                    Image(systemName: index == selectedARScenario.correctIndex ? "checkmark.circle.fill" : "xmark.circle.fill")
                                        .foregroundStyle(index == selectedARScenario.correctIndex ? .green : .red)
                                }
                            }
                            .padding(9)
                            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 11))
                        }
                        .buttonStyle(.plain)
                        .disabled(hasSubmittedARAnswer || !isPlaced)
                    }
                    if hasSubmittedARAnswer {
                        Text(selectedARAnswer == selectedARScenario.correctIndex ? "Saktë. " + selectedARScenario.explanation : "Jo saktë. Përgjigjja e saktë: " + selectedARScenario.answers[selectedARScenario.correctIndex] + ". " + selectedARScenario.explanation)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(selectedARAnswer == selectedARScenario.correctIndex ? .green : .orange)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Provo përsëri") {
                            selectedARAnswer = nil
                            hasSubmittedARAnswer = false
                        }
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(accent)
                    } else if !isPlaced {
                        Text("Vendose fillimisht kryqëzimin në një sipërfaqe.")
                            .font(.system(size: 9))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
                .padding(12)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 18)
                HStack(spacing: 12) {
                    Label(isPlaced ? "Kryqëzimi gati" : "Skanimi aktiv", systemImage: "sensor")
                        .font(.system(size: 11, weight: .semibold))
                    Spacer()
                    Button {
                        resetID = UUID()
                        isPlaced = false
                        status = "Skanimi u rifillua. Drejtoje kamerën te një sipërfaqe e sheshtë."
                    } label: {
                        Label("Rivendos", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 10)
                            .background(accent, in: Capsule())
                            .foregroundStyle(ink)
                    }
                }
                .padding(15)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                .padding(.horizontal, 18)
                .padding(.bottom, 12)
            }
        }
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
