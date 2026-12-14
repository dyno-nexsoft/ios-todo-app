import CIFeatures
import CIShared
import SwiftUI

/// Lớp che toàn màn hình khi bật "Khoá bằng Face ID" (RootView đặt nó đè lên nội dung).
///
/// - App chỉ bị che (`.inactive`, ví dụ đang mở trình chuyển app): chỉ hiện biểu tượng, không có nút.
/// - App đã khoá (quay lại sau khi vào nền): thêm lời nhắc và nút "Mở khoá".
struct LockScreen: View {
    @Environment(AppLock.self) private var lock

    var body: some View {
        ZStack {
            // Nền ĐẶC (không trong suốt, không làm mờ): ảnh chụp cho trình chuyển app không lộ gì.
            Color.screenBackground
                .ignoresSafeArea()

            VStack(spacing: Spacing.lg) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(Color.brand)
                    .accessibilityHidden(true)

                if lock.isLocked {
                    lockedContent
                }
            }
            .padding(Spacing.xl)
        }
    }

    private var lockedContent: some View {
        VStack(spacing: Spacing.md) {
            Text("CI đang khoá")
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(AccessibilityID.lockScreen)

            Text("Dùng Face ID hoặc mật mã của iPhone để xem tiếp.")
                .font(.body)
                .foregroundStyle(Color.secondaryText)
                .multilineTextAlignment(.center)

            Button {
                Task { await lock.unlock() }
            } label: {
                Label("Mở khoá", systemImage: "faceid")
                    .frame(minWidth: 160)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            // Hộp thoại xác thực đang mở: không cho bấm chồng lần nữa
            .disabled(lock.isAuthenticating)
            .accessibilityIdentifier(AccessibilityID.unlockButton)

            if lock.lastAttemptFailed {
                Text("Chưa mở khoá được. Hãy thử lại.")
                    .font(.footnote)
                    .foregroundStyle(Color.dangerText)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier(AccessibilityID.unlockFailed)
            }
        }
    }
}

#Preview {
    LockScreen()
        .environment(AppLock(authenticator: FakeAuthenticator(.nomatch)) { true })
}
