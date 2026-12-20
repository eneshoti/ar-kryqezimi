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
                    openCard
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .animation(.easeOut(duration: 0.2), value: state.toast)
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
            VStack(alignment: .leading, spacing: 1) {
                Text("SIMULATORI").font(.system(size: 9, weight: .black)).tracking(1.4).foregroundStyle(accent)
                Text(state.roadName.isEmpty ? state.mapName : state.roadName)
                    .font(.system(size: 12, weight: .semibold)).lineLimit(1)
            }
            Spacer()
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
            Text(toast)
                .font(.system(size: 13, weight: .bold))
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(state.toastIsError ? Color.red.opacity(0.85) : accent.opacity(0.9), in: Capsule())
                .foregroundStyle(.white)
                .transition(.opacity)
        } else if let hint = state.hint, state.portalOpen {
            Label(hint, systemImage: "lightbulb.fill")
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Color.yellow.opacity(0.85), in: Capsule())
                .foregroundStyle(ink)
        }
    }

    private var openCard: some View {
        HStack(spacing: 16) {
            Image(systemName: "rotate.right").font(.system(size: 30)).foregroundStyle(accent)
            VStack(alignment: .leading, spacing: 6) {
                Text("Mbaje telefonin horizontalisht, para vetes, si xhamin e makinës.")
                    .font(.system(size: 14, weight: .bold))
                Text("Dritarja hapet rreth 1 m para teje; pas saj është qyteti. Fillon me marshe automatike: shtyp Gaz dhe drejto.")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.75))
            }
            Button {
                openRequest = UUID()
            } label: {
                Label("Hap dritaren", systemImage: "rectangle.and.arrow.up.right.and.arrow.down.left")
                    .font(.system(size: 14, weight: .bold))
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(accent, in: Capsule()).foregroundStyle(ink)
            }
            .disabled(engine == nil)
        }
        .padding(14)
        .frame(maxWidth: 640)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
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
