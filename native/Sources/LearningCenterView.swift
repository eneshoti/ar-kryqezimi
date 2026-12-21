// ======================================================================
// LearningCenterView.swift
// Qendra e mësimit (pa AR): rregullat me tekst dhe pyetje me alternativa, me shpjegim pas përgjigjes.
// ======================================================================

import SwiftUI

private struct TrafficScenario: Identifiable {
    let id: Int
    let title: String
    let subtitle: String
    let symbol: String
    let article: String
    let question: String
    let answers: [String]
    let correct: Int
    let explanation: String
}

private enum TrafficScenarioCatalog {
    static let all: [TrafficScenario] = [
        TrafficScenario(
            id: 1, title: "Kryqëzim pa sinjalizim", subtitle: "Përparësia nga e djathta", symbol: "arrow.turn.up.right",
            article: "Neni 40", question: "Në një kryqëzim të barabartë, pa shenja dhe pa semafor, një automjet afrohet nga e djathta. Si vepron?",
            answers: ["I jap përparësi automjetit nga e djathta", "Kaloj sepse jam në rrugë më të gjerë", "Kaloj nëse jam më i shpejtë"],
            correct: 0, explanation: "Në kryqëzim ku përparësia nuk është rregulluar ndryshe, zbatohet rregulli i përparësisë nga e djathta. Ul shpejtësinë dhe kontrollo të gjitha drejtimet."
        ),
        TrafficScenario(
            id: 2, title: "Kthimi majtas", subtitle: "Përballë vjen automjet drejt", symbol: "arrow.turn.up.left",
            article: "Neni 40", question: "Ti dëshiron të kthesh majtas. Nga drejtimi i kundërt vjen një automjet që vazhdon drejt. Kujt i takon përparësia?",
            answers: ["Mua, sepse po kthehem majtas", "Automjetit që vjen përballë dhe vazhdon drejt", "Automjetit që lëviz më shpejt"],
            correct: 1, explanation: "Drejtuesi që kthehet majtas duhet t'i japë përparësi automjetit që vjen nga drejtimi i kundërt dhe vazhdon drejt ose kthehet djathtas."
        ),
        TrafficScenario(
            id: 3, title: "Rruga kryesore dhe STOP", subtitle: "Hyrja nga rruga dytësore", symbol: "stop.circle.fill",
            article: "Neni 40", question: "Po hyn në rrugën me përparësi nga një rrugë dytësore e shënuar me STOP. Çfarë duhet të bësh?",
            answers: ["Të ndalem dhe t'u jap përparësi mjeteve në rrugën me përparësi", "Të kaloj nëse nuk shoh polici", "Të jap përparësi vetëm mjeteve nga e majta"],
            correct: 0, explanation: "Automjeti që hyn në rrugë me përparësi duhet t'u japë përparësi mjeteve që lëvizin në atë rrugë. Shenja STOP kërkon ndalim dhe kontroll para vazhdimit."
        ),
        TrafficScenario(
            id: 4, title: "Vendkalimi i këmbësorëve", subtitle: "Këmbësori në vendkalim", symbol: "figure.walk",
            article: "Neni 97", question: "Po kthehesh në një rrugë anësore dhe një këmbësor është në vendkalim. Si vepron?",
            answers: ["Vazhdoj nëse semafori për mua është i gjelbër", "I jap përparësi këmbësorit dhe ndalem nëse duhet", "I bie borisë që të presë"],
            correct: 1, explanation: "Kur kthehet në rrugë anësore, drejtuesi duhet t'i japë përparësi këmbësorit që ndodhet në vendkalim, hyn në të ose shfaq qëllimin për të hyrë."
        ),
        TrafficScenario(
            id: 5, title: "Semafori", subtitle: "Drita e kuqe, e gjelbër dhe shigjeta", symbol: "trafficlight",
            article: "Neni 143", question: "Semafori tregon dritë të kuqe. Çfarë do të thotë?",
            answers: ["Kaloj nëse kryqëzimi duket i lirë", "Ndaloj; sinjali i kuq ndalon kalimin", "Kaloj vetëm nëse kthehem djathtas"],
            correct: 1, explanation: "Drita e kuqe ndalon kalimin. Shigjeta e gjelbër plotësuese lejon lëvizjen vetëm në drejtimin e treguar, pa penguar trafikun dhe duke respektuar këmbësorët."
        )
    ]
}

struct LearningCenterView: View {
    @AppStorage("arKryqezimi.completedScenarioIDs") private var completedIDs = ""
    @AppStorage("arKryqezimi.totalCorrectAnswers") private var totalCorrectAnswers = 0
    @AppStorage("arKryqezimi.homeXP") private var totalXP = 0
    @AppStorage("arKryqezimi.xpAwardedScenarioIDs") private var xpAwardedIDs = ""
    @State private var selectedScenario: TrafficScenario?
    @State private var selectedAnswer: Int?
    @State private var answered = false

    private let background = Color(red: 0.055, green: 0.09, blue: 0.15)
    private let accent = Color(red: 0.23, green: 0.82, blue: 0.66)

    private var completedSet: Set<Int> {
        Set(completedIDs.split(separator: ",").compactMap { Int($0) })
    }

    private var xpAwardedSet: Set<Int> {
        Set(xpAwardedIDs.split(separator: ",").compactMap { Int($0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 7) {
                Text("QENDRA E MËSIMIT")
                    .font(.system(size: 10, weight: .black)).tracking(2).foregroundStyle(accent)
                Text("Pesë situata. Vendime të sakta.")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                Text("Mëso rregullin, zgjidh situatën dhe kupto pse përgjigjja është e saktë.")
                    .font(.system(size: 13)).foregroundStyle(.white.opacity(0.58))
            }
            HStack(spacing: 10) {
                metric(value: "\(completedSet.count)/5", label: "Të përfunduara", icon: "checkmark.seal")
                metric(value: "\(totalCorrectAnswers)", label: "Përgjigje të sakta", icon: "target")
            }
            .padding(14).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 17))

            ForEach(TrafficScenarioCatalog.all) { scenario in
                Button {
                    selectedScenario = scenario
                    selectedAnswer = nil
                    answered = false
                } label: {
                    HStack(spacing: 13) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 13).fill(accent.opacity(0.13))
                            Image(systemName: scenario.symbol)
                                .font(.system(size: 19, weight: .semibold)).foregroundStyle(accent)
                        }.frame(width: 46, height: 46)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(String(format: "%02d · %@", scenario.id, scenario.title.uppercased()))
                                .font(.system(size: 9, weight: .black)).tracking(0.7).foregroundStyle(accent)
                            Text(scenario.subtitle).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.68))
                        }
                        Spacer()
                        Image(systemName: completedSet.contains(scenario.id) ? "checkmark.circle.fill" : "chevron.right")
                            .foregroundStyle(completedSet.contains(scenario.id) ? accent : .white.opacity(0.35))
                    }
                    .padding(13).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.06), lineWidth: 1))
                }.buttonStyle(.plain)
            }
            Text("Bazuar në Ligjin për sigurinë e komunikacionit rrugor të Malit të Zi. Materiali edukativ; nuk zëvendëson tekstin zyrtar dhe udhëzimet e autoshkollës.")
                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.42)).lineSpacing(3)
                .padding(.top, 4)
        }
        .sheet(item: $selectedScenario) { scenario in
            scenarioDetail(scenario)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .preferredColorScheme(.dark)
        }
    }

    private func metric(value: String, label: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: icon).foregroundStyle(accent)
            Text(value).font(.system(size: 22, weight: .bold, design: .rounded))
            Text(label).font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func scenarioDetail(_ scenario: TrafficScenario) -> some View {
        ZStack {
            background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("SKENARIU \(String(format: "%02d", scenario.id))")
                        .font(.system(size: 10, weight: .black)).tracking(2).foregroundStyle(accent)
                    Text(scenario.title).font(.system(size: 29, weight: .bold, design: .rounded))
                    Text(scenario.question).font(.system(size: 17, weight: .semibold)).lineSpacing(4)
                    VStack(spacing: 10) {
                        ForEach(scenario.answers.indices, id: \.self) { index in
                            Button {
                                guard !answered else { return }
                                selectedAnswer = index
                                answered = true
                                if index == scenario.correct {
                                    totalCorrectAnswers += 1
                                    if !xpAwardedSet.contains(scenario.id) {
                                        totalXP += 10
                                        var awarded = xpAwardedSet
                                        awarded.insert(scenario.id)
                                        xpAwardedIDs = awarded.sorted().map(String.init).joined(separator: ",")
                                    }
                                }
                                var ids = completedSet
                                ids.insert(scenario.id)
                                completedIDs = ids.sorted().map(String.init).joined(separator: ",")
                            } label: {
                                HStack(alignment: .center, spacing: 12) {
                                    Text(["A", "B", "C"][index])
                                        .font(.system(size: 12, weight: .black))
                                        .foregroundStyle(accent)
                                        .frame(width: 28, height: 28)
                                        .background(accent.opacity(0.13), in: Circle())
                                    Text(scenario.answers[index])
                                        .font(.system(size: 13, weight: .medium))
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                    if answered && index == scenario.correct {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(accent)
                                    } else if answered && index == selectedAnswer {
                                        Image(systemName: "xmark.circle.fill").foregroundStyle(.orange)
                                    }
                                }
                                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                                .background(.white.opacity(selectedAnswer == index ? 0.12 : 0.055), in: RoundedRectangle(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(selectedAnswer == index ? accent.opacity(0.55) : .white.opacity(0.07), lineWidth: 1))
                            }.buttonStyle(.plain).disabled(answered)
                        }
                    }
                    if answered {
                        VStack(alignment: .leading, spacing: 9) {
                            Label(selectedAnswer == scenario.correct ? "Përgjigje e saktë" : "Përgjigjja e saktë është alternativa \(["A", "B", "C"][scenario.correct])", systemImage: selectedAnswer == scenario.correct ? "checkmark.seal.fill" : "info.circle.fill")
                                .font(.system(size: 14, weight: .bold)).foregroundStyle(selectedAnswer == scenario.correct ? accent : .orange)
                            Text(scenario.explanation).font(.system(size: 13)).lineSpacing(4)
                            Text("Baza ligjore: \(scenario.article)").font(.system(size: 11, weight: .bold)).foregroundStyle(accent)
                        }.padding(15).frame(maxWidth: .infinity, alignment: .leading)
                            .background(accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 16))
                        Button("Provo përsëri") { selectedAnswer = nil; answered = false }
                            .font(.system(size: 13, weight: .bold)).foregroundStyle(accent)
                    } else {
                        Text("Zgjidh përgjigjen që mendon se është e saktë.")
                            .font(.system(size: 12)).foregroundStyle(.white.opacity(0.48))
                    }
                }.padding(22)
            }
        }
    }
}
