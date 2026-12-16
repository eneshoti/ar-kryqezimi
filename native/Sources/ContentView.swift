import SwiftUI

struct ContentView: View {
    @State private var status = "Lëviz telefonin ngadalë mbi tavolinë për të zbuluar sipërfaqen."
    @State private var isPlaced = false
    @State private var resetID = UUID()

    var body: some View {
        ZStack(alignment: .top) {
            ARExperienceView(
                resetID: resetID,
                status: $status,
                isPlaced: $isPlaced
            )
            .ignoresSafeArea()

            VStack(spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("AR KRYQËZIMI")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .tracking(1.2)
                        Text("Native · RealityKit · LiDAR")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    Spacer()
                    Circle()
                        .fill(isPlaced ? Color.green : Color.orange)
                        .frame(width: 9, height: 9)
                    Text(isPlaced ? "I vendosur" : "Duke skanuar")
                        .font(.caption.weight(.semibold))
                }

                Text(status)
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)

                HStack {
                    Label("Occlusion LiDAR", systemImage: "viewfinder")
                    Spacer()
                    Text("Prototip 01")
                }
                .font(.caption2.weight(.medium))
                .foregroundStyle(.white.opacity(0.72))
            }
            .padding(16)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 12) {
                Button {
                    resetID = UUID()
                    isPlaced = false
                    status = "Skanimi u rifillua. Drejtoje kamerën te tavolina."
                } label: {
                    Label("Rivendos", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.black.opacity(0.75))
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 10)
        }
        .statusBarHidden()
    }
}
