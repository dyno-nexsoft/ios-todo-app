# Chức năng

[← README](../README.md)

| Tab | Làm được gì | API dùng | Cần API key |
| --- | --- | --- | :---: |
| **Job** | Danh sách mới nhất, tìm theo tên, số job, nhánh (gõ không dấu cũng được), lọc theo trạng thái, kéo để làm mới, cuộn để tải thêm, job đổi trạng thái hiện ngay (máy chủ đẩy về; máy chủ cũ thì tự cập nhật mỗi 5 giây). Mở app là hiện ngay danh sách lần trước, mất mạng vẫn xem, tìm và lọc được. Vuốt dòng sang trái để huỷ hoặc chạy lại job, nhấn giữ để chia sẻ hoặc sao chép link job; đang lọc thì đầu danh sách có dòng "Đang lọc: …" kèm nút bỏ lọc | `GET /jobs`, `GET /status/events` | |
| | Chi tiết: trạng thái, nguyên nhân lỗi, máy chạy, thời gian, tham số, lệnh, chia sẻ link `ciapp://job/…` | `GET /jobs/{id}` | |
| | Job lỗi: **tóm tắt lỗi bằng AI** chạy trên máy (tóm tắt, bước lỗi, nguyên nhân có thể, gợi ý sửa), cần iOS 26 và máy bật Apple Intelligence | `GET /jobs/{id}/log?offset=` | |
| | Job đang chạy: mục **Log trực tiếp** ngay trong màn chi tiết, dòng mới hiện theo thời gian thực, tự cuộn xuống cuối, có nút tạm dừng cuộn | `GET /jobs/{id}/events?raw=1` (máy chủ cũ: `GET /jobs/{id}/log?offset=`) | |
| | Log chạy trực tiếp, tự cuộn, tìm chữ trong log (chỉ hiện các dòng khớp, gõ không dấu cũng được), sao chép, chia sẻ thành file `log-job-107.txt`. Log của 10 job xem gần nhất xem được khi mất mạng | `GET /jobs/{id}/log?offset=` | |
| | Huỷ, chạy lại, chạy ngay (bỏ qua hàng đợi) | `POST /jobs/{id}/cancel`, `retry`, `promote` | ✓ |
| **Build** | Form build **dựng tự động từ tài liệu OpenAPI** của máy chủ | `GET /openapi.json`, `POST /jobs/build` | ✓ |
| **Máy chủ** | Job đang chạy, hàng đợi (đổi là hiện ngay), các dịch vụ, phiên bản, thời gian chạy liên tục | `GET /status`, `GET /status/events`, `GET /health` | |
| | Thống kê: tỉ lệ thành công, thời gian chạy trung bình, biểu đồ thời gian chạy 10 job gần nhất và kết quả theo ngày (7 ngày) | `GET /jobs?limit=100` | |
| **Cài đặt** | Đổi máy chủ, bật thông báo khi job xong, bật Live Activity khi build, API key (lưu trong Keychain), khoá bằng Face ID, chế độ màu, ngôn ngữ, ủng hộ tác giả (mua trong app), dung lượng và nút xoá dữ liệu offline, gửi báo cáo lỗi ẩn danh | | |

Thông báo khi job xong và link `ciapp://job/…` mở thẳng chi tiết job: xem [Thông báo và deep link](bai-09-thong-bao-va-deep-link.md). App đã đóng thì iOS thỉnh thoảng đánh thức app để hỏi máy chủ: có job vừa xong thì vẫn báo, và widget được cập nhật. iOS tự quyết giờ chạy (sớm nhất 15 phút sau khi rời app), nên đây không phải báo ngay: xem [Chạy nền và Spotlight](bai-23-chay-nen-va-spotlight.md).

Job lỗi có nút **Tóm tắt lỗi bằng AI**: mô hình ngôn ngữ của Apple chạy ngay trên iPhone/iPad (Foundation Models) đọc phần cuối của log rồi trả về tóm tắt, bước lỗi, nguyên nhân có thể và tối đa 3 gợi ý sửa, hiện dần trong lúc sinh. Log không được gửi đi đâu. Máy chưa bật Apple Intelligence thì có lời nhắc thay cho nút; máy không hỗ trợ hoặc iOS cũ hơn 26 thì không có mục này. Trả lời bằng ngôn ngữ của app; bản iOS chưa hỗ trợ tiếng Việt thì trả lời bằng tiếng Anh: xem [Tóm tắt log lỗi bằng AI trên máy](bai-24-ai-tren-may.md).

Khoá app bằng Face ID (rời app thì che nội dung, mở lại phải xác thực): xem [Khoá app bằng Face ID](bai-10-khoa-app-face-id.md).

Màn chi tiết và màn Log cùng xem một job thì chỉ có một kết nối tới máy chủ; rời màn hình hay job xong thì kết nối đóng lại. Tab Máy chủ tải tình trạng, job đang chạy và thống kê cùng lúc, phần nào lỗi thì phần khác vẫn hiện; danh sách job tự cập nhật cả job chưa xong ở các trang đã cuộn tới: xem [Swift Concurrency nâng cao](bai-26-swift-concurrency.md).

Log, danh sách job và hàng đợi do máy chủ **đẩy về** ngay khi có (Server-Sent Events), không phải chờ lần hỏi kế tiếp. Rớt mạng thì app tự nối lại sau 1, 2, 4… giây và đọc tiếp đúng chỗ, không mất và không lặp dòng log. Máy chủ bản cũ chưa có luồng sự kiện, hoặc mạng chặn kết nối dài, thì app tự quay về hỏi định kỳ như trước (log 2 giây, danh sách và tab Máy chủ 5 giây): xem [Server-Sent Events](bai-32-server-sent-events.md).

Mục **Thống kê** ở cuối tab Máy chủ vẽ bằng Swift Charts, tính từ 100 job gần nhất và tải lại mỗi phút: xem [Biểu đồ bằng Swift Charts](bai-16-swift-charts.md).

Tìm kiếm chạy ngay trên máy với các job đã tải, không phân biệt hoa thường và dấu tiếng Việt; bộ lọc trạng thái lọc ngay trên máy rồi hỏi lại máy chủ. Log chia sẻ thành file `.txt`, link job chỉ chứa mã job (không có địa chỉ máy chủ hay API key): xem [Tìm kiếm, lọc và chia sẻ](bai-17-tim-kiem-va-chia-se.md).

iOS tắt app ở nền (thiếu bộ nhớ, lâu không dùng) rồi người dùng mở lại: app về đúng tab, đúng job đang xem và chữ trong ô tìm kiếm của lần trước; trên iPad mỗi cửa sổ nhớ chỗ của riêng nó. Job đã bị xoá hay đã đổi máy chủ thì về danh sách. Đang xem job trên iPhone thì iPad, Mac cùng Apple ID mở tiếp được đúng job đó bằng **Handoff**: xem [Khôi phục trạng thái và Handoff](bai-30-khoi-phuc-trang-thai.md).

Trên **iPad** (toàn màn hình, dọc hay ngang) tab Job chia hai cột: danh sách bên trái, chi tiết job bên phải; chưa chọn job thì cột phải hiện "Chọn một job". Deep link, thông báo, Live Activity, widget mở job vào cột phải. Các tab khác giữ nội dung ở giữa màn hình cho dễ đọc. iPad chia đôi màn hình với cửa sổ hẹp thì giao diện giống iPhone: xem [Giao diện iPad](bai-18-ipad.md).

Trạng thái job đổi mượt (icon và màu chuyển dần, job mới trượt vào danh sách, chữ số cuộn). Build mình vừa bắt đầu chạy xong thì iPhone rung báo thành công hoặc lỗi; đổi bộ lọc và kéo làm mới cũng rung nhẹ. Bật Giảm chuyển động thì chỉ còn mờ dần, không có gì di chuyển: xem [Animation và haptics](bai-19-animation-va-haptics.md).

Bản app có cấu hình Firebase (bản `.ipa` của CI) gửi báo cáo crash, lỗi lặp lại khi tải danh sách job, và vài sự kiện chung (mở tab, bắt đầu build, kết nối demo hay máy chủ thật) lên Firebase; không gửi địa chỉ máy chủ, API key hay log. Tắt được trong **Cài đặt → Báo cáo lỗi**. Mục Thống kê và thời gian tự làm mới tab Job đổi được từ Firebase Console (Remote Config). Bản không có Firebase (người khác clone repo, UI test) chạy y hệt, chỉ không gửi gì: xem [Firebase](bai-20-firebase.md).

Danh sách job và log đã xem được lưu trên iPhone bằng SwiftData, mỗi máy chủ một kho riêng. Mất mạng thì app hiện bản đã lưu kèm dòng "Đang xem dữ liệu lưu lúc …". Ngắt kết nối hay đổi máy chủ thì dữ liệu của máy chủ cũ bị xoá: xem [Xem offline bằng SwiftData](bai-15-swiftdata-offline.md).

Ngoài app:

| Ở đâu | Làm được gì |
| --- | --- |
| **Widget** trên màn hình chính (cỡ nhỏ, vừa) | Số job đang chạy, đang chờ, job lỗi gần nhất (`#107 · Lỗi`). Chạm vào thì mở job lỗi đó, không có thì mở tab Job. Nút **Đã xem** (✓) đánh dấu job lỗi đó ngay trên widget, không mở app: dòng lỗi chuyển xám (`#107 · Đã xem`) cho tới khi có job lỗi mới (iOS 17) |
| **Trung tâm điều khiển**, màn hình khoá, nút Tác vụ (iOS 18) | Control **Mở job CI**: mở app ở tab Job |
| **Siri, Phím tắt, Spotlight** | "Mở job lỗi gần nhất", "Xem số job đang chạy" |
| **Handoff** (iPad, Mac cùng Apple ID) | Đang xem job #105 trên iPhone: chạm biểu tượng app CI trên máy kia là mở job #105. Chỉ chuyển id của job, không có địa chỉ máy chủ hay API key |
| **Tìm kiếm Spotlight** (vuốt xuống ở màn hình chính) | Gõ "Chạy test", "#107", "Lỗi" hay tên nhánh: ra các job app đã tải (`#107 · Chạy test`, `Lỗi · feature/sync`). Chạm vào thì mở chi tiết job. Ngắt kết nối hay đổi máy chủ thì các job cũ biến khỏi Spotlight. Chỉ mục không chứa địa chỉ máy chủ hay API key |
| **Live Activity** trên màn hình khoá và Dynamic Island | Build vừa bắt đầu (`#111 · Build ứng dụng`): trạng thái, dòng log cuối, thời gian chạy tự đếm. Chạm vào thì mở chi tiết job. Bật trong Cài đặt; chỉ cập nhật khi app đang mở |

Xem [Widget và App Intents](bai-11-widget-va-app-intents.md), [Widget tương tác và Trung tâm điều khiển](bai-27-widget-tuong-tac.md), [Live Activity](bai-14-live-activities.md) và [Chạy nền và Spotlight](bai-23-chay-nen-va-spotlight.md).

Điền địa chỉ máy chủ bằng mã QR (camera hoặc ảnh), link `ciapp://connect?server=…`: xem [Quét mã QR](bai-12-quet-qr.md).

Mục **Ủng hộ tác giả** có ba gói mua trong app (consumable), tên và giá lấy từ App Store theo vùng. Ủng hộ không mở thêm chức năng nào. Bản cài bằng Sideloadly không mua thật được và hiện "Chưa tải được sản phẩm.": xem [Mua trong app (StoreKit 2)](bai-13-storekit.md).

Chưa có máy chủ? Bấm **Dùng thử với dữ liệu mẫu**: app dùng máy chủ giả lập chạy ngay trong app. Dữ liệu mẫu là CI kiểu Xcode Cloud cho một app giả tên "Notes": build, test, phân tích, archive cho iPhone, iPad, Mac, Apple Watch, Apple TV, Apple Vision Pro rồi gửi lên TestFlight.

## Kết nối máy chủ thật

1. iPhone phải vào **cùng mạng Wi-Fi** với máy chủ. Lần đầu, iOS hỏi quyền **Mạng cục bộ**: chọn **Cho phép**.
2. Nhập địa chỉ, ví dụ `ten-may.local` hoặc dán nguyên link tài liệu `https://ten-may.local/api/v1/docs`. Không ghi `http://` thì app dùng HTTPS. Hoặc bấm **Quét mã QR** / **Chọn ảnh có mã QR**: app điền địa chỉ trong mã vào ô, bạn kiểm tra rồi bấm **Kết nối** ([cách tạo mã QR](bai-12-quet-qr.md#tạo-mã-qr-cho-máy-chủ-của-bạn)).
3. Máy chủ dùng **chứng chỉ tự ký** thì app hỏi có tin cậy không, kèm dấu vân tay SHA-256. Chỉ bấm tin cậy khi dấu vân tay khớp với máy chủ. Xem dấu vân tay trên máy tính bằng lệnh:
   ```
   openssl s_client -connect ten-may.local:443 </dev/null 2>/dev/null | openssl x509 -noout -fingerprint -sha256
   ```
4. Xem job và log không cần API key. Muốn build, huỷ hay chạy lại thì nhập API key trong **Cài đặt**.
