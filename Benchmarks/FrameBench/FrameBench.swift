import SwiftUI

@main
struct FrameBench: App {
    var body: some Scene {
        WindowGroup { InteractionView() }
    }
}

private struct InteractionView: View {
    @State private var detail = false
    @State private var busy = false
    @State private var sequence = 0
    @State private var duration = 0

    var body: some View {
        VStack(spacing: 16) {
            Button(action: switchPage) {
                Text(detail ? "Back to stations" : "Open station")
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.borderedProminent)
            .tint(.mint)
            .foregroundStyle(.black)
            .disabled(busy)

            Text(busy ? "Loading" : "Ready\(sequence) in \(duration) ms")
                .monospacedDigit()

            ZStack {
                if detail {
                    VStack(spacing: 24) {
                        Image(systemName: "waveform.circle.fill")
                            .font(.system(size: 96))
                            .foregroundStyle(.mint)
                        Text("Station 01").font(.largeTitle.bold())
                        Text("88.5 MHz").font(.title2.monospacedDigit())
                        Spacer()
                    }
                    .padding(.top, 64)
                    .transition(.move(edge: .trailing))
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(1...12, id: \.self) { i in
                                Label("Station \(i.formatted(.number.precision(.integerLength(2))))", systemImage: "radio")
                                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                                Divider()
                            }
                        }
                    }
                    .transition(.move(edge: .leading))
                }
            }
            .clipped()
        }
        .padding()
        .preferredColorScheme(.dark)
    }

    private func switchPage() {
        guard !busy else { return }
        busy = true
        let start = CACurrentMediaTime()
        withAnimation(.easeInOut(duration: 0.25), completionCriteria: .removed) {
            detail.toggle()
        } completion: {
            // The benchmark waits for the next Ready number to confirm each transition.
            duration = Int(((CACurrentMediaTime() - start) * 1000).rounded())
            sequence += 1
            busy = false
        }
    }
}
