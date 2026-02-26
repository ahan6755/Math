import SwiftUI

struct BaseTenBlocksView: View {
    let activity: CurriculumActivity
    let onResult: (ActivityResult) -> Void

    @State private var tens: Int = 0
    @State private var ones: Int = 0
    @State private var message: String?
    @State private var startedAt = Date()

    private var target: Int {
        activity.parameters["target"] ?? (11 + activity.difficulty * 7)
    }

    var body: some View {
        VStack(spacing: 18) {
            Text("Build: \(target)")
                .font(.title2.weight(.semibold))

            HStack(spacing: 24) {
                VStack {
                    Text("Tens")
                    Stepper(value: $tens, in: 0...9) {
                        Text("\(tens)")
                    }
                }
                VStack {
                    Text("Ones")
                    Stepper(value: $ones, in: 0...9) {
                        Text("\(ones)")
                    }
                }
            }
            .font(.title3)

            HStack(alignment: .bottom, spacing: 6) {
                ForEach(0..<tens, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.orange.opacity(0.7))
                        .frame(width: 18, height: 100)
                }
                ForEach(0..<ones, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.yellow.opacity(0.8))
                        .frame(width: 18, height: 18)
                }
            }
            .frame(minHeight: 120)

            Text("Current value: \(tens * 10 + ones)")
                .font(.headline)

            Button("Check") {
                let correct = (tens * 10 + ones) == target
                message = correct ? "Exactly right" : "Adjust tens and ones"
                onResult(ActivityResult(correct: correct, durationSeconds: Date().timeIntervalSince(startedAt)))
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            if let message {
                Text(message)
                    .foregroundStyle(message.contains("Exactly") ? .green : .orange)
            }
        }
        .padding()
        .onAppear {
            startedAt = Date()
            tens = 0
            ones = 0
            message = nil
        }
    }
}
