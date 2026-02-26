import SwiftUI

struct NumberLineView: View {
    let activity: CurriculumActivity
    let onResult: (ActivityResult) -> Void

    @State private var value: Double = 0
    @State private var message: String?
    @State private var startedAt = Date()

    private var target: Int {
        activity.parameters["target"] ?? min(20, 6 + activity.difficulty * 4)
    }

    var body: some View {
        VStack(spacing: 18) {
            Text("Target: \(target)")
                .font(.title2.weight(.semibold))

            Text("Current: \(Int(value.rounded()))")
                .font(.title3)

            Slider(value: $value, in: 0...20, step: 1)
                .padding(.horizontal, 24)

            HStack(spacing: 14) {
                ForEach(0...20, id: \.self) { tick in
                    Rectangle()
                        .fill(tick == Int(value.rounded()) ? Color.blue : Color.gray.opacity(0.3))
                        .frame(width: 4, height: tick % 5 == 0 ? 24 : 12)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 8)

            Button("Check") {
                let correct = Int(value.rounded()) == target
                message = correct ? "Nice jump" : "Not quite"
                onResult(ActivityResult(correct: correct, durationSeconds: Date().timeIntervalSince(startedAt)))
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            if let message {
                Text(message)
                    .foregroundStyle(message.contains("Nice") ? .green : .orange)
            }
        }
        .padding()
        .onAppear {
            startedAt = Date()
            value = Double(max(0, min(20, target - 1)))
            message = nil
        }
    }
}
