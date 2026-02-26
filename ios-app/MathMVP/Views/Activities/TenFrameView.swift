import SwiftUI

struct TenFrameView: View {
    let activity: CurriculumActivity
    let onResult: (ActivityResult) -> Void

    @State private var selected: Set<Int> = []
    @State private var message: String?
    @State private var startedAt = Date()

    private var target: Int {
        activity.parameters["target"] ?? min(10, 4 + activity.difficulty * 2)
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("Target: \(target)")
                .font(.title2.weight(.semibold))

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 5), spacing: 12) {
                ForEach(0..<10, id: \.self) { index in
                    Button {
                        if selected.contains(index) {
                            selected.remove(index)
                        } else {
                            selected.insert(index)
                        }
                    } label: {
                        Circle()
                            .fill(selected.contains(index) ? Color.green : Color.gray.opacity(0.2))
                            .frame(width: 52, height: 52)
                            .overlay(Circle().stroke(Color.gray.opacity(0.4), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Ten frame cell \(index + 1)")
                }
            }
            .frame(maxWidth: 340)

            Button("Check") {
                let correct = selected.count == target
                message = correct ? "Great counting" : "Try again"
                onResult(ActivityResult(correct: correct, durationSeconds: Date().timeIntervalSince(startedAt)))
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            if let message {
                Text(message)
                    .foregroundStyle(message.contains("Great") ? .green : .orange)
                    .font(.headline)
            }
        }
        .padding()
        .onAppear {
            startedAt = Date()
            selected = []
            message = nil
        }
    }
}
