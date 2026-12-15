# Chính sách quyền riêng tư · Privacy Policy

[← README](../README.md)

Áp dụng cho app iOS **CI** (mã nguồn: repo này). Cập nhật: 15/12/2026.
English version below.

## Tiếng Việt

**Tóm tắt:** app không có tài khoản người dùng, không quảng cáo, không theo dõi bạn qua các app hay website khác, và
không bán dữ liệu. Báo cáo lỗi ẩn danh chỉ được gửi khi bạn tự bật trong Cài đặt.

### Dữ liệu nằm trên máy của bạn

| Dữ liệu | Lưu ở đâu | Gửi đi đâu |
| --- | --- | --- |
| Địa chỉ máy chủ CI bạn nhập | Trên iPhone/iPad | Chỉ tới chính máy chủ đó |
| API key của máy chủ | Keychain của iOS (được mã hoá) | Chỉ tới chính máy chủ đó, trong header của request |
| Danh sách job, log đã xem (để xem khi mất mạng) | Trên máy, xoá được trong Cài đặt | Không đi đâu |
| Lựa chọn trong Cài đặt (giao diện, thông báo, khoá Face ID…) | Trên máy | Không đi đâu |
| Dữ liệu cho widget, Spotlight | Trên máy | Không đi đâu |

App chỉ nói chuyện với máy chủ CI **bạn** chọn. Nhà phát triển app không nhận địa chỉ máy chủ, API key, job hay log của bạn.

### Tính năng của Apple

- **Face ID:** iOS tự xác thực; app chỉ nhận kết quả đúng/sai, không bao giờ thấy dữ liệu khuôn mặt.
- **Tóm tắt lỗi bằng AI:** chạy hoàn toàn trên máy (Apple Intelligence); log không được gửi đi đâu.
- **Handoff:** khi bạn mở tiếp job trên máy khác cùng Apple ID, iOS chuyển **chỉ mã job** qua Bluetooth/iCloud.
- **Mua trong app ("Ủng hộ tác giả"):** Apple xử lý thanh toán; app không thấy thông tin thẻ hay tài khoản của bạn.
- **Thông báo:** tạo ngay trên máy khi job xong, không qua máy chủ của nhà phát triển.

### Báo cáo lỗi ẩn danh (Firebase, chỉ khi bạn bật)

Công tắc **Cài đặt → Báo cáo lỗi → Gửi báo cáo lỗi ẩn danh** mặc định **tắt**. Khi bạn bật, app gửi lên Google Firebase
(Crashlytics, Analytics) của nhà phát triển:

- báo cáo crash và lỗi lặp lại (loại lỗi, loại máy, phiên bản iOS và app), số liệu hiệu năng;
- vài sự kiện sử dụng chung: mở tab, bắt đầu build, kết nối dữ liệu mẫu hay máy chủ thật, giao dịch ủng hộ (mã gói, giá);
- mã ngẫu nhiên cho mỗi lần cài app (không phải mã quảng cáo IDFA), quốc gia/thành phố ước lượng từ địa chỉ IP.

Không gửi: địa chỉ máy chủ, API key, log, tên job, tên người, email. Dữ liệu không gắn với danh tính của bạn và không
dùng để quảng cáo. Tắt công tắc thì app ngừng gửi. Firebase xử lý dữ liệu theo
[điều khoản của Firebase](https://firebase.google.com/support/privacy).

Kể cả khi công tắc tắt, bản app có Firebase vẫn tải cấu hình từ xa (Firebase Remote Config, ví dụ thời gian tự làm mới
danh sách job). Để tải, Firebase gửi kèm mã cài đặt Firebase (ngẫu nhiên) và thông tin app (phiên bản, ngôn ngữ); không có
dữ liệu nào trong danh sách "Không gửi" ở trên.

### Trẻ em

App là công cụ cho lập trình viên, không dành cho trẻ em và không cố ý thu thập dữ liệu của trẻ em.

### Liên hệ, thay đổi

Câu hỏi về quyền riêng tư: mở một issue trong repo này trên GitHub. Chính sách thay đổi thì trang này được cập nhật;
lịch sử thay đổi xem được trong lịch sử commit của file.

## English

**Summary:** the app has no user accounts, shows no ads, does not track you across other apps or websites, and does not
sell data. Anonymous error reports are sent only if you turn them on in Settings.

**On your device:** the CI server address you enter, its API key (in the iOS Keychain), cached jobs and logs (for offline
viewing; can be deleted in Settings), your settings, and widget/Spotlight data stay on your device. The address and API key
are sent only to that server. The developer never receives your server address, API key, jobs or logs.

**Apple features:** Face ID is handled by iOS (the app only learns success or failure). The AI error summary runs fully on
device. Handoff passes only the job ID to your other devices. In-app purchases are processed by Apple. Notifications are
created on the device.

**Anonymous error reports (Firebase, opt-in):** off by default (Settings → Error reports). When on, the app sends crash
reports and repeated errors (error type, device model, iOS and app version), performance data, a few general usage events
(tab opened, build started, demo or real server connected, tip purchase with product ID and price), a random per-install
ID (not the advertising IDFA), and an approximate country/city derived from the IP address, to the developer's Google
Firebase project (Crashlytics, Analytics). It never sends server addresses, API keys, logs, job names, names or emails.
The data is not linked to your identity and is not used for advertising. Turning the switch off stops sending. Firebase
processes data under the [Firebase terms](https://firebase.google.com/support/privacy). Even with the switch off, the app fetches remote settings
(Firebase Remote Config); that request carries a random Firebase installation ID and app info (version, language), none of
the data listed as never sent.

**Children:** the app is a developer tool, not directed at children.

**Contact and changes:** open an issue in this GitHub repository. Changes are published on this page; its commit history
shows every revision.
