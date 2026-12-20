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
    @State private var wheelDrag: CGFloat = 0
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
                ProgressView("Duke ndërtuar Ulqinin…").tint(.white)
            }

            VStack(spacing: 10) {
                topBar
                if let toast = state.toast {
                    Text(toast)
                        .font(.system(size: 13, weight: .bold))
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(state.toastIsError ? Color.red.opacity(0.85) : accent.opacity(0.9), in: Capsule())
                        .foregroundStyle(.white)
                        .transition(.opacity)
                }
                Spacer()
                if !state.portalOpen {
                    openCard
                } else {
                    cockpit
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
            .animation(.easeOut(duration: 0.2), value: state.toast)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            guard engine == nil else { return }
            let map = SimMap.loadBundled() ?? SimMap.fallback
            DispatchQueue.main.async {
                engine = SimEngine(map: map, state: state)
            }
        }
        .sheet(isPresented: $showReport) { report }
    }

    // MARK: - Pieces

    private var topBar: some View {
        HStack {
            Button {
                engine?.closePortal()
                onClose()
            } label: {
                Image(systemName: "xmark").font(.system(size: 14, weight: .bold))
                    .frame(width: 40, height: 40).background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Mbyll simulatorin")
            VStack(alignment: .leading, spacing: 1) {
                Text("SIMULATORI · ULQIN").font(.system(size: 9, weight: .black)).tracking(1.4).foregroundStyle(accent)
                Text(state.roadName.isEmpty ? state.mapName : state.roadName).font(.system(size: 12, weight: .semibold)).lineLimit(1)
            }
            Spacer()
            Text("\(state.score)").font(.system(size: 16, weight: .black, design: .rounded))
                .frame(width: 48, height: 40).background(.ultraThinMaterial, in: Capsule())
                .accessibilityLabel("Pikët: \(state.score)")
            Button { showReport = true } label: {
                Image(systemName: "list.bullet.clipboard").font(.system(size: 14, weight: .bold))
                    .frame(width: 40, height: 40).background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Raporti i provimit")
        }
    }

    private var openCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Mbaje telefonin drejt para vetes, në lartësinë e syve.")
                .font(.system(size: 15, weight: .bold))
            Text("Dritarja hapet rreth 1 m para teje dhe pas saj është qyteti. Lëviz telefonin pak dhe shiko si ndryshon pamja, si nga xhami i makinës.")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.75))
            Button {
                openRequest = UUID()
            } label: {
                Label("Hap dritaren", systemImage: "rectangle.portrait.and.arrow.forward")
                    .font(.system(size: 14, weight: .bold))
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(accent, in: Capsule()).foregroundStyle(ink)
            }
            .disabled(engine == nil)
            Text("Harta: © OpenStreetMap contributors (ODbL)")
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.5))
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
    }

    private var cockpit: some View {
        VStack(spacing: 10) {
            gauges
            HStack(alignment: .bottom, spacing: 10) {
                steeringWheel
                gearbox
                pedals
            }
            HStack(spacing: 8) {
                indicatorButton(left: true)
                Button {
                    engine?.inputs.startEngine = true
                } label: {
                    Label(state.engineOn ? "Ndezur" : "Ndiz", systemImage: "key.fill")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 10).padding(.vertical, 9)
                        .background(state.engineOn ? accent.opacity(0.85) : Color.orange.opacity(0.85), in: Capsule())
                        .foregroundStyle(ink)
                }
                Button {
                    tiltMode.toggle()
                    engine?.inputs.tiltSteering = tiltMode
                    engine?.inputs.wheel = 0
                } label: {
                    Label(tiltMode ? "Anim" : "Timon", systemImage: tiltMode ? "iphone.gen3.radiowaves.left.and.right" : "steeringwheel")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 10).padding(.vertical, 9)
                        .background(Color.white.opacity(0.14), in: Capsule())
                }
                indicatorButton(left: false)
            }
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
    }

    private var gauges: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(state.kmh)").font(.system(size: 34, weight: .black, design: .rounded))
                Text("km/h").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.6))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("RPM \(Int(state.rpm))").font(.system(size: 10, weight: .bold, design: .monospaced))
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12))
                        Capsule().fill(state.rpm > 5200 ? Color.red : accent)
                            .frame(width: geo.size.width * CGFloat(min(state.rpm / 6500, 1)))
                    }
                }
                .frame(height: 8)
            }
            Text(gearLabel(state.gear))
                .font(.system(size: 24, weight: .black, design: .rounded))
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            ZStack {
                Circle().fill(.white)
                Circle().stroke(Color.red, lineWidth: 5)
                Text("\(state.limit)").font(.system(size: 14, weight: .black)).foregroundStyle(.black)
            }
            .frame(width: 42, height: 42)
            .accessibilityLabel("Kufiri i shpejtësisë \(state.limit) km/h")
        }
    }

    private func gearLabel(_ gear: Int) -> String {
        gear == -1 ? "R" : (gear == 0 ? "N" : "\(gear)")
    }

    private var steeringWheel: some View {
        let angle = Double(state.steer / SimCar.maxSteer) * 120
        return Image(systemName: "steeringwheel")
            .resizable().scaledToFit()
            .frame(width: 104, height: 104)
            .rotationEffect(.degrees(angle))
            .foregroundStyle(tiltMode ? Color.white.opacity(0.35) : .white)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard !tiltMode else { return }
                        engine?.inputs.wheel = Float(max(-1, min(1, value.translation.width / 90)))
                    }
                    .onEnded { _ in engine?.inputs.wheel = 0 }   // self-centring
            )
            .accessibilityLabel("Timoni")
    }

    private var gearbox: some View {
        let rows: [[Int?]] = [[1, 3, 5], [nil, 0, nil], [2, 4, -1]]
        return VStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { r in
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { c in
                        if let gear = rows[r][c] {
                            Button { engine?.inputs.requestedGear = gear } label: {
                                Text(gearLabel(gear))
                                    .font(.system(size: 13, weight: .black, design: .rounded))
                                    .frame(width: 30, height: 30)
                                    .background(state.gear == gear ? accent : Color.white.opacity(0.12),
                                                in: RoundedRectangle(cornerRadius: 8))
                                    .foregroundStyle(state.gear == gear ? ink : .white)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Color.clear.frame(width: 30, height: 30)
                        }
                    }
                }
            }
        }
        .accessibilityLabel("Kutia e marsheve")
    }

    private var pedals: some View {
        HStack(alignment: .bottom, spacing: 6) {
            pedal("F", color: .gray, value: clutch ? 1 : 0, height: 80) { pressure in
                clutch = pressure > 0
                engine?.inputs.clutch = clutch
            }
            pedal("Fr", color: .red, value: brake, height: 80) { pressure in
                brake = pressure
                engine?.inputs.brake = Float(pressure)
            }
            pedal("Gaz", color: accent, value: gas, height: 104) { pressure in
                gas = pressure
                engine?.inputs.throttle = Float(pressure)
            }
        }
    }

    /// Press and slide up for more pressure; release to let go.
    private func pedal(_ title: String, color: Color, value: CGFloat, height: CGFloat,
                       onPressure: @escaping (CGFloat) -> Void) -> some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.12))
            RoundedRectangle(cornerRadius: 10).fill(color.opacity(0.85))
                .frame(height: height * max(value, 0.001))
            Text(title).font(.system(size: 11, weight: .black)).padding(.bottom, 6)
        }
        .frame(width: 40, height: height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    let fromTop = drag.location.y / height
                    onPressure(max(0.25, min(1, 1.15 - fromTop)))
                }
                .onEnded { _ in onPressure(0) }
        )
        .accessibilityLabel(title == "F" ? "Friksioni" : (title == "Fr" ? "Frena" : "Gazi"))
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
                .frame(width: 52, height: 36)
                .background(on ? Color.green : Color.white.opacity(0.12), in: Capsule())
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
