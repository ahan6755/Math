import SwiftUI

struct AvatarPickerView: View {
    @Binding var selectedAvatar: String

    private let avatars = ["🦊", "🐼", "🐯", "🦁", "🐨", "🐸", "🐙", "🐵"]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(avatars, id: \.self) { avatar in
                    Button {
                        selectedAvatar = avatar
                    } label: {
                        Text(avatar)
                            .font(.system(size: 36))
                            .frame(width: 60, height: 60)
                            .background(selectedAvatar == avatar ? Color.blue.opacity(0.2) : Color.gray.opacity(0.15))
                            .clipShape(Circle())
                            .overlay(
                                Circle()
                                    .stroke(selectedAvatar == avatar ? Color.blue : .clear, lineWidth: 2)
                            )
                    }
                    .accessibilityLabel("Avatar \(avatar)")
                }
            }
            .padding(.horizontal)
        }
    }
}
