# Bài 25: Chuẩn bị phát hành: Privacy Manifest, fastlane, TestFlight và App Store

[← Bài 24](bai-24-ai-tren-may.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 26 →](bai-26-swift-concurrency.md)

Viết xong app mới là nửa đường: muốn lên TestFlight hay App Store, bản build phải qua các kiểm tra tự động của
App Store Connect (Privacy Manifest, khai báo mã hoá) và qua người duyệt (App Review). Thiếu một khai báo là bản
build bị từ chối ngay lúc tải lên, và việc này thường chỉ lộ ra ở phút cuối. Bài này làm sớm mọi phần không cần
tiền, có test giữ cho khai báo luôn khớp với code, và chuẩn bị sẵn lệnh để khi có tài khoản thì phát hành được ngay.

Bài này làm những gì **làm được ngay**, chưa cần tài khoản Apple Developer trả phí, và giải thích phần còn lại:

| Phần | Trạng thái |
| --- | --- |
| Privacy Manifest (`PrivacyInfo.xcprivacy`) cho app và widget, kèm test | ✅ Làm thật, test chạy cả trên Windows |
| `ITSAppUsesNonExemptEncryption = NO` trong Info.plist | ✅ Làm thật |
| fastlane: lane `test`, `build_unsigned`, `screenshots` | ✅ Chạy được trên macOS, không cần tài khoản |
| fastlane: lane `beta` (TestFlight), `release` (App Store) | 🟡 Viết sẵn, cần tài khoản trả phí |
| Nhãn App Privacy, TestFlight, App Review, checklist nộp app | 📖 Giải thích |

## Privacy Manifest

### Là gì, vì sao bắt buộc

`PrivacyInfo.xcprivacy` là một file plist nằm **trong bundle** của app, khai báo ba thứ:

| Khoá | Nghĩa |
| --- | --- |
| `NSPrivacyTracking`, `NSPrivacyTrackingDomains` | App có "tracking" không (gộp dữ liệu với dữ liệu của công ty khác để quảng cáo, đo quảng cáo), gọi tên miền nào để tracking |
| `NSPrivacyAccessedAPITypes` | App dùng **required reason API** nào, vì lý do gì |
| `NSPrivacyCollectedDataTypes` | App thu thập (gửi ra khỏi máy) loại dữ liệu nào, có gắn với danh tính người dùng không, để làm gì |

**Required reason API** là những API có thể bị lạm dụng để nhận dạng thiết bị ("fingerprinting"): đọc giờ tạo/sửa file, thời gian máy đã chạy từ lúc khởi động, dung lượng ổ đĩa, danh sách bàn phím đang bật, và **UserDefaults**. Dùng thì được, nhưng phải khai một **mã lý do** (reason code) trong danh sách Apple cho sẵn, và chỉ dùng đúng vào lý do đó. Từ 1/5/2024, App Store Connect **từ chối nhận** bản build dùng các API này mà không khai báo.

Mỗi bundle có file thực thi cần manifest riêng: app (`CIApp.app`) và widget extension (`CIAppWidget.appex`, nằm trong `CIApp.app/PlugIns/`) là hai chương trình, nên có hai file. Thư viện bên thứ ba (Firebase…) tự mang manifest của chúng; app không khai báo thay phần **code của thư viện**.

### App này khai báo gì

Tìm trong code (`CIApp/`, `CIAppWidget/`) theo đúng danh sách API của Apple: chỉ có **UserDefaults**. Không có `creationDate`/`modificationDate`, `systemUptime`/`mach_absolute_time`, `volumeAvailableCapacity…`, `activeInputModes`, `stat()`.

| File | Nhóm API | Mã lý do | Vì sao |
| --- | --- | --- | --- |
| `CIApp/Resources/PrivacyInfo.xcprivacy` | UserDefaults | `CA92.1` | `UserDefaults.standard`, `@AppStorage` của Cài đặt: dữ liệu chỉ app đọc được |
| | | `1C8F.1` | `UserDefaults(suiteName: "group.io.github.dynonexsoft.ciapp")`: App Group chung với widget |
| `CIAppWidget/PrivacyInfo.xcprivacy` | UserDefaults | `1C8F.1` | Widget chỉ đọc bản tóm tắt job trong App Group |

Mã lý do lấy từ trang "Describing use of required reason API" và TN3183 của Apple; **không đoán**. Ví dụ `CA92.1` chỉ cho đọc ghi dữ liệu riêng của app, còn dữ liệu chung với extension qua App Group phải dùng `1C8F.1`. Khai sai mã cũng bị coi như chưa khai.

### Dữ liệu thu thập: Firebase

Đọc Privacy Manifest của chính Firebase 13.3.0 (bản ghim trong `project.yml`):

| Thư viện | Manifest của thư viện khai báo |
| --- | --- |
| FirebaseCrashlytics | Crash data, Other diagnostic data (App functionality); UserDefaults `CA92.1` |
| FirebaseCore | Không thu thập; UserDefaults `CA92.1` |
| FirebaseInstallations | Other diagnostic data (Analytics) |
| FirebaseRemoteConfig | Other diagnostic data (Analytics); UserDefaults `1C8F.1` |
| **Google Analytics** (GoogleAppMeasurement 13.2.0) | **Không có manifest** (Google ghi rõ trong bài "Prepare for Apple's App Store data disclosure requirements"; mở file `.xcframework` cũng không thấy) |
| **FirebaseSessions** (đi kèm Crashlytics) | **Không có manifest** |

Vì Analytics và FirebaseSessions không tự khai, **app khai thay** những gì chúng gửi (theo tài liệu "Data disclosure for Apple's App Store" của Firebase). Khai trùng với manifest của thư viện không sao: Xcode gộp lại khi tạo Privacy Report.

| Loại dữ liệu (`NSPrivacyCollectedDataType…`) | Từ đâu | Mục đích | Gắn danh tính | Tracking |
| --- | --- | --- | --- | --- |
| `CrashData` | Crashlytics: báo cáo crash | App functionality | Không | Không |
| `OtherDiagnosticData` | Crashlytics: lỗi non-fatal (chỉ loại lỗi + mã), loại máy, phiên bản iOS | App functionality | Không | Không |
| `PerformanceData` | FirebaseSessions: số liệu hiệu năng theo phiên | App functionality | Không | Không |
| `ProductInteraction` | Analytics: `tab_opened`, `build_started`, `server_connected`, `screen_view`, `session_start` | Analytics | Không | Không |
| `DeviceID` | Analytics: "app instance id" ngẫu nhiên mỗi lần cài (không phải IDFA) | Analytics | Không | Không |
| `CoarseLocation` | Analytics: quốc gia/thành phố suy ra từ IP đã che bớt (app không dùng Location Services) | Analytics | Không | Không |
| `PurchaseHistory` | Analytics tự đo giao dịch StoreKit: mục "Ủng hộ tác giả" (mã gói, giá) | Analytics | Không | Không |

"Gắn danh tính = Không" vì app không có tài khoản người dùng, không gọi `Analytics.setUserID`, không gửi địa chỉ máy chủ hay API key (xem [Firebase](bai-20-firebase.md#quyền-riêng-tư)). Nếu sau này thêm đăng nhập rồi gửi mã người dùng lên Firebase thì phải đổi thành **Có**.

### Firebase và IDFA

Đọc `Package.swift` của Firebase 13.3.0 và GoogleAppMeasurement 13.2.0: product `FirebaseAnalytics` kéo theo `GoogleAppMeasurementIdentitySupport` (link AdSupport, framework chứa IDFA) và `GoogleAdsOnDeviceConversion`. App **không** hỏi quyền App Tracking Transparency nên iOS chỉ trả về IDFA toàn số 0, và app không gọi API nào của GoogleAdsOnDeviceConversion, nên khai báo ở trên vẫn đúng với product đó.

Sau Bài 32, app đổi sang product **`FirebaseAnalyticsCore`** trong `project.yml`: vẫn là module `FirebaseAnalytics` (code `import FirebaseAnalytics` không đổi) nhưng dựa trên `GoogleAppMeasurementCore`, không có hai thư viện trên. App không còn link AdSupport, nhỏ hơn, và câu trả lời "không theo dõi" trên App Store Connect không phải giải thích thêm. CI build và chạy app như cũ là bằng chứng việc đổi không làm hỏng gì.

### Test

| Test | Chạy ở | Kiểm tra |
| --- | --- | --- |
| `Packages/CIKit/Tests/PrivacyManifestTests/PrivacyManifestTests.swift` | Windows (`swift test`), Linux, CI macOS | Đọc hai file trong repo: không tracking; mã lý do và loại dữ liệu nằm trong danh sách của Apple; đúng mã mong đợi; **quét code Swift** của từng bundle, dùng API nhóm nào thì phải khai nhóm đó (và không khai thừa); `ITSAppUsesNonExemptEncryption = NO` |
| `CIAppTests/PrivacyManifestBundleTests.swift` | CI macOS | File nằm đúng ở gốc `CIApp.app` và `CIAppWidget.appex` đã build, nội dung giống file trong repo; Info.plist đã build có khoá mã hoá |

Ví dụ: thêm `FileManager.default.attributesOfItem(atPath:)[.modificationDate]` vào code mà quên sửa manifest thì `swift test` đỏ, báo tên file và nhóm API còn thiếu.

Trên CI: `PrivacyManifestTests` chạy trong job "swift test (logic)" của `lint.yml` (Linux), `PrivacyManifestBundleTests`
chạy trên máy `flows` của `ci.yml`. Bài này không thêm ảnh chụp màn hình nào vào `docs/screenshots/`.

### Privacy Report

Khi có Xcode: **Product → Archive**, trong Organizer bấm chuột phải vào bản archive → **Generate Privacy Report**. Xcode gộp manifest của app, widget và mọi thư viện thành một file PDF, sắp xếp giống nhãn App Privacy, dùng để điền phần dưới.

## Nhãn App Privacy trên App Store Connect

App Store Connect **không đọc** manifest để tự điền nhãn: người phát hành tự trả lời bảng câu hỏi ở **App Privacy**, và câu trả lời phải khớp với manifest (Apple so sánh khi duyệt). Với app này:

| Câu hỏi | Trả lời |
| --- | --- |
| Do you or your third-party partners collect data from this app? | **Yes** (Firebase) |
| Data Used to Track You | **Không có** (khớp `NSPrivacyTracking = false`) |
| Data Linked to You | **Không có** |
| Data Not Linked to You | Diagnostics: **Crash Data**, **Performance Data**, **Other Diagnostic Data**; Usage Data: **Product Interaction**; Identifiers: **Device ID**; Location: **Coarse Location**; Purchases: **Purchase History** |
| Mục đích từng loại | Như bảng ở trên: Crash/Performance/Other Diagnostic → App Functionality; còn lại → Analytics |
| Privacy Policy URL | **Bắt buộc** với mọi app (Guideline 5.1.1(i)), xem checklist |

Công tắc "Gửi báo cáo lỗi ẩn danh" **không** làm thay đổi nhãn: công tắc mặc định tắt (`TelemetryConsent.defaultValue = false`), nhưng người dùng bật lên thì app gửi dữ liệu, nên vẫn phải khai. Nhãn nói app *có thể* thu thập gì, không nói mặc định bật hay tắt.

## Mã hoá: `ITSAppUsesNonExemptEncryption`

Mọi app tải lên App Store Connect bị coi là "xuất khẩu" phần mềm (máy chủ ở Mỹ), nên phải khai việc dùng mã hoá. `Config/CIApp-Info.plist` có `ITSAppUsesNonExemptEncryption = NO`: app chỉ dùng mã hoá có sẵn trong iOS (HTTPS qua `URLSession`, Keychain) và băm SHA-256 chứng chỉ để so dấu vân tay, không tự mã hoá dữ liệu. Đây là loại được **miễn** nộp giấy tờ. Thiếu khoá này thì mỗi lần tải bản build, App Store Connect hỏi lại bộ câu hỏi và bản build nằm ở trạng thái "Missing Compliance" trong TestFlight.

Nếu sau này thêm mã hoá riêng (ví dụ tự mã hoá log bằng AES trước khi lưu), phải xem lại và có thể đổi thành `YES` kèm `ITSEncryptionExportComplianceCode`.

## fastlane

[fastlane](https://docs.fastlane.tools) là công cụ dòng lệnh (viết bằng Ruby) gom các bước build, test, ký, tải lên TestFlight/App Store thành **lane**, chạy giống nhau trên máy và trên CI.

| File | Nội dung |
| --- | --- |
| `Gemfile` | Ghim `fastlane 2.242.0` (cần Ruby 3.2 trở lên) |
| `fastlane/Appfile` | Bundle ID; Team ID đọc từ biến `FASTLANE_TEAM_ID` (không ghi trong repo) |
| `fastlane/Fastfile` | Các lane bên dưới |

### Các lane

| Lane | Làm gì | Cần |
| --- | --- | --- |
| `test` | `run_tests` (scan): unit test + UI test trên Simulator, kết quả trong `fastlane/test_output/`. Tuỳ chọn `only_testing:`, `skip_testing:`, chọn máy bằng `SCAN_DEVICE` | Mac + Xcode |
| `screenshots` | Chỉ chạy `ScreenshotTests`, ảnh PNG vào `screenshots/` (cùng cơ chế `TEST_RUNNER_SCREENSHOT_DIR` với ci.yml) | Mac + Xcode |
| `build_unsigned` | `xcodebuild build` Release không ký rồi đóng gói `CIApp-unsigned.ipa`, giống bước build .ipa của máy `flows` trong ci.yml (số build = `GITHUB_RUN_NUMBER + 40` khi chạy trên GitHub Actions, hoặc biến `BUILD_NUMBER`) | Mac + Xcode |
| `beta` | `match` (certificate + profile) → ký thủ công cho app và widget → `build_app` (gym) → `upload_to_testflight` (pilot) | Tài khoản trả phí + bí mật bên dưới |
| `release` | `upload_to_app_store` (deliver) với bản build **đã có trên TestFlight** (`build_number:57`), tuỳ chọn gửi duyệt `submit:true`; duyệt xong không tự phát hành | Tài khoản trả phí |

Lane `test`, `screenshots` và `build_unsigned` đồng bộ `CIApp.xcodeproj` bằng XcodeGen trước nếu máy có `xcodegen` (hàm `sync_xcodeproj`). Lane `beta` và `release` dùng `CIApp.xcodeproj` đã commit.

### Chạy

```bash
# macOS, Ruby 3.2+ (Ruby đi kèm macOS là 2.6, quá cũ: brew install ruby hoặc rbenv)
bundle install                  # lần đầu: cài fastlane, sinh Gemfile.lock (nhớ commit file này)
bundle exec fastlane lanes      # liệt kê lane
bundle exec fastlane test
bundle exec fastlane test only_testing:CIAppTests
SCAN_DEVICE="iPhone 17" bundle exec fastlane screenshots
bundle exec fastlane build_unsigned
```

**Trên Windows: không chạy được.** Máy Windows dùng cho bài học chưa cài Ruby, nên `bundle exec fastlane lanes` chưa thử được. Dù cài Ruby, mọi lane đều gọi `xcodebuild` và Simulator, chỉ có trên macOS. Fastfile chỉ được đọc kỹ chứ chưa chạy; tên mọi tuỳ chọn đã đối chiếu với mã nguồn fastlane 2.242.0. Repo chưa có `Gemfile.lock` vì cần Ruby để sinh: lần đầu chạy `bundle install` trên Mac (hoặc trên CI) thì commit file này.

### Bí mật cho lane `beta`, `release`

Không bao giờ ghi vào file trong repo. Trên GitHub đặt thành **Secret**, trên máy đặt biến môi trường (hoặc file `fastlane/.env`, nhớ thêm vào `.gitignore`):

| Biến | Lấy ở đâu |
| --- | --- |
| `APP_STORE_CONNECT_API_KEY_ID`, `APP_STORE_CONNECT_API_ISSUER_ID` | App Store Connect → Users and Access → Integrations → App Store Connect API, tạo key (vai trò App Manager hoặc Admin) |
| `APP_STORE_CONNECT_API_KEY_BASE64` | File `AuthKey_<KeyID>.p8` tải về (chỉ tải được một lần), mã hoá base64 |
| `FASTLANE_TEAM_ID` | developer.apple.com → Membership |
| `MATCH_GIT_URL`, `MATCH_PASSWORD`, `MATCH_GIT_BASIC_AUTHORIZATION` | Repo git **riêng tư** chứa certificate đã mã hoá, mật khẩu giải mã, token để CI clone repo đó |

Đăng nhập bằng **API key** thay cho Apple ID + mật khẩu: không vướng xác thực hai lớp trên CI, thu hồi được bất cứ lúc nào.

### Có nên đổi CI sang gọi fastlane không

Bài này **không sửa** `.github/workflows/`. Đánh giá:

| | Giữ `xcodebuild` như hiện tại | Đổi sang `bundle exec fastlane …` |
| --- | --- | --- |
| Thời gian | Không cài thêm gì | Thêm bước `ruby/setup-ruby` + `bundle install`: lần đầu khoảng 1 đến 2 phút (fastlane kéo theo khoảng 100 gem), có cache (`bundler-cache: true`) thì vài giây, trên mỗi máy macOS |
| Kiểm soát | Đã tinh chỉnh từng bước: bật Simulator trước khi build, `build-for-testing` rồi `test-without-building`, quay video, push giả lập, chia 2 máy | scan gộp build và test, đổi tên/đường dẫn file kết quả; muốn giữ các tinh chỉnh thì Fastfile phải viết lại gần như nguyên văn |
| Chạy giống trên máy | Lệnh dài, phải chép từ ci.yml | `bundle exec fastlane test` y hệt CI |
| Giá trị thật | | Nằm ở `match`, `gym`, `pilot`, `deliver`: ký app và tải lên Apple |

Đề xuất: **giữ CI test/build bằng `xcodebuild`**; chỉ thêm job dùng fastlane (`beta`, `release`) khi đã có tài khoản trả phí. Hai việc nhỏ đáng làm ngay: thêm `Gemfile`, `Gemfile.lock`, `fastlane/**` vào `paths-ignore` của ci.yml (CI hiện không dùng các file này), và kiểm tra cú pháp Ruby trong lint.yml (`ruby -c fastlane/Fastfile`, máy Linux của GitHub có sẵn Ruby).

## Khi có tài khoản Apple Developer trả phí

### 1. Định danh, certificate, provisioning profile

1. Đăng ký Apple Developer Program (99 USD/năm).
2. Trên developer.apple.com tạo hai **App ID**: `io.github.dynonexsoft.ciapp` và `io.github.dynonexsoft.ciapp.widget`, bật capability **App Groups** với `group.io.github.dynonexsoft.ciapp` cho cả hai (Config/*.entitlements đang khai báo nhóm này).
3. Trên App Store Connect tạo app mới (tên hiển thị trên App Store phải chưa ai dùng: tên ngắn như "CI" nhiều khả năng đã có; tên dưới icon vẫn là `CFBundleDisplayName`).
4. Tạo một repo git riêng tư trống cho **match**, rồi trên Mac chạy **một lần** `bundle exec fastlane match appstore`: match tạo certificate "Apple Distribution" và profile App Store cho cả hai Bundle ID, mã hoá bằng `MATCH_PASSWORD`, đẩy lên repo đó. Từ đó mọi máy (kể cả CI) chỉ cần `match(readonly: true)` để lấy về. Lợi ích: cả nhóm dùng chung một certificate, không ai phải xuất file `.p12` bằng tay.

### 2. TestFlight

`bundle exec fastlane beta` build bản đã ký và tải lên. Apple xử lý vài phút đến vài chục phút, rồi:

| | Thử nội bộ (internal) | Thử bên ngoài (external) |
| --- | --- | --- |
| Ai | Tối đa 100 thành viên của nhóm trên App Store Connect | Tối đa 10.000 người, mời bằng email hoặc link công khai |
| Duyệt | Không | **Beta App Review** cho bản đầu của mỗi phiên bản (thường dưới một ngày) |
| Cần điền | | Mô tả bản thử, email liên hệ, thông tin đăng nhập cho người duyệt (xem mục App Review) |

Mỗi bản build TestFlight dùng được 90 ngày. Người thử cài app **TestFlight** trên iPhone; Crashlytics vẫn nhận crash từ bản TestFlight (bản `.ipa` có dSYM).

### 3. App Review và các lý do dễ bị từ chối với app này

| Rủi ro | Guideline | Cách xử lý |
| --- | --- | --- |
| Người duyệt không có máy chủ CI riêng, không vào được nội dung | 2.1 (cần tài khoản demo hoặc chế độ demo đủ chức năng) | App **đã có** chế độ demo: nút "Dùng thử với dữ liệu mẫu" ở màn Kết nối. Ghi rõ trong **App Review Notes**: bấm nút này, mọi tab (job, log, build, thống kê, live activity) đều chạy với máy chủ giả lập. Guideline 2.1(a) nói chế độ demo thay tài khoản demo cần Apple đồng ý trước, nên tốt nhất là có thêm một máy chủ demo công khai (địa chỉ + API key chỉ đọc, ghi trong Notes, không ghi trong repo) |
| Quyền mạng cục bộ, camera, Face ID | 5.1.1(ii) (câu xin quyền phải nói rõ, đầy đủ dùng dữ liệu để làm gì) | Ba câu xin quyền trong `Config/CIApp-Info.plist` đã giải thích đúng mục đích; cần bản dịch tiếng Anh nếu phát hành ngoài Việt Nam (tạo file `InfoPlist.xcstrings`, repo chưa có) |
| Mục "Ủng hộ tác giả" (StoreKit) | 3.1.1 (cho phép "tip" nhà phát triển bằng mua trong app) | Tạo đúng các gói trong `Config/Products.storekit` trên App Store Connect (cùng Product ID), nộp **cùng** phiên bản app kèm ảnh màn hình mua; ký **Paid Apps Agreement** và điền thông tin ngân hàng, thuế. Gói ủng hộ không được mở khoá tính năng nào |
| Thu thập dữ liệu khi chưa hỏi người dùng | 5.1.1(ii) | Đã xử lý: công tắc "Gửi báo cáo lỗi ẩn danh" trong Cài đặt **mặc định tắt**, và Info.plist tắt thu thập tự động của Firebase (`FIREBASE_ANALYTICS_COLLECTION_ENABLED`, `FirebaseCrashlyticsCollectionEnabled` = `NO`). Người dùng bật thì mới gửi |
| Không có chính sách quyền riêng tư | 5.1.1(i) (link trong App Store Connect **và** trong app) | Đã có: [chinh-sach-quyen-rieng-tu.md](chinh-sach-quyen-rieng-tu.md), nút "Chính sách quyền riêng tư" trong Cài đặt. Sửa trang này mỗi khi app thu thập thêm dữ liệu |
| Chế độ nền `fetch` | 2.5.4 (chế độ nền chỉ dùng đúng mục đích) | Đúng mục đích: báo job xong, cập nhật widget. Ghi một câu trong Notes |
| Ảnh chụp chỉ có màn hình kết nối | 2.3.3 (ảnh phải cho thấy app đang dùng) | Dùng ảnh chế độ demo: danh sách job, log, thống kê, Live Activity |

### 4. Phát hành

`bundle exec fastlane release build_number:57 version:2.0.0 submit:true` gửi bản 57 (đã thử trên TestFlight) đi duyệt. Duyệt xong app **không** tự lên App Store (`automatic_release: false`): bấm **Release** trên App Store Connect, có thể chọn phát hành dần (phased release, 7 ngày).

## Checklist trước khi nộp

| Việc | Trạng thái trong repo |
| --- | --- |
| Icon 1024×1024, không trong suốt | ✅ `CIApp/Resources/Assets.xcassets/AppIcon.appiconset` có một ảnh 1024×1024 (Xcode tự sinh các cỡ khác). Kiểm tra lại không có kênh alpha |
| Ảnh chụp iPhone (bắt buộc): "iPhone with Dynamic Island (medium display)", 1206×2622 (iPhone 17) hoặc 1179×2556 | Chưa đủ. Ảnh 01–15 trong `docs/screenshots/` (máy `screenshots` của CI, iPhone 17 Simulator) đúng 1206×2622. Các ảnh màn hình iPhone 16–44 chụp trên máy `flows` (iPhone mặc định của CI) nên là 1170×2532: chụp lại trên iPhone 17 trước khi nộp. Ảnh widget, Live Activity (19, 20, 23, 24, 37, 38) vẽ bằng `ImageRenderer` nên có cỡ riêng; ảnh 30 là iPad 2752×2064 |
| Ảnh chụp iPad 13" (bắt buộc vì app hỗ trợ iPad): 2064×2752 hoặc 2048×2732 (dọc hoặc ngang) | ✅ `30-ipad-job.png`, iPad Pro 13 inch nằm ngang (bước "Ảnh iPad" của CI, xem [Giao diện iPad](bai-18-ipad.md#ảnh-ipad-trên-ci)). Nên chụp thêm vài màn iPad khác trước khi nộp |
| URL chính sách quyền riêng tư | ✅ [Chính sách quyền riêng tư](chinh-sach-quyen-rieng-tu.md) (tiếng Việt và tiếng Anh), link trong Cài đặt (`AppConfig.privacyPolicyURL`); dán cùng địa chỉ vào App Store Connect |
| Mô tả, từ khoá (tối đa 100 ký tự), URL hỗ trợ, danh mục, xếp hạng tuổi | Chưa có. Có thể quản lý bằng `fastlane deliver init` (thư mục `fastlane/metadata/`) |
| Phiên bản (`MARKETING_VERSION`, `project.yml`: 2.0.0) | Tăng mỗi lần phát hành, phải lớn hơn bản đã duyệt trước |
| Số build (`CURRENT_PROJECT_VERSION`) | ✅ CI dùng `run_number + 40` (ci.yml, lane `build_unsigned`/`beta`): luôn tăng, không trùng. release.yml không tự tính: nó đọc số build trong .ipa mà ci.yml đã build |
| Mã hoá | ✅ `ITSAppUsesNonExemptEncryption = NO` |
| Privacy Manifest app + widget | ✅ Có test |
| Nhãn App Privacy khớp manifest | Điền theo bảng ở trên |
| `GoogleService-Info.plist` có trong bản build | Lane `beta` chạy trên CI phải có bước ghi file từ secret `FIREBASE_PLIST_BASE64` như ci.yml |
| Tải dSYM lên Crashlytics | Chưa làm (xem [Firebase](bai-20-firebase.md#ký-hiệu-gỡ-lỗi-dsym)) |
| Mua trong app | Tạo gói trên App Store Connect, Paid Apps Agreement |
| Thử trên iPhone thật | Bản TestFlight, gồm widget, Live Activity, Face ID, camera |
| App Review Notes | Cách vào chế độ demo, (nếu có) máy chủ demo |

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [CIApp/Resources/PrivacyInfo.xcprivacy](../CIApp/Resources/PrivacyInfo.xcprivacy): ba nhóm khoá, mã lý do `CA92.1`, `1C8F.1`, các loại dữ liệu Firebase.
2. [CIAppWidget/PrivacyInfo.xcprivacy](../CIAppWidget/PrivacyInfo.xcprivacy): manifest riêng của widget, chỉ `1C8F.1`, không thu thập gì.
3. [PrivacyManifest.swift](../Packages/CIKit/Tests/PrivacyManifestTests/PrivacyManifest.swift): `sourceDirectories`, `expectedReasons`, `allowedReasons`, `apiPatterns`.
4. [PrivacyManifestTests.swift](../Packages/CIKit/Tests/PrivacyManifestTests/PrivacyManifestTests.swift): quét code hai chiều (thiếu khai báo, khai báo thừa).
5. [CIApp-Info.plist](../Config/CIApp-Info.plist): `ITSAppUsesNonExemptEncryption`, câu xin quyền, khoá tắt thu thập của Firebase.
6. [Fastfile](../fastlane/Fastfile) và [Gemfile](../Gemfile): lane `test`, `screenshots`, `build_unsigned`, `beta`, `release`.

**Bài tập:**

1. **Dùng API mà quên khai.** Thêm vào `Packages/CIKit/Sources/CIFeatures/JobDetail/LogExport.swift` một hàm đọc
   `FileManager.default.attributesOfItem(atPath:)[.modificationDate]`. Chạy
   `swift test --package-path Packages/CIKit --filter PrivacyManifestTests`: `sourceCodeUsesOnlyDeclaredAPICategories`
   đỏ cho `.app`, báo tên file và nhóm `NSPrivacyAccessedAPICategoryFileTimestamp`. Xoá hàm đi.
   Gợi ý: test quét chữ trong file `.swift` bằng regex, nên `CIFeatures` cũng tính là code của app.
2. **Khai báo thừa.** Thêm vào `CIAppWidget/PrivacyInfo.xcprivacy` một mục `NSPrivacyAccessedAPICategorySystemBootTime`
   với lý do `35F9.1`. Chạy lại `--filter PrivacyManifestTests`: test nào đỏ, thông báo nói gì? Trả lại.
   Gợi ý: có hai test khác nhau cùng bắt lỗi này; một cái so với `expectedReasons`, một cái so với code.
3. **Mã hoá.** Đổi `ITSAppUsesNonExemptEncryption` trong `Config/CIApp-Info.plist` thành `<true/>`: test nào đỏ
   trên Windows? Đẩy nhánh lên thì `PrivacyManifestBundleTests` trên CI có đỏ thêm không? Trả lại.
   Gợi ý: đọc `infoPlistDeclaresExemptEncryptionOnly` và test tương ứng trong `CIAppTests/PrivacyManifestBundleTests.swift`.
4. **Mở rộng: giả sử app thêm đăng nhập bằng email.** Thêm mục `NSPrivacyCollectedDataTypeEmailAddress` (Linked =
   true, Tracking = false, mục đích App Functionality) vào manifest của app. Chạy test: `appDeclaresFirebaseData`
   đỏ. Sửa test cho đúng ý mới (danh sách loại dữ liệu, điều kiện "không gắn danh tính"), rồi ghi ra nhãn App
   Privacy sẽ đổi thế nào. Trả lại khi xong.
   Gợi ý: `collectedDataUsesApprovedValues` vẫn phải xanh; bảng "Nhãn App Privacy" ở trên có mục "Data Linked to You".

**Tự kiểm tra:**

1. Required reason API là gì? App này dùng nhóm nào, với mã lý do nào, vì sao app cần hai mã còn widget một?
2. Vì sao app phải tự khai dữ liệu mà Google Analytics và FirebaseSessions thu thập?
3. Nhãn App Privacy trên App Store Connect có tự điền từ manifest không?
4. Lane nào chạy được không cần tài khoản trả phí? Lane nào cần, và cần những bí mật gì?
5. Vì sao bài này giữ CI bằng `xcodebuild` thay vì chuyển sang fastlane?

<details>
<summary>Gợi ý trả lời</summary>

1. API có thể dùng để nhận dạng máy; chỉ UserDefaults: `CA92.1` (dữ liệu riêng của app) và `1C8F.1` (App Group); widget chỉ đọc App Group.
2. Hai thư viện đó không có Privacy Manifest riêng.
3. Không: người phát hành tự trả lời, và phải khớp manifest.
4. `test`, `screenshots`, `build_unsigned` chỉ cần Mac; `beta`, `release` cần tài khoản trả phí, API key App Store Connect, Team ID, repo `match`.
5. CI đã tinh chỉnh từng bước (chia 2 máy, quay video, push giả lập); fastlane có giá trị thật ở phần ký và tải lên.

</details>
