import SwiftUI

struct ArraysView: View {
    let activity: CurriculumActivity
    let onResult: (ActivityResult) -> Void

    @State private var rows: Int = 1
    @State private var columns: Int = 1
    @State private var message: String?
    @State private var startedAt = Date()

    private var targetRows: Int {
        activity.parameters["rows"] ?? (activity.difficulty + 1)
    }

    private var targetColumns: Int {
        activity.parameters["columns"] ?? (activity.difficulty + 2)
    }

    var body: some View {
        VStack(spacing: 18) {
            Text("Target: \(targetRows) rows x \(targetColumns) columns")
                .font(.title2.weight(.semibold))

            HStack(spacing: 20) {
                Stepper("Rows: \(rows)", value: $rows, in: 1...6)
                Stepper("Columns: \(columns)", value: $columns, in: 1...8)
            }
            .font(.headline)

            VStack(spacing: 6) {
                ForEach(0..<rows, id: \.self) { _ in
                    HStack(spacing: 6) {
                        ForEach(0..<columns, id: \.self) { _ in
                            Circle()
                                .fill(Color.purple.opacity(0.7))
                                .frame(width: 16, height: 16)
                        }
                    }
                }
            }
            .padding()
            .background(Color.gray.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))

            Button("Check") {
                let correct = rows == targetRows && columns == targetColumns
                message = correct ? "Array complete" : "Try matching rows and columns"
                onResult(ActivityResult(correct: correct, durationSeconds: Date().timeIntervalSince(startedAt)))
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            if let message {
                Text(message)
                    .foregroundStyle(message.contains("complete") ? .green : .orange)
            }
        }
        .padding()
        .onAppear {
            startedAt = Date()
            rows = 1
            columns = 1
            message = nil
        }
    }
}
