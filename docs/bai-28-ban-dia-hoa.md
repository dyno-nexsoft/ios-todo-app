# Bài 28: Bản địa hoá nâng cao

[← Bài 27](bai-27-widget-tuong-tac.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 29 →](bai-29-toi-uu-theo-so-do.md)

App có hai ngôn ngữ: tiếng Việt (ngôn ngữ gốc, chuỗi viết thẳng trong code) và tiếng Anh (trong String
Catalog `CIApp/Resources/Localizable.xcstrings`). Dịch từng câu là phần dễ. Bài này làm phần khó hơn, những
chỗ "dịch đúng từng chữ mà vẫn sai":

| Vấn đề | Ví dụ sai | Cách làm đúng | Trong app |
| --- | --- | --- | --- |
| Số nhiều | "Based on the latest 1 jobs." | `variations` → `plural` trong String Catalog | 5 chuỗi có số |
| Định dạng theo vùng | "5 min, 34 sec" khi máy đang ở tiếng Việt; "86%" ghép tay ra "86%" cả ở Pháp (đúng phải là "86 %") | `FormatStyle` + `Locale` của View | `LocaleFormat` (module `CIFeatures`) |
| Bố cục phải sang trái (RTL) | Log terminal bị căn phải và lật dấu câu | `.leading`/`.trailing`, giữ chiều cho nội dung luôn trái sang phải | Màn Log, Log trực tiếp |
| Chữ dài hơn khi dịch | Nút bị cắt "Chạy l…" | Thử bằng ngôn ngữ giả gấp đôi độ dài | UI test chụp ảnh 41 |

Không thêm ngôn ngữ thứ ba: mọi thứ ở đây thử được với tiếng Việt và tiếng Anh, cộng vài tham số khởi động.

| Giao diện lật phải sang trái | Log vẫn trái sang phải | Chuỗi dài gấp đôi |
| :---: | :---: | :---: |
| <img src="screenshots/39-rtl-danh-sach-job.png" width="220"> | <img src="screenshots/40-rtl-log.png" width="220"> | <img src="screenshots/41-chuoi-dai-gap-doi.png" width="220"> |

## String Catalog

`Localizable.xcstrings` là file JSON (Xcode 15 trở lên), thay cho cặp file cũ `Localizable.strings` (câu thường)
và `Localizable.stringsdict` (số nhiều). Khi build, Xcode biên dịch nó lại thành đúng hai file cũ đó trong
`vi.lproj/` và `en.lproj/` của app, nên iOS đọc bản dịch như từ trước tới nay.

```json
"%@ · Lỗi": {                                  ← khoá: chính câu tiếng Việt trong code
  "extractionState": "manual",                 ← (chỉ có ở chuỗi của package, xem Chia module)
  "localizations": {
    "en": {
      "stringUnit": { "state": "translated", "value": "%@ · Failed" }
    }
  }
}
```

Câu có số đếm (như `"Tính trên %lld job gần nhất."`) không có `stringUnit` ngay dưới `"en"` mà có `variations`
cho từng dạng số nhiều, xem mục dưới.

- Khoá là câu tiếng Việt, với **chỗ điền giá trị** thay cho phần nội suy: `Text("Tính trên \(n) job gần nhất.")`
  có khoá `"Tính trên %lld job gần nhất."` (`Int` thành `%lld`, `String` thành `%@`, `Double` thành `%lf`).
- `state`: `new` (chưa dịch), `needs_review` (câu gốc đã đổi, cần xem lại), `translated`. Chỉ `translated` mới
  được kiểm tra trên CI coi là xong.
- Không có bản tiếng Việt riêng: thiếu bản dịch thì iOS hiện chính khoá, mà khoá đã là câu tiếng Việt.
- Chuỗi trong code package `CIKit` được thêm tay (`"extractionState": "manual"`), xem
  [Chia module](bai-21-chia-module.md#đa-ngôn-ngữ-trong-module).

Thêm hay sửa chuỗi trên Windows: sửa file JSON bằng script Python, ghi lại bằng
`json.dumps(data, ensure_ascii=False, indent=2, sort_keys=True) + "\n"` để giữ đúng định dạng hiện có (khoá xếp
theo thứ tự, chữ tiếng Việt không bị đổi thành `\uXXXX`), rồi chạy `python ci/check-translations.py`.

## Số nhiều

### Luật số nhiều khác nhau theo ngôn ngữ

Tiếng Việt không đổi danh từ theo số: "1 job", "5 job". Tiếng Anh thì đổi: "1 job", "5 jobs". Nhiều ngôn ngữ
còn phức tạp hơn. Unicode ghi luật của từng ngôn ngữ trong **CLDR** (Common Locale Data Repository), chia số
thành tối đa sáu **dạng** (category): `zero`, `one`, `two`, `few`, `many`, `other`.

| Ngôn ngữ | Các dạng (số nguyên) | Ví dụ |
| --- | --- | --- |
| Tiếng Việt, Nhật, Hàn, Trung | `other` | mọi số: "5 job" |
| Tiếng Anh, Đức | `one` (1), `other` | 1 job · 0 jobs · 2 jobs |
| Tiếng Pháp | `one` (0 và 1), `many` (1 000 000…), `other` | 0 tâche · 1 tâche · 2 tâches |
| Tiếng Nga | `one` (1, 21, 31…), `few` (2–4, 22–24…), `many` (0, 5–20…), `other` (số lẻ) | 1 задача · 2 задачи · 5 задач |
| Tiếng Ả Rập | đủ sáu dạng | |

Hai điều hay bị hiểu nhầm:

- `one` **không** có nghĩa "đúng số 1": trong tiếng Pháp, 0 cũng là `one`; trong tiếng Nga, 21 là `one`.
  Vì vậy đừng viết `if count == 1` trong code, hãy để Foundation chọn dạng theo luật của ngôn ngữ.
- `zero` không phải dạng "khi bằng 0" cho mọi ngôn ngữ: tiếng Anh không có dạng `zero` theo CLDR, 0 là `other`
  ("0 jobs"). String Catalog vẫn cho thêm nhánh `zero` (dùng riêng cho số 0) ở mọi ngôn ngữ, nhưng app này không
  dùng.

Tiếng Việt chỉ có `other`, nên chuỗi tiếng Việt không cần biến thể nào: khoá dùng được cho mọi số. Nếu bấm
"Vary by Plural" trên cột tiếng Việt trong Xcode, Xcode chỉ tạo đúng một nhánh `other`.

### Một số trong câu: variations

```json
"en" : {
  "variations" : {
    "plural" : {
      "one"   : { "stringUnit" : { "state" : "translated", "value" : "Based on the latest %lld job." } },
      "other" : { "stringUnit" : { "state" : "translated", "value" : "Based on the latest %lld jobs." } }
    }
  }
}
```

Mỗi nhánh là cả câu và giữ nguyên `%lld`. (Có thể viết "Based on the latest job." cho `one`, bỏ số đi; app này
giữ số ở mọi nhánh cho dễ kiểm tra tự động.) Code không đổi gì: vẫn là `Text("Tính trên \(n) job gần nhất.")`.

### Nhiều số trong một câu: substitutions

"Có 1 job đang chạy và 2 job đang chờ." có hai số, mỗi số cần dạng riêng ("1 job is running", "2 jobs are
queued"). Chuỗi chính gọi hai **substitution** bằng `%#@tên@`; mỗi substitution chọn dạng cho một tham số:

```json
"en" : {
  "stringUnit" : { "state" : "translated", "value" : "%#@running@ and %#@queued@." },
  "substitutions" : {
    "running" : {
      "argNum" : 1, "formatSpecifier" : "lld",
      "variations" : { "plural" : {
        "one"   : { "stringUnit" : { "state" : "translated", "value" : "%arg job is running" } },
        "other" : { "stringUnit" : { "state" : "translated", "value" : "%arg jobs are running" } }
      } }
    },
    "queued" : { "argNum" : 2, "formatSpecifier" : "lld", "variations" : { … } }
  }
}
```

- `argNum`: substitution thay cho tham số thứ mấy của câu gốc (số thứ nhất là số job đang chạy).
- `formatSpecifier`: kiểu của tham số đó, bỏ dấu `%` (`lld` cho `Int`).
- `%arg`: chỗ số được điền vào trong từng dạng.

### Các chuỗi đã chuyển

| Chuỗi | Ở đâu | Tiếng Anh |
| --- | --- | --- |
| `Tính trên %lld job gần nhất.` | chân mục Thống kê | latest 1 job / latest 100 jobs |
| `Dựa trên %lld dòng cuối của log.` | tóm tắt log bằng AI | last 1 line / last 80 lines |
| `Lưu danh sách job và log của %lld job xem gần nhất…` | Cài đặt, mục lưu offline (hiện app giữ 10 log, nên chỉ thấy dạng `other`) | the log of the 1 most recently viewed job / the logs of the 10 … jobs |
| `Số job: %lld` | VoiceOver đọc cột của biểu đồ theo ngày | 1 job / 3 jobs (trước đây "Jobs: 3") |
| `Có %lld job đang chạy và %lld job đang chờ.` | câu trả lời của Siri, Phím tắt (`JobSummaryAnswer`) | 1 job is running and 2 jobs are queued. (trước đây "Running jobs: 1. Queued jobs: 2.", cách viết né số nhiều) |

Không chuyển: `Đang chạy (%lld)`, `Hàng đợi (%lld)` (tiêu đề "Running (2)", không có danh từ đếm được đứng
sau số) và `Lần chạy #%lld` (số thứ tự, không phải số lượng).

## Định dạng theo vùng

### Đừng tự ghép số với đơn vị

Cùng một giá trị, mỗi vùng viết khác nhau. Kết quả thật của Foundation trên Windows (`swift test`):

| | vi_VN | en_US | fr_FR | ar_EG |
| --- | --- | --- | --- | --- |
| 1234,5 | 1.234,5 | 1,234.5 | 1 234,5 | ١٬٢٣٤٫٥ |
| 0,857 → phần trăm | 86% | 86% | 86 % | ٨٦٪ |
| 334 giây | 5 phút, 34 giây | 5 min, 34 sec | 5 min et 34 s | ٥ د ٣٤ ث |
| 14:04 hôm nay | 14:04 | 2:04 PM | 14:04 | ٢:٠٤ م |
| 25 phút trước | 25 phút trước | 25 minutes ago | il y a 25 minutes | قبل ٢٥ دقيقة |
| 5 400 000 byte | 5,4 MB | 5.4 MB | 5,4 Mo | ٥٫٤ م.ب |

Ghép tay `"\(minutes) phút"` hay `"\(percent)%"` sẽ sai ở ít nhất một cột. Foundation có sẵn dữ liệu của mọi
vùng (CLDR, qua thư viện ICU), chỉ cần gọi đúng `FormatStyle`:

| Dữ liệu | FormatStyle |
| --- | --- |
| Ngày giờ | `date.formatted(date: .abbreviated, time: .shortened)`, `.dateTime.weekday(.wide).day().month(.wide)` |
| Khoảng thời gian tới giờ hiện tại | `.relative(presentation: .named)` ("hôm qua", "25 phút trước") |
| Thời lượng | `Duration.seconds(334).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))` |
| Phần trăm | `0.857.formatted(.percent.precision(.fractionLength(0)))` |
| Dung lượng | `bytes.formatted(.byteCount(style: .file))` |
| Số | `Text(value, format: .number)` |

### Locale của View, không phải `Locale.current`

`date.formatted(...)` không có tham số dùng `Locale.current`: ngôn ngữ của máy (hoặc của riêng app, trong
Cài đặt → CI → Ngôn ngữ). SwiftUI còn có `@Environment(\.locale)`: mặc định trùng `Locale.current`, nhưng
Preview, snapshot test hay một màn hình có thể đặt khác bằng `.environment(\.locale, …)`.

- `Text(value, format: …)` tự dùng locale của View.
- Chuỗi định dạng sẵn rồi đưa vào `Text(verbatim:)` thì phải tự truyền locale vào.

Bài này đưa phần định dạng của app vào `LocaleFormat` (`Packages/CIKit/Sources/CIFeatures/Localization/`), mỗi
hàm nhận `locale` (và lịch, múi giờ khi cần) làm tham số:

```swift
@Environment(\.locale) private var locale

Text(verbatim: JobFormat.duration(average, locale: locale))          // "5 phút, 34 giây"
Text(verbatim: LocaleFormat.percent(stats.successRate, locale: locale)) // "86%", chưa có job thì "–"
Text("Đang xem dữ liệu lưu lúc \(LocaleFormat.savedTime(savedAt, now: .now, locale: locale))")
```

Nhờ vậy `LocaleFormatTests` (module `CIFeaturesTests`) truyền `Locale(identifier: "vi_VN")`, `"en_US"`, lịch và
múi giờ cố định, chạy được trên Windows và cho cùng kết quả ở mọi máy. Có một test về múi giờ: 23:30 ngày 14
ở UTC đã là 6:30 sáng ngày 15 ở Việt Nam, nên "lưu hôm nay hay hôm trước" phụ thuộc múi giờ, không chỉ ngày.

`Date.RelativeFormatStyle` luôn so với giờ thật của máy; kiểu so với một mốc tuỳ chọn
(`Date.AnchoredRelativeFormatStyle`) cần iOS 18, còn `RelativeDateTimeFormatter` thì Foundation trên
Windows/Linux không có. `LocaleFormat.relative` dời ngày đi đúng độ lệch so với `now`, nên test vẫn truyền được
`now` cố định.

### Foundation trên Windows/Linux khác Apple một chút

Cả hai dùng CLDR, nhưng bản dữ liệu và vài quy tắc riêng khác nhau. Đã gặp:

- Tiếng Anh dùng khoảng trắng hẹp không ngắt (U+202F) trước "PM", tiếng Pháp trước "%" và "Mo".
- ICU ghi "12 kB", Apple quen ghi "12 KB".
- Tiếng Việt trên Windows ghi giờ "6:30" và đặt giờ trước ngày ("14:05 11 thg 12, 2026"); bản CLDR khác có
  thể ghi "06:30" hay "11 thg 12, 2026, 14:05".

Nên `LocaleFormatTests` đổi mọi khoảng trắng về dấu cách thường trước khi so, chỉ so cả chuỗi ở chỗ quy tắc chắc
chắn giống nhau ("86%", "14:04", "25 minutes ago"), còn lại kiểm tra phần cốt lõi (số, tên đơn vị, dấu thập
phân). Các test này chạy cả trên Windows/Linux (`swift test`) lẫn iPhone Simulator (máy flows trên CI), nên
mọi khác biệt sẽ lộ ra ở một trong hai nơi.

## Bố cục phải sang trái (RTL)

Tiếng Ả Rập, Do Thái, Ba Tư, Urdu viết từ phải sang trái, và **cả giao diện** lật theo: nút quay lại ở bên phải,
icon đứng sau chữ, thanh tab bắt đầu từ bên phải.

### Tự lật, không cần làm gì

- `HStack`, `.leading`/`.trailing` (alignment, padding, `frame(alignment:)`), `List`, `NavigationStack`,
  `TabView`: SwiftUI hiểu "leading" là phía bắt đầu đọc, bên trái hay bên phải tuỳ ngôn ngữ.
- SF Symbols có hướng như `chevron.forward`, `arrow.forward` (Apple vẽ sẵn bản lật). Dùng `.forward`/`.backward`
  thay cho `.right`/`.left` khi ý là "tiếp theo"/"quay lại".
- Chữ tiếng Việt, tiếng Anh nằm giữa giao diện RTL vẫn đọc trái sang phải (thuật toán hai chiều của Unicode).

### Phải tự sửa

| Chỗ | Vì sao | Sửa |
| --- | --- | --- |
| `.padding(.left, …)`, `EdgeInsets(left:…)`, `.offset(x:)`, `alignment: .left` | vị trí tuyệt đối, không lật | `.leading`/`.trailing`; với offset thì nhân dấu theo `layoutDirection` |
| Ảnh tự vẽ có hướng (mũi tên trong Assets) | ảnh không tự lật | `.flipsForRightToLeftLayoutDirection(true)` trên `Image`, hoặc đặt thuộc tính Direction của ảnh trong Assets |
| Nội dung luôn trái sang phải: log, code, đường dẫn, số điện thoại | lật thì đọc sai | `.environment(\.layoutDirection, .leftToRight)` cho riêng phần đó |
| Biểu đồ có trục thời gian | tuỳ ý đồ: thời gian chạy từ phải sang trái là tự nhiên với người đọc RTL | xem ảnh RTL rồi quyết định; muốn giữ trái sang phải thì ép như log |

Rà cả app: không có `.left`/`.right`, padding hay offset cứng, ảnh tự vẽ có hướng. SF Symbol trong app phần lớn
không có hướng (`arrow.clockwise`, `arrow.down.to.line`, `chevron.up.chevron.down`…). Ngoại lệ thêm sau lần rà này: mũi tên
`arrow.up.forward` cạnh các link mở ra ngoài trong Cài đặt có hướng. Tên có chữ "forward" (thay vì "right") là
cách SF Symbols đánh dấu ký hiệu đổi theo chiều đọc, nhưng app chưa chụp ảnh RTL của trang Cài đặt để kiểm. Chỉ một chỗ phải sửa: **log**.
Log là chữ của terminal (lệnh, đường dẫn, mã lỗi), nên `LogView` và `LiveLogSection` giữ chiều trái sang phải
cho cột dòng log, kể cả khi giao diện lật.

### Thử RTL mà không cần dịch sang tiếng Ả Rập

Hai tham số khởi động ép giao diện lật với ngôn ngữ hiện có (trong Xcode: Edit Scheme → Run → Options → App
Language → **Right-to-Left Pseudolanguage**):

```
-AppleTextDirection YES -NSForceRightToLeftWritingDirection YES
```

`CIAppUITests/LocalizationLayoutTests.swift` mở app với hai tham số này, kiểm tra tab "Job" (tab đầu tiên) nằm
**bên phải** tab "Cài đặt", rồi chụp danh sách job (ảnh 39) và log (ảnh 40). Test chỉ đo được vị trí thanh tab;
từng dòng có lật đúng không thì phải nhìn ảnh.

## Ngôn ngữ giả (pseudolanguage)

Bản dịch thường dài hơn tiếng Anh 30–40% (tiếng Đức, tiếng Phần Lan), tiếng Việt cũng dài hơn tiếng Anh ở nhiều
chỗ. Muốn biết chỗ nào bị cắt chữ mà chưa có bản dịch thật, iOS có các **ngôn ngữ giả**: biến mọi chuỗi tra
trong String Catalog theo một quy tắc, ngay lúc chạy.

| Trong Xcode (App Language) | Tham số khởi động | Làm gì | Tìm ra |
| --- | --- | --- | --- |
| Double-Length Pseudolanguage | `-NSDoubleLocalizedStrings YES` | lặp mỗi chuỗi hai lần | chữ bị cắt, nút tràn, dòng không xuống được |
| Accented Pseudolanguage | `-NSAccentuateLocalizedStrings YES` | thêm dấu vào mọi chữ cái | chữ có dấu bị cắt phần trên/dưới |
| Bounded String Pseudolanguage | `-NSSurroundLocalizedStrings YES` | bọc chuỗi trong dấu ngoặc | chuỗi bị cắt mất đầu hay cuối |
| Right-to-Left Pseudolanguage | `-AppleTextDirection YES -NSForceRightToLeftWritingDirection YES` | lật bố cục | xem phần trên |
| (Options → Show Non-Localized Strings) | `-NSShowNonLocalizedStrings YES` | chuỗi chưa dịch hiện IN HOA và ghi log | quên dịch |

Chỉ chuỗi đi qua bản dịch mới bị biến đổi: dữ liệu từ máy chủ (`Text(verbatim:)`, tên job, log) giữ nguyên. Đó
cũng là cách nhận ra chuỗi nào **quên** đưa vào catalog.

`LocalizationLayoutTests.testDoubleLengthPseudolanguage` mở chi tiết job lỗi với `-NSDoubleLocalizedStrings YES`,
kiểm tra nhãn nút "Xem log" đã dài ra (tham số có tác dụng) và chụp ảnh 41. Test tìm mọi phần tử bằng
accessibility identifier: chữ trên màn hình đã bị nhân đôi nên không tìm theo chữ được.

## Kiểm tra bản dịch trên CI

| Kiểm tra gì | Ở đâu | Chạy trên |
| --- | --- | --- |
| Mọi chuỗi có bản tiếng Anh `translated`, ở **mọi nhánh** (dạng số nhiều, thiết bị, substitution); chỗ điền giá trị khớp câu gốc ở mọi nhánh; đủ dạng số nhiều tiếng Anh cần (`one`, `other`), tên dạng đúng CLDR; substitution có `%arg`, `argNum` và `formatSpecifier` khớp tham số của câu gốc | `ci/check-translations.py` | lint.yml (Linux, vài giây); trên máy: `python ci/check-translations.py` |
| Chính script trên (23 test với catalog mẫu nhỏ, cộng 1 test chạy trên catalog thật của app) | `ci/test-check-translations.py` | trên máy: `python ci/test-check-translations.py` |
| Định dạng theo vùng với `Locale` cố định | `CIFeaturesTests/LocaleFormatTests.swift` | `swift test` (Windows, Linux) và iPhone Simulator |
| Bản dịch thật sự được build vào app, dạng số nhiều chọn đúng (`String(localized:)` với 0, 1, 3, 100) | `CIAppTests/LocalizationTests.swift` | máy flows trên CI (macOS) |
| Giao diện tiếng Anh, RTL, chuỗi gấp đôi | ảnh 10–12 (`ScreenshotTests`), 39–41 (`LocalizationLayoutTests`) | máy screenshots, máy flows |

Chỉ CI macOS kiểm chứng được: Xcode có biên dịch được `variations`/`substitutions` thành `.stringsdict` không,
Foundation của Apple có chọn đúng dạng không, giao diện lật có đúng không.

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [Localizable.xcstrings](../CIApp/Resources/Localizable.xcstrings): tìm `"Tính trên %lld job gần nhất."` (một số) và `"Có %lld job đang chạy và %lld job đang chờ."` (substitutions).
2. [check-translations.py](../ci/check-translations.py): `REQUIRED_PLURALS`, `placeholders`, `check_entry`; script nhận đường dẫn catalog làm tham số thứ nhất.
3. [LocaleFormat.swift](../Packages/CIKit/Sources/CIFeatures/Localization/LocaleFormat.swift): mỗi hàm nhận `locale`; `relative` dời ngày để test truyền được `now`.
4. [LocaleFormatTests.swift](../Packages/CIKit/Tests/CIFeaturesTests/LocaleFormatTests.swift): `normalized`, `percentFollowsRegionRules`, `sameDayDependsOnTimeZone`.
5. [LogView.swift](../CIApp/Features/JobDetail/LogView.swift): `.environment(\.layoutDirection, .leftToRight)` cho cột log.
6. [LocalizationLayoutTests.swift](../CIAppUITests/LocalizationLayoutTests.swift): tham số khởi động RTL và chuỗi gấp đôi, ảnh 39–41.
7. [LocalizationTests.swift](../CIAppTests/LocalizationTests.swift): `pluralizesStatsFooter`, `pluralizesEachNumberSeparately` (chạy trên CI macOS).

**Bài tập:**

1. *Làm hỏng String Catalog (trên bản sao).* Chép `CIApp/Resources/Localizable.xcstrings` ra một file tạm, trong bản sao
   xoá nhánh `"one"` của `"Tính trên %lld job gần nhất."`, rồi chạy `python ci/check-translations.py <file tạm>`. Làm lại
   với nhánh `"other"` đổi `%lld` thành `%@`. Mỗi lần script báo lỗi gì?
   Gợi ý: hai lỗi khác loại: thiếu dạng số nhiều tiếng Anh cần, và chỗ điền giá trị không khớp câu gốc.
2. *Tự ghép phần trăm.* Trong `LocaleFormat.percent`, thay dòng `return ratio.formatted(...)` bằng
   `return "\(Int((ratio * 100).rounded()))%"`. Chạy `swift test --package-path Packages/CIKit --filter LocaleFormatTests`:
   test nào đỏ, test nào vẫn xanh? Hoàn tác.
   Gợi ý: tiếng Việt và tiếng Anh vẫn đúng "86%"; chỉ hai test thử vùng khác bắt được: `percentFollowsRegionRules`
   (tiếng Pháp "86 %") và `arabicUsesItsOwnDigits` (chữ số Ả Rập).
3. *Mở rộng test.* Thêm vào `LocaleFormatTests` một test cho `LocaleFormat.duration(334, locale: Locale(identifier: "fr_FR"))`
   và `LocaleFormat.byteCount(5_400_000, locale: Locale(identifier: "fr_FR"))`, chạy lệnh ở bài 2.
   Gợi ý: so sau `normalized(...)`, và chỉ kiểm tra phần cốt lõi (`contains("34")`, `contains("Mo")`) như các test có sẵn,
   vì bản CLDR trên Windows và trên Apple có thể khác nhau ở khoảng trắng.
4. *Xem RTL trên CI.* Xoá dòng `.environment(\.layoutDirection, .leftToRight)` trong `LogView.swift`, đẩy nhánh lên. So ảnh
   `40-rtl-log.png` với bản trên `main`. Có test nào đỏ không? Hoàn tác.
   Gợi ý: `testRightToLeftLayout` chỉ đo vị trí thanh tab, nên không đỏ; lỗi này chỉ lộ ra khi nhìn ảnh.

**Tự kiểm tra:**

1. Vì sao không nên viết `if count == 1` để chọn "job"/"jobs"? Dạng `one` trong tiếng Pháp gồm những số nào?
2. Khi nào dùng `variations` → `plural`, khi nào cần `substitutions`?
3. Vì sao `LocaleFormat` nhận `locale` làm tham số thay vì dùng `Locale.current`?
4. Phần nào của giao diện phải giữ trái sang phải khi giao diện lật, và vì sao?
5. Vì sao `testDoubleLengthPseudolanguage` tìm phần tử bằng accessibility identifier chứ không bằng chữ?
