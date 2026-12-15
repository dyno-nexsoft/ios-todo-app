# Cài lên iPhone thật (Apple ID miễn phí, trên Windows)

[← README](../README.md)

1. Cài **iTunes** và **iCloud** bản tải từ website Apple (không dùng bản Microsoft Store).
2. Cài **Sideloadly** (sideloadly.io).
3. Cắm iPhone vào máy tính bằng cáp, bấm **Tin cậy** trên iPhone.
4. Tải [bản mới nhất của `CIApp-unsigned.ipa`](https://github.com/dyno-nexsoft/ios-todo-app/releases/latest/download/CIApp-unsigned.ipa) (tab **Releases** của repo), rồi kéo file vào Sideloadly. Không cần giải nén.
5. Nhập Apple ID và bấm **Start**. Nên dùng một Apple ID phụ.
6. Trên iPhone:
   - Vào **Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển**, bật lên rồi khởi động lại máy.
   - Vào **Cài đặt → Cài đặt chung → VPN & Quản lý thiết bị**, chọn Apple ID của bạn rồi bấm **Tin cậy**.

Giới hạn khi dùng Apple ID miễn phí: app **hết hạn sau 7 ngày** (cài lại bằng Sideloadly là được), và mỗi lúc chỉ cài được tối đa 3 app. Mục **Ủng hộ tác giả** cũng không mua được (hiện "Chưa tải được sản phẩm."), vì app không có trên App Store Connect: xem [Mua trong app](bai-13-storekit.md). Bundle ID mới (`io.github.dynonexsoft.ciapp`) nên app CI được cài thành một app riêng, không đè lên app Todo cũ.

Từ Bài 11 app có kèm widget. Ký bằng Apple ID miễn phí, widget có thể không đọc được dữ liệu của app (App Group) và chỉ hiện "Chưa có dữ liệu". Xem [Widget và App Intents](bai-11-widget-va-app-intents.md#cài-bằng-sideloadly-với-apple-id-miễn-phí).
