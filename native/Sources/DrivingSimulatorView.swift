// ======================================================================
// DrivingSimulatorView.swift
// Kabina e simulatorit (horizontal): timoni majtas, paneli dhe marshet në mes, pedalet djathtas,
// zgjedhja e detyrës, udhëzimi sipër, harta e vogël dhe karta e rezultatit me yje.
// SimARView lidh ARView me SimEngine dhe e thërret update() në çdo kornizë.
// ======================================================================

import SwiftUI
import RealityKit
import ARKit
import Combine

/// "Simulatori · Ulqin": hold the phone upright, a big window opens in the room and you drive through
/// the town from the driver's seat: wheel (or tilt), clutch, brake, gas, manual gears, indicators.
struct DrivingSimulatorView: View {
    let onClose: () -> Void

    @StateObject private var state = SimState()
    @State private var engine: SimEngine?
    @State private var openRequest = UUID()
    @State private var tiltMode = false
    @State private var showReport = false
    @State private var gas: CGFloat = 0
    @State private var brake: CGFloat = 0
    @State private var clutch = false
    @State private var laneAssist = true
    /// Best stars per mission id, e.g. "1:3,2:2".
    @AppStorage("arKryqezimi.simStars") private var starsStore = ""

    private let accent = Color(red: 0.23, green: 0.82, blue: 0.66)
    private let ink = Color(red: 0.04, green: 0.06, blue: 0.08)

    var body: some View {
        ZStack {
            if let engine {
                SimARView(engine: engine, openRequest: openRequest).ignoresSafeArea()
            } else {
                ink.ignoresSafeArea()
                ProgressView("Duke ndërtuar qytetin…").tint(.white)
            }

            VStack(spacing: 8) {
                topBar
                messages
                Spacer()
                if state.portalOpen {
                    controls
                } else {
                    missionPicker
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .animation(.easeOut(duration: 0.2), value: state.toast)

            if state.portalOpen, let engine {
                SimMiniMap(map: engine.map, state: state)
                    .frame(width: 150, height: 108)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.top, 54).padding(.trailing, 14)
                    .allowsHitTesting(false)
            }

            if let result = state.result {
                resultCard(result)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            AppDelegate.lock(.landscape, rotateTo: .landscapeRight)
            guard engine == nil else { return }
            let map = SimMap.loadBundled() ?? SimMap.fallback
            DispatchQueue.main.async {
                engine = SimEngine(map: map, state: state)
            }
        }
        .onDisappear {
            AppDelegate.lock(.portrait, rotateTo: .portrait)
        }
        .sheet(isPresented: $showReport) { report }
    }

    // MARK: - Top

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                engine?.closePortal()
                AppDelegate.lock(.portrait, rotateTo: .portrait)
                onClose()
            } label: {
                Image(systemName: "xmark").font(.system(size: 14, weight: .bold))
                    .frame(width: 38, height: 38).background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Mbyll simulatorin")
            if state.portalOpen, let mission = state.mission, !mission.isFree {
                Spacer(minLength: 4)
                instructionBanner
                Spacer(minLength: 4)
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text(state.mission.map { "DETYRA \($0.id) · \($0.title.uppercased())" } ?? "SIMULATORI")
                        .font(.system(size: 9, weight: .black)).tracking(1.4).foregroundStyle(accent)
                    Text(state.roadName.isEmpty ? state.mapName : state.roadName)
                        .font(.system(size: 12, weight: .semibold)).lineLimit(1)
                }
                Spacer()
            }
            Menu {
                Section("Marshet") {
                    ForEach(Transmission.allCases, id: \.self) { mode in
                        Button {
                            engine?.setTransmission(mode)
                        } label: {
                            Label(mode.rawValue, systemImage: state.transmission == mode ? "checkmark" : "gearshape")
                        }
                    }
                }
                if state.portalOpen {
                    Section("Detyra") {
                        Button { engine?.restart() } label: { Label("Fillo nga e para", systemImage: "arrow.counterclockwise") }
                        Button {
                            engine?.closePortal()
                        } label: { Label("Zgjidh detyrë tjetër", systemImage: "list.number") }
                    }
                }
                Section("Ndihmë") {
                    Toggle(isOn: Binding(get: { laneAssist }, set: { on in
                        laneAssist = on
                        engine?.inputs.laneAssist = on
                    })) {
                        Label("Ndihmë korsie", systemImage: "road.lanes")
                    }
                }
                Section("Drejtimi") {
                    Button {
                        tiltMode = false
                        engine?.inputs.tiltSteering = false
                    } label: { Label("Timon në ekran", systemImage: tiltMode ? "steeringwheel" : "checkmark") }
                    Button {
                        tiltMode = true
                        engine?.inputs.tiltSteering = true
                        engine?.recalibrateTilt()
                    } label: { Label("Anim i telefonit", systemImage: tiltMode ? "checkmark" : "iphone.gen3") }
                }
            } label: {
                Label(state.transmission.rawValue, systemImage: "slider.horizontal.3")
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12).frame(height: 38)
                    .background(.ultraThinMaterial, in: Capsule())
            }
            Text("\(state.score)")
                .font(.system(size: 16, weight: .black, design: .rounded))
                .frame(width: 50, height: 38).background(.ultraThinMaterial, in: Capsule())
                .accessibilityLabel("Pikët: \(state.score)")
            Button { showReport = true } label: {
                Image(systemName: "list.bullet.clipboard").font(.system(size: 14, weight: .bold))
                    .frame(width: 38, height: 38).background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Raporti")
        }
    }

    @ViewBuilder
    private var messages: some View {
        if let toast = state.toast {
            VStack(spacing: 2) {
                Text(toast).font(.system(size: 13, weight: .bold))
                if let detail = state.toastDetail {
                    Text(detail).font(.system(size: 11, weight: .medium)).opacity(0.92)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 460)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(state.toastIsError ? Color.red.opacity(0.85) : accent.opacity(0.9), in: RoundedRectangle(cornerRadius: 14))
            .foregroundStyle(.white)
            .transition(.opacity)
        } else if state.offRoute && state.portalOpen {
            HStack(spacing: 10) {
                Label("Dole nga rruga e detyrës: ndiq shigjetat e gjelbra", systemImage: "arrow.uturn.backward")
                    .font(.system(size: 12, weight: .bold))
                Button("Fillo nga e para") { engine?.restart() }
                    .font(.system(size: 12, weight: .black))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(.white, in: Capsule()).foregroundStyle(ink)
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Color.orange.opacity(0.9), in: Capsule())
            .foregroundStyle(ink)
        } else if let hint = state.hint, state.portalOpen {
            Label(hint, systemImage: "lightbulb.fill")
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Color.yellow.opacity(0.85), in: Capsule())
                .foregroundStyle(ink)
        }
    }

    // MARK: - Missions

    private func stars(for id: Int) -> Int {
        for part in starsStore.split(separator: ",") {
            let pair = part.split(separator: ":")
            if pair.count == 2, Int(pair[0]) == id { return Int(pair[1]) ?? 0 }
        }
        return 0
    }

    private func saveStars(_ value: Int, for id: Int) {
        guard value > stars(for: id) else { return }
        var pairs = starsStore.split(separator: ",").map(String.init).filter { !$0.hasPrefix("\(id):") }
        pairs.append("\(id):\(value)")
        starsStore = pairs.joined(separator: ",")
    }

    private func begin(_ mission: SimMission) {
        guard let engine else { return }
        engine.inputs.laneAssist = laneAssist
        engine.start(mission)
        if !state.portalOpen { openRequest = UUID() }
    }

    private var missionPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "rotate.right").font(.system(size: 18)).foregroundStyle(accent)
                Text("Mbaje telefonin horizontalisht para vetes. Zgjidh një detyrë: dritarja hapet dhe shigjetat e gjelbra të tregojnë rrugën.")
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(2)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(SimMission.all) { mission in
                        missionCard(mission)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: 760)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
    }

    private func missionCard(_ mission: SimMission) -> some View {
        let earned = stars(for: mission.id)
        return Button { begin(mission) } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(mission.isFree ? "∞" : "\(mission.id)")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .frame(width: 26, height: 26)
                        .background(accent, in: Circle()).foregroundStyle(ink)
                    Spacer()
                    if !mission.isFree {
                        HStack(spacing: 1) {
                            ForEach(0..<3, id: \.self) { i in
                                Image(systemName: i < earned ? "star.fill" : "star")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(i < earned ? Color.yellow : Color.white.opacity(0.4))
                            }
                        }
                    }
                }
                Text(mission.title).font(.system(size: 14, weight: .bold))
                Text(mission.lesson).font(.system(size: 10, weight: .semibold)).foregroundStyle(accent).lineLimit(1)
                Text(mission.goal).font(.system(size: 10)).foregroundStyle(.white.opacity(0.7))
                    .lineLimit(3).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text("≈ \(mission.minutes) min").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.5))
            }
            .padding(10)
            .frame(width: 160, height: 150, alignment: .topLeading)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(accent.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(engine == nil)
        .accessibilityLabel("Detyra \(mission.id): \(mission.title)")
    }

    private var instructionBanner: some View {
        VStack(spacing: 4) {
            HStack(spacing: 10) {
                Image(systemName: state.instructionIcon)
                    .font(.system(size: 18, weight: .bold))
                    .frame(width: 34, height: 34)
                    .background(accent, in: RoundedRectangle(cornerRadius: 9))
                    .foregroundStyle(ink)
                VStack(alignment: .leading, spacing: 0) {
                    if state.instructionDistance > 5 {
                        Text("Pas \(state.instructionDistance) m").font(.system(size: 10, weight: .black)).foregroundStyle(accent)
                    }
                    Text(state.instruction).font(.system(size: 13, weight: .bold)).lineLimit(2)
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.15))
                    Capsule().fill(accent).frame(width: geo.size.width * CGFloat(min(1, max(0, state.progress))))
                }
            }
            .frame(height: 4)
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .frame(maxWidth: 380)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
        .animation(.easeOut(duration: 0.25), value: state.instruction)
    }

    private func resultCard(_ result: SimResult) -> some View {
        let mission = SimMission.all.first { $0.id == result.mission }
        let next = SimMission.all.first { $0.id == result.mission + 1 }
        return VStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    Image(systemName: i < result.stars ? "star.fill" : "star")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(i < result.stars ? Color.yellow : Color.white.opacity(0.35))
                }
            }
            Text(result.stars == 3 ? "Pa asnjë gabim!" : (result.stars == 2 ? "Detyra u krye" : "Detyra u krye, por me gabime"))
                .font(.system(size: 18, weight: .black))
            Text("\(mission?.title ?? "") · \(result.score) nga 100 pikë").font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
            if !state.violations.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(state.violations.prefix(3)) { v in
                        VStack(alignment: .leading, spacing: 1) {
                            Text("• \(v.title)").font(.system(size: 12, weight: .bold))
                                .foregroundStyle(v.critical ? Color.red : Color.orange)
                            if !v.why.isEmpty {
                                Text(v.why).font(.system(size: 11)).foregroundStyle(.white.opacity(0.8))
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            }
            HStack(spacing: 10) {
                Button {
                    engine?.closePortal()
                } label: {
                    Label("Detyrat", systemImage: "list.number").padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Color.white.opacity(0.12), in: Capsule())
                }
                Button { engine?.restart() } label: {
                    Label("Provo përsëri", systemImage: "arrow.counterclockwise").padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Color.white.opacity(0.12), in: Capsule())
                }
                if let next, result.stars >= 2 {
                    Button { begin(next) } label: {
                        Label("Detyra tjetër", systemImage: "arrow.right").padding(.horizontal, 14).padding(.vertical, 10)
                            .background(accent, in: Capsule()).foregroundStyle(ink)
                    }
                }
            }
            .font(.system(size: 13, weight: .bold))
            .buttonStyle(.plain)
        }
        .padding(18)
        .frame(maxWidth: 460)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
        .onAppear { saveStars(result.stars, for: result.mission) }
    }

    // MARK: - Driving controls (landscape: wheel left, dashboard centre, pedals right)

    private var controls: some View {
        HStack(alignment: .bottom, spacing: 12) {
            steering
            Spacer(minLength: 8)
            VStack(spacing: 8) {
                dashboard
                HStack(spacing: 8) {
                    indicatorButton(left: true)
                    gearSelector
                    indicatorButton(left: false)
                }
            }
            .padding(10)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
            Spacer(minLength: 8)
            pedals
        }
    }

    private var dashboard: some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text("\(state.kmh)").font(.system(size: 30, weight: .black, design: .rounded))
                Text("km/h").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.6))
            }
            .frame(width: 62)
            VStack(alignment: .leading, spacing: 4) {
                Text(state.engineOn ? "RPM \(Int(state.rpm))" : "Motori i fikur")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(state.engineOn ? .white : .orange)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12))
                        Capsule().fill(state.rpm > 5000 ? Color.red : accent)
                            .frame(width: geo.size.width * CGFloat(min(state.rpm / 6500, 1)))
                    }
                }
                .frame(width: 110, height: 8)
            }
            ZStack {
                Circle().fill(.white)
                Circle().stroke(Color.red, lineWidth: 5)
                Text("\(state.limit)").font(.system(size: 14, weight: .black)).foregroundStyle(.black)
            }
            .frame(width: 40, height: 40)
            .accessibilityLabel("Kufiri \(state.limit) km/h")
            if !state.engineOn {
                Button { engine?.inputs.startEngine = true } label: {
                    Label("Ndiz", systemImage: "key.fill").font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 10).padding(.vertical, 8)
                        .background(Color.orange, in: Capsule()).foregroundStyle(ink)
                }
            }
        }
    }

    private func gearLabel(_ gear: Int) -> String {
        if state.transmission == .automatic { return gear == -1 ? "R" : (gear == 0 ? "N" : "D") }
        return gear == -1 ? "R" : (gear == 0 ? "N" : "\(gear)")
    }

    @ViewBuilder
    private var gearSelector: some View {
        if state.transmission == .automatic {
            HStack(spacing: 4) {
                ForEach([-1, 0, 1], id: \.self) { gear in gearButton(gear, width: 44) }
            }
            if state.gear == 1 {
                Text("\(state.actualGear)").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.6))
            }
        } else {
            // H pattern: 1 3 5 on top, N in the middle, 2 4 R below.
            VStack(spacing: 3) {
                HStack(spacing: 3) { gearButton(1); gearButton(3); gearButton(5) }
                HStack(spacing: 3) { gearButton(0, width: 96) }
                HStack(spacing: 3) { gearButton(2); gearButton(4); gearButton(-1) }
            }
        }
    }

    private func gearButton(_ gear: Int, width: CGFloat = 30) -> some View {
        Button { engine?.inputs.requestedGear = gear } label: {
            Text(gearLabel(gear))
                .font(.system(size: 13, weight: .black, design: .rounded))
                .frame(width: width, height: 28)
                .background(state.gear == gear ? accent : Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                .foregroundStyle(state.gear == gear ? ink : .white)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Marshi \(gearLabel(gear))")
    }

    @ViewBuilder
    private var steering: some View {
        if tiltMode {
            VStack(spacing: 6) {
                Image(systemName: "iphone.gen3.radiowaves.left.and.right").font(.system(size: 30))
                Text("Anim: rrotullo telefonin si timon").font(.system(size: 10, weight: .bold)).multilineTextAlignment(.center)
                Button("Qendro") { engine?.recalibrateTilt() }
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Color.white.opacity(0.15), in: Capsule())
            }
            .frame(width: 140, height: 140)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
        } else {
            let angle = Double(state.steer / SimCar.maxSteer) * 120
            Image(systemName: "steeringwheel")
                .resizable().scaledToFit()
                .frame(width: 130, height: 130)
                .rotationEffect(.degrees(angle))
                .padding(8)
                .background(.ultraThinMaterial, in: Circle())
                .contentShape(Circle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            engine?.inputs.wheel = Float(max(-1, min(1, value.translation.width / 80)))
                        }
                        .onEnded { _ in engine?.inputs.wheel = 0 }   // self-centring
                )
                .accessibilityLabel("Timoni: tërhiq majtas ose djathtas")
        }
    }

    private var pedals: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if state.transmission == .manual {
                pedal("Friksion", color: .gray, value: clutch ? 1 : 0, height: 100) { pressure in
                    clutch = pressure > 0
                    engine?.inputs.clutch = clutch
                }
            }
            pedal("Frena", color: .red, value: brake, height: 110) { pressure in
                brake = pressure
                engine?.inputs.brake = Float(pressure)
            }
            pedal("Gaz", color: accent, value: gas, height: 140) { pressure in
                gas = pressure
                engine?.inputs.throttle = Float(pressure)
            }
        }
    }

    /// Press to push the pedal; slide up for more, release to let go.
    private func pedal(_ title: String, color: Color, value: CGFloat, height: CGFloat,
                       onPressure: @escaping (CGFloat) -> Void) -> some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 14).fill(.ultraThinMaterial)
            RoundedRectangle(cornerRadius: 14).fill(color.opacity(0.85))
                .frame(height: height * max(value, 0.001))
            Text(title).font(.system(size: 11, weight: .black)).padding(.bottom, 8)
        }
        .frame(width: 62, height: height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    let fromTop = drag.location.y / height
                    onPressure(max(0.35, min(1, 1.2 - fromTop)))
                }
                .onEnded { _ in onPressure(0) }
        )
        .accessibilityLabel(title)
    }

    private func indicatorButton(left: Bool) -> some View {
        let on = left ? state.leftIndicator : state.rightIndicator
        return Button {
            guard let inputs = engine?.inputs else { return }
            if left {
                inputs.leftIndicator.toggle()
                inputs.rightIndicator = false
            } else {
                inputs.rightIndicator.toggle()
                inputs.leftIndicator = false
            }
        } label: {
            Image(systemName: left ? "arrowtriangle.left.fill" : "arrowtriangle.right.fill")
                .font(.system(size: 16, weight: .bold))
                .frame(width: 46, height: 40)
                .background(on ? Color.green : Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
        }
        .accessibilityLabel(left ? "Sinjali majtas" : "Sinjali djathtas")
    }

    private var report: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Image(systemName: state.passed ? "checkmark.seal.fill" : "xmark.seal.fill")
                            .foregroundStyle(state.passed ? Color.green : Color.orange)
                            .font(.system(size: 30))
                        VStack(alignment: .leading) {
                            Text(state.passed ? "Ngasja u kalua" : "Ngasja nuk u kalua").font(.headline)
                            Text("\(state.score) nga 100 pikë · kufiri 80, pa gabime kritike").font(.caption)
                        }
                    }
                }
                Section("Gabimet") {
                    if state.violations.isEmpty {
                        Text("Asnjë gabim deri tani.")
                    }
                    ForEach(state.violations) { v in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(v.title).font(.subheadline.weight(.semibold))
                                Text(String(format: "%02d:%02d", Int(v.time) / 60, Int(v.time) % 60)).font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("−\(v.penalty)").foregroundStyle(v.critical ? Color.red : Color.orange).bold()
                        }
                    }
                }
            }
            .navigationTitle("Raporti")
            .toolbar { Button("Mbyll") { showReport = false } }
        }
        .preferredColorScheme(.dark)
    }
}

/// ARView that hosts the simulator window and drives the engine every frame.
struct SimARView: UIViewRepresentable {
    let engine: SimEngine
    let openRequest: UUID

    func makeCoordinator() -> Coordinator { Coordinator(engine: engine) }

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero)
        view.automaticallyConfigureSession = false
        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = []
        view.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
        context.coordinator.arView = view
        context.coordinator.lastOpen = openRequest
        context.coordinator.subscription = view.scene.subscribe(to: SceneEvents.Update.self) { [weak coordinator = context.coordinator] event in
            coordinator?.tick(Float(event.deltaTime))
        }
        return view
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        if context.coordinator.lastOpen != openRequest {
            context.coordinator.lastOpen = openRequest
            engine.openPortal(in: uiView)
        }
    }

    static func dismantleUIView(_ uiView: ARView, coordinator: Coordinator) {
        coordinator.subscription?.cancel()
        uiView.session.pause()
    }

    final class Coordinator {
        let engine: SimEngine
        weak var arView: ARView?
        var subscription: Cancellable?
        var lastOpen = UUID()

        init(engine: SimEngine) { self.engine = engine }

        func tick(_ dt: Float) {
            guard let arView else { return }
            let m = arView.cameraTransform.matrix
            let right = m.columns.0, up = m.columns.1
            let roll = atan2(-right.y, up.y)   // phone turned clockwise = positive = steer right
            engine.update(dt: dt, cameraRoll: roll)
        }
    }
}

/// Small heading-up map: roads, sea, the mission route and the car in the middle.
struct SimMiniMap: View {
    let map: SimMap
    @ObservedObject var state: SimState

    private let accent = Color(red: 0.23, green: 0.82, blue: 0.66)

    var body: some View {
        Canvas { context, size in
            var world = context
            world.translateBy(x: size.width / 2, y: size.height * 0.62)
            world.rotate(by: .radians(-state.carHeading))
            world.scaleBy(x: 0.38, y: 0.38)
            world.translateBy(x: -state.carX, y: -state.carZ)

            for ring in map.sea where ring.count > 2 {
                var path = Path()
                path.move(to: CGPoint(x: Double(ring[0][0]), y: Double(ring[0][1])))
                for p in ring.dropFirst() { path.addLine(to: CGPoint(x: Double(p[0]), y: Double(p[1]))) }
                path.closeSubpath()
                world.fill(path, with: .color(Color(red: 0.10, green: 0.36, blue: 0.55)))
            }
            for road in map.roads where road.pts.count > 1 {
                var path = Path()
                path.move(to: CGPoint(x: Double(road.pts[0][0]), y: Double(road.pts[0][1])))
                for p in road.pts.dropFirst() { path.addLine(to: CGPoint(x: Double(p[0]), y: Double(p[1]))) }
                world.stroke(path, with: .color(.white.opacity(0.55)), style: StrokeStyle(lineWidth: CGFloat(road.width) * 1.6, lineCap: .round, lineJoin: .round))
            }
            if let route = state.mission?.route, route.count > 1 {
                var path = Path()
                path.move(to: CGPoint(x: Double(route[0].x), y: Double(route[0].y)))
                for p in route.dropFirst() { path.addLine(to: CGPoint(x: Double(p.x), y: Double(p.y))) }
                world.stroke(path, with: .color(accent), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                if let end = route.last {
                    let flag = CGRect(x: Double(end.x) - 9, y: Double(end.y) - 9, width: 18, height: 18)
                    world.fill(Path(ellipseIn: flag), with: .color(.white))
                }
            }

            // The car: a triangle pointing up, at the centre.
            let c = CGPoint(x: size.width / 2, y: size.height * 0.62)
            var car = Path()
            car.move(to: CGPoint(x: c.x, y: c.y - 8))
            car.addLine(to: CGPoint(x: c.x + 6, y: c.y + 6))
            car.addLine(to: CGPoint(x: c.x - 6, y: c.y + 6))
            car.closeSubpath()
            context.fill(car, with: .color(.yellow))
        }
        .background(Color.black.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.25), lineWidth: 1))
        .accessibilityHidden(true)
    }
}
