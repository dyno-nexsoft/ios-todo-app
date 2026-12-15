import CIFeatures
import CIShared
import os
import SwiftUI

/// Ghi lại việc khôi phục trạng thái cửa sổ vào unified log (xem bằng app Console trên Mac).
let sceneLog = Logger(subsystem: AppIdentifiers.logSubsystem, category: "scene")

/// Một cửa sổ (scene) của app (Bài 30). Trên iPhone chỉ có một; trên iPad người dùng mở được nhiều
/// cửa sổ của app cạnh nhau, mỗi cửa sổ một `SceneRoot`.
///
/// Giữ những gì thuộc về RIÊNG cửa sổ này:
/// - `AppRouter`: tab và job đang mở. Hai cửa sổ iPad xem hai job khác nhau.
/// - `@SceneStorage`: bản lưu trạng thái của cửa sổ. iOS lưu nó cùng ảnh chụp của cửa sổ khi app vào
///   nền, và trả lại khi chính hệ thống đã tắt app rồi người dùng mở lại. Khác `@AppStorage`
///   (UserDefaults, dùng chung mọi cửa sổ, còn mãi tới khi xoá app) và SwiftData (dữ liệu của app).
///
/// Những gì dùng chung cho cả app (máy chủ, khoá Face ID…) vẫn tạo một lần ở CIApp.swift.
/// Xem docs/bai-30-khoi-phuc-trang-thai.md.
struct SceneRoot: View {
    @Environment(ServerStore.self) private var store

    /// Trạng thái của cửa sổ này (`.active`, `.inactive`, `.background`), không phải của cả app.
    @Environment(\.scenePhase) private var scenePhase

    /// Router riêng của cửa sổ. `@State`: tạo một lần khi cửa sổ mở, sống tới khi cửa sổ đóng.
    @State private var router = AppRouter(selectedTab: AppEnvironment.initialTab)

    /// Bản lưu của cửa sổ, dạng JSON (`SceneState`). Chuỗi rỗng = chưa lưu lần nào.
    /// `@SceneStorage` chỉ lưu được kiểu đơn giản (String, Int, Bool, Double, URL, Data): trạng thái
    /// có cấu trúc thì tự mã hoá, và tự kiểm tra khi đọc lại (`SceneRestoration`).
    @SceneStorage(SceneRestoration.storageKey) private var savedState = ""

    /// Đã khôi phục chưa: `onAppear` có thể chạy lại (ví dụ cửa sổ iPad bị ẩn rồi hiện lại).
    @State private var didRestore = false

    var body: some View {
        RootView()
            .environment(router)
            .onAppear {
                restoreOnce()
                receiveExternalLinks()
            }
            // Cửa sổ vừa được dùng (người dùng chạm vào nó, hoặc app trở lại từ nền): link từ thông báo
            // và App Intent mở ở cửa sổ này.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { receiveExternalLinks() }
            }
            // Tab, job đang mở hay máy chủ đổi → ghi bản lưu mới. Ghi vào `@SceneStorage` rẻ: iOS chỉ
            // thật sự lưu xuống máy khi cửa sổ vào nền.
            .onChange(of: currentState) { _, state in
                guard AppEnvironment.restoresSceneState else { return }
                savedState = SceneRestoration.encode(state)
            }
    }

    /// Trạng thái hiện tại của cửa sổ. Đọc `router` và `store` nên SwiftUI tính lại khi chúng đổi.
    private var currentState: SceneState {
        router.sceneState(serverIdentity: store.restorationIdentity)
    }

    /// Mở lại tab và job của lần trước. Bản lưu hỏng, của bản app khác, của máy chủ khác hay job đã bị
    /// xoá đều được `SceneRestoration` bỏ qua, app mở như bình thường.
    private func restoreOnce() {
        guard !didRestore else { return }
        didRestore = true
        guard AppEnvironment.restoresSceneState else { return }
        let text = AppEnvironment.savedSceneForUITest ?? savedState
        if router.restore(from: text, serverIdentity: store.restorationIdentity) {
            sceneLog.notice("Đã khôi phục trạng thái cửa sổ")
        }
    }

    /// Link từ ngoài không qua View (bấm thông báo, App Intent) mở ở cửa sổ đang dùng.
    /// Link tới lúc chưa có cửa sổ nào (app vừa mở vì người dùng bấm thông báo) được giữ lại và mở ở
    /// đây, SAU khi đã khôi phục: link thắng trạng thái cũ.
    private func receiveExternalLinks() {
        // `weak`: IntentNavigator sống suốt đời app, không giữ router của cửa sổ đã đóng
        IntentNavigator.setHandler { [weak router = self.router] link in
            router?.open(link)
        }
    }
}
