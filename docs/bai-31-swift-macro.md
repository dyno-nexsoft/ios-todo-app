# Bài 31: Tự viết Swift macro

[← Bài 30](bai-30-khoi-phuc-trang-thai.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 32 →](bai-32-server-sent-events.md)

Trước bài này, địa chỉ mã nguồn trong `AppConfig` được viết như sau:

```swift
public static let sourceCodeURL = URL(string: "https://github.com/dyno-nexsoft/ios-todo-app")!
```

`URL(string:)` trả về `URL?` (chuỗi có thể không phải URL), nên phải thêm `!`. Gõ sai địa chỉ thì trình biên
dịch không báo gì, và app crash ở dấu `!` lúc mở màn Cài đặt. Bài này viết macro `#URL` để **trình biên dịch
kiểm tra chuỗi** và trả về `URL` không optional:

```swift
public static let sourceCodeURL = #URL("https://github.com/dyno-nexsoft/ios-todo-app")
```

Gõ sai (thiếu `https://`, có khoảng trắng, dùng `\(…)`) là lỗi đỏ tiếng Việt ngay tại dòng đó, trong Xcode cũng
như khi chạy `swift build` trên Windows.

## Macro là gì

Macro là **code chạy lúc biên dịch**. Trình biên dịch gặp `#URL("…")` thì gửi đoạn code đó (dạng cây cú pháp)
cho macro, macro trả về đoạn code mới, và trình biên dịch dùng đoạn code mới thay vào chỗ đó rồi biên dịch như
code bình thường. Với `#URL`, kết quả là:

```swift
Foundation.URL(string: "https://github.com/dyno-nexsoft/ios-todo-app")!
```

So với các thứ quen thuộc:

- **Khác hàm**: hàm chạy lúc app chạy, trên iPhone. Macro chạy một lần lúc biên dịch, trên máy build (Mac của
  CI, máy Windows), và không có mặt trong app.
- **Khác macro của C** (`#define`): C thay chữ, không hiểu code. Swift macro làm việc trên cây cú pháp, và code
  nó sinh ra được kiểm tra kiểu như code viết tay: sinh sai thì vẫn là lỗi biên dịch, không thành code lạ.
- **Chỉ thêm, không sửa**: macro chỉ thay chính chỗ gọi nó (hoặc thêm khai báo vào chỗ nó được gắn), không sửa
  hay xoá code khác trong file.

App đã dùng nhiều macro của Apple từ các bài trước: `#Preview`, `@Observable`, `@Model` (SwiftData),
`#expect`, `#require`, `@Test` (Swift Testing), `@Generable` (Foundation Models). Bài này viết một cái của mình.

### Các loại macro

| Loại | Viết | Sinh ra | Ví dụ |
| --- | --- | --- | --- |
| `@freestanding(expression)` | `#tên(...)` đứng một mình | một biểu thức có giá trị | `#URL`, `#expect`, `#require` |
| `@freestanding(declaration)` | `#tên(...)` đứng một mình | khai báo mới (struct, hàm…) | `#Preview` |
| `@attached(peer)` | `@tên` gắn vào khai báo | khai báo mới cạnh khai báo đó | `@Test` (sinh hàm đăng ký test) |
| `@attached(member)` | `@tên` gắn vào kiểu | thành viên mới trong kiểu | `@Observable`, `@Model` |
| `@attached(memberAttribute)` | `@tên` gắn vào kiểu | gắn thêm attribute cho từng thành viên | `@Observable` |
| `@attached(accessor)` | `@tên` gắn vào thuộc tính | `get`/`set` cho thuộc tính | thuộc tính của `@Observable` |
| `@attached(extension)` | `@tên` gắn vào kiểu | `extension`, thêm protocol | `@Observable` (thêm `Observable`) |
| `@attached(body)` | `@tên` gắn vào hàm | thân hàm | ít gặp (từ Swift 6.0) |

Một macro có thể thuộc nhiều loại cùng lúc: `@Observable` vừa là member, memberAttribute vừa là extension.
**Freestanding expression** là loại dễ học nhất: vào là một biểu thức, ra là một biểu thức.

## Cấu trúc trong repo

```
Packages/CIKit/
  Sources/CIMacrosPlugin/   ← target .macro: phần cài đặt (URLMacro), dùng swift-syntax. Build cho MÁY BUILD,
                              chạy thành tiến trình riêng khi trình biên dịch gặp #URL. Không nằm trong app.
  Sources/CIMacros/         ← target thường: phần khai báo `public macro URL(...)`, nối với cài đặt bằng
                              #externalMacro. Code khác `import CIMacros` rồi gọi #URL.
  Tests/CIMacrosTests/      ← test của macro (assertMacroExpansion), chỉ chạy bằng swift test
```

```
swift-syntax (thư viện ngoài)
     ▲
CIMacrosPlugin (macro, chạy trên máy build)
     ▲  #externalMacro(module: "CIMacrosPlugin", type: "URLMacro")
CIMacros (khai báo) ◄── CIShared ◄── CIModels ◄── … (xem docs/bai-21-chia-module.md)
```

Khai báo macro (`Sources/CIMacros/URL.swift`) chỉ có tên, tham số và kiểu trả về:

```swift
@freestanding(expression)
public macro URL(_ string: String) -> URL = #externalMacro(module: "CIMacrosPlugin", type: "URLMacro")
```

Trong `Package.swift`, target macro khai báo bằng `.macro` (cần `import CompilerPluginSupport`), và target khai
báo phụ thuộc vào nó:

```swift
.macro(name: "CIMacrosPlugin", dependencies: [
    .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
    .product(name: "SwiftSyntaxMacros", package: "swift-syntax"), …
]),
.target(name: "CIMacros", dependencies: ["CIMacrosPlugin"]),
.target(name: "CIShared", dependencies: ["CIMacros"]),
```

Tách hai target vì hai phần chạy ở hai nơi: `CIMacrosPlugin` (và swift-syntax, khá lớn) build cho máy build và
chạy lúc biên dịch; `CIMacros` build cho iPhone cùng app nhưng không có code nào chạy, chỉ có khai báo.

Điểm vào của plugin (`CIMacrosPlugin.swift`) liệt kê các macro nó có:

```swift
@main
struct CIMacrosPlugin: CompilerPlugin {
    let providingMacros: [any Macro.Type] = [URLMacro.self]
}
```

## Cây cú pháp (AST) và swift-syntax

Trình biên dịch không đưa cho macro chuỗi chữ `#URL("https://a.b")`, mà đưa **cây cú pháp** (AST, abstract
syntax tree) của nó, dưới dạng các kiểu của thư viện [swift-syntax](https://github.com/swiftlang/swift-syntax):

```
MacroExpansionExprSyntax          #URL("https://a.b")
├─ macroName: "URL"
└─ arguments: LabeledExprListSyntax
   └─ LabeledExprSyntax
      └─ expression: StringLiteralExprSyntax          "https://a.b"
         └─ segments
            └─ StringSegmentSyntax: "https://a.b"
```

Chuỗi có `\(host)` thì trong `segments` có thêm `ExpressionSegmentSyntax`. Phần chính của `URLMacro`:

```swift
guard let literal = argument.as(StringLiteralExprSyntax.self) else { … lỗi: không phải chuỗi viết sẵn }
if literal.segments.contains(where: { $0.is(ExpressionSegmentSyntax.self) }) { … lỗi: có \(…) }
guard let text = literal.representedLiteralValue else { … }   // giá trị thật của chuỗi
// kiểm tra text rồi trả về code mới:
return "Foundation.URL(string: \(literal.trimmed))!"
```

Code trả về viết như chuỗi nhưng kiểu là `ExprSyntax`: swift-syntax đọc nó thành cây cú pháp. `\(literal.trimmed)`
chèn nguyên cây của chuỗi gốc (bỏ khoảng trắng xung quanh), nên chuỗi thô `#"…"#` vẫn giữ cách viết.
`Foundation.URL` ghi rõ module để không nhầm với kiểu khác tên `URL` ở nơi dùng macro.

**Xem code macro sinh ra**: trong Xcode, chuột phải vào `#URL` → *Expand Macro*. Với `swift build`, mỗi lần mở
rộng được ghi thành file trong `.build/out/Intermediates.noindex/swift-generated-sources/`, ví dụ file
`@__swiftmacro_8CIShared0020AppConfigswift_…URLfMf_.swift` chứa đúng một dòng
`Foundation.URL(string: "https://github.com/dyno-nexsoft/ios-todo-app")!`.

### Kiểm tra URL bằng gì

`URLMacro.check` dùng `URL(string: text, encodingInvalidCharacters: false)`: chuỗi có ký tự không được phép
trong URL (khoảng trắng, chữ có dấu…) bị coi là sai. Mặc định từ iOS 17, `URL(string:)` tự mã hoá các ký tự đó
(khoảng trắng thành `%20`) thay vì trả `nil`; kiểm tra chặt hơn lúc biên dịch nghĩa là chuỗi đã qua được thì
`URL(string:)` lúc app chạy cũng chắc chắn không `nil`, nên dấu `!` trong code sinh ra không bao giờ crash.

Thêm hai điều kiện: phải có scheme (`https:`, `ciapp:`…), và URL `http`/`https` phải có tên máy.

**Giới hạn**: macro chỉ kiểm tra cú pháp. `"ci.local:8443"` là URL hợp lệ với scheme `ci.local` (scheme được có
dấu chấm, như `com.example.app:` của app khác), nên quên `https://` mà có cổng thì macro không bắt được. Macro
cũng không biết địa chỉ có tồn tại hay không: nó không được dùng mạng (xem phần sandbox).

## Báo lỗi biên dịch (Diagnostic)

Macro báo lỗi bằng cách ném `DiagnosticsError` chứa các `Diagnostic`. Mỗi `Diagnostic` gồm: nút cú pháp bị lỗi
(trình biên dịch dùng nó để chỉ đúng dòng, cột), lời nhắn (`DiagnosticMessage`: chữ, mã lỗi, mức độ) và có thể
kèm đề xuất sửa (`FixIt`).

| Viết | Lỗi |
| --- | --- |
| `#URL(address)` | #URL chỉ nhận một chuỗi viết sẵn trong code (string literal)… |
| `#URL("https://\(host)")` | #URL không nhận chuỗi có \\(…): nội dung chỉ biết lúc app chạy… |
| `#URL("")` | #URL nhận chuỗi rỗng… |
| `#URL("https://ci local")` | "https://ci local" không phải URL hợp lệ… |
| `#URL("github.com/x")` | "github.com/x" thiếu scheme ở đầu (ví dụ https://)… kèm đề xuất **Thêm "https://" vào đầu** |
| `#URL("https:///jobs")` | "https:///jobs" thiếu tên máy chủ sau "//". |

Thử thật bằng `swift build` trên Windows (file thử, đã xoá), lỗi hiện ra như lỗi biên dịch thường:

```
ZZMacroProbe.swift:2:19: error: "github.com/dyno-nexsoft" thiếu scheme ở đầu (ví dụ https://): URL không có scheme là đường dẫn tương đối, không mở được. (from macro 'URL')
  |                   `- note: Thêm "https://" vào đầu
```

Trong Xcode, đề xuất sửa hiện thành nút *Fix* cạnh lỗi.

Mỗi lỗi có **mã** (`MessageID(domain: "CIMacros.URL", id: "missingScheme")`) ngoài câu chữ: test kiểm tra mã
lẫn câu chữ, sau này sửa câu chữ thì test chỉ ra chỗ cần sửa theo.

## Sandbox: macro được làm gì

Macro chạy thành **tiến trình riêng** (plugin) mà trình biên dịch mở ra, không chạy bên trong trình biên dịch:
macro lỗi hay crash thì chỉ thành lỗi biên dịch. Trên macOS, tiến trình này chạy trong **sandbox**: không đọc
ghi file, không dùng mạng. Macro chỉ thấy đúng đoạn cú pháp nó được gọi (không thấy file khác, không biết kiểu
của biến), và với cùng đầu vào phải luôn trả cùng kết quả. Vì vậy:

- `#URL` chỉ kiểm tra được chuỗi **viết sẵn**: `#URL(address)` không biết `address` chứa gì.
- Không thể làm macro "kiểm tra URL có mở được không" (cần mạng) hay "đọc file cấu hình" (cần đọc file).
- `Foundation` mà macro dùng là Foundation của **máy build** (Apple trên Mac, bản mã nguồn mở trên
  Windows/Linux), không phải của iPhone. Hai bên đọc URL gần giống nhau; kiểm tra chặt (`encodingInvalidCharacters:
  false`) để khác biệt nhỏ không thành crash.

## Test macro

Không cần trình biên dịch thật: `assertMacroExpansion` đọc đoạn code mẫu thành cây cú pháp, gọi thẳng
`URLMacro.expansion`, rồi so code sinh ra và danh sách lỗi với mong đợi. Thư viện có hai bản:

- `SwiftSyntaxMacrosTestSupport`: báo sai qua XCTest (`XCTFail`).
- `SwiftSyntaxMacrosGenericTestSupport`: không gắn với thư viện test nào, nhận `failureHandler`. Repo dùng bản
  này với **Swift Testing** như mọi test khác của package: `failureHandler` gọi `Issue.record`.

```swift
@Test func suggestsHTTPSWhenSchemeIsMissing() {
    let source = #"#URL("github.com/dyno-nexsoft")"#
    assertExpansion(
        source,
        expandedSource: source,               // lỗi thì không mở rộng: code giữ nguyên
        diagnostics: [error(.missingScheme("github.com/dyno-nexsoft"),
                            fixIts: [FixItSpec(message: "Thêm \"https://\" vào đầu")])],
        fixedSource: #"#URL("https://github.com/dyno-nexsoft")"#)   // áp dụng đề xuất sửa thì ra thế này
}
```

`Tests/CIMacrosTests/URLMacroTests.swift` có 14 test: mở rộng đúng (https, `ciapp://`, chuỗi thô), từng lỗi ở
bảng trên (đúng dòng, cột, mã, câu chữ), đề xuất sửa, hàm kiểm tra với nhiều chuỗi hơn, giới hạn
`"ci.local:8443"`, và một test gọi `#URL` thật (qua trình biên dịch và tiến trình plugin) để chắc kết quả bằng
`URL(string:)` của Foundation.

Test của macro **chỉ chạy bằng `swift test`** (Windows và job Lint trên Linux), không có trong scheme Xcode:
target test phụ thuộc target macro, mà target macro chỉ build cho máy build, không build cho iPhone Simulator.
Các test khác của package (đã đổi sang `#URL`) vẫn chạy cả trên Simulator.

## Dùng ở đâu, không dùng ở đâu

Đã đổi sang `#URL`:

- `CIShared/AppConfig.swift`: `sourceCodeURL` (nút "Mã nguồn trên GitHub" trong Cài đặt) và `privacyPolicyURL`
  (nút "Chính sách quyền riêng tư", thêm ở Bài 25).
- Test của package: `DeepLinkTests` (2 chỗ), `OfflineCacheTests` (5 chỗ), `ServerQRCodeTests` (1 chỗ). Trước
  đó là `try #require(URL(string: "…"))`: giờ hàm test không cần `throws`, và gõ sai URL mẫu là lỗi biên dịch
  thay vì test đỏ lúc chạy.

Giữ `URL(string:)`:

- Địa chỉ người dùng gõ, đọc từ mã QR, từ `UserDefaults`, từ máy chủ: chỉ biết lúc app chạy, phải xử lý `nil`.
- `URL(string: UIApplication.openSettingsURLString)!` trong `SettingsView`: hằng của UIKit, không phải chuỗi
  viết sẵn, macro không đọc được giá trị (macro chỉ thấy cú pháp `UIApplication.openSettingsURLString`).
- Chuỗi có `\(…)` như `"https://\(host)/api/v1"` trong `HTTPCIClientTests`, và các test kiểm tra chuỗi lạ
  (`rejectsInvalidLinks`) vì chúng cố ý thử cả chuỗi mà `URL(string:)` có thể trả `nil`.
- `CIAppTests/OfflineSwiftDataTests.swift`: target này không khai báo module nào của CIKit (lấy code từ app qua
  bundle loader, xem [Chia module](bai-21-chia-module.md#package-nội-bộ-trong-xcodegen)), không đáng thêm phụ thuộc
  cho một dòng.

Muốn gọi `#URL` trực tiếp trong code của app (`CIApp/`) thì thêm product vào target app trong `project.yml`:

```yaml
- package: CIKit
  product: CIMacros
```

rồi `import CIMacros`. Hiện chưa cần: app chỉ đọc `AppConfig.sourceCodeURL` và `AppConfig.privacyPolicyURL`. App, widget và UI test vẫn build
macro (vì `CIShared` dùng nó) mà **không phải sửa `project.yml`**: Xcode tự build `CIMacrosPlugin` cho máy Mac
khi build `CIShared`, giống như khi dùng một package bên ngoài có macro: chỉ khai báo product thư viện, target
macro đi kèm được build theo.

## Cái giá

### Thời gian build

swift-syntax là thư viện lớn: các module mà macro và test của nó dùng có khoảng 250 file, gần 180 000 dòng Swift
(phần lớn là code sinh tự động trong module `SwiftSyntax`). Có macro là mọi máy build phải build chúng:

| `swift build --build-tests`, thư mục `.build` trống (swift-syntax đã có trong cache git) | Trước bài này | Có macro |
| --- | ---: | ---: |
| Windows, Intel Core thế hệ 12, 16 luồng, Swift 6.4.3, debug | 52 s | 62 s |
| Cùng máy, giới hạn 4 luồng (`-j 4`, máy Linux của GitHub Actions có 4 nhân) | 64 s | 147 s |
| Build lại khi không sửa gì | | 4 s |

swift-syntax có nhiều module build song song được, nên máy nhiều nhân gần như không thấy (thêm 10 giây), còn máy
4 nhân chậm hẳn (thêm gần 1,5 phút). Thư mục `.build` cũng lớn gấp đôi (443 MB → 875 MB).

Lần đầu tiên trên một máy còn phải tải swift-syntax (`git clone` khoảng 80 000 object, vài chục giây tuỳ mạng);
SwiftPM giữ bản tải trong cache chung, các lần sau không tải lại. Sau khi đã build, sửa code app không build lại
swift-syntax.

**Bản build sẵn (prebuilt)**: từ Swift 6.2 (Xcode 26), SwiftPM và Xcode có thể tải swift-syntax đã build sẵn
thay vì biên dịch, nhưng chỉ cho từng cặp phiên bản swift-syntax + trình biên dịch mà swift.org đã đăng
(`https://download.swift.org/prebuilts/swift-syntax/<phiên bản>/<trình biên dịch>-<nền tảng>.json`). Kiểm tra
ngày 15/12/2026: có bản cho Swift 6.3/6.3.1 với swift-syntax 602.0.0 và 603.0.0 (Linux, Windows); **chưa có bản
nào cho Swift 6.4.x**. Trên máy Windows, SwiftPM 6.4.3 có hỏi
(`info: Prebuilt swift-6.4.3-RELEASE-windows_x86_64.json: badResponseStatusCode(404)`) rồi tự build từ mã nguồn;
job Lint dùng `swift:6.4.3-noble` cũng sẽ như vậy.
Với Xcode, theo diễn đàn của Apple, Xcode 26.6 dùng bản build sẵn cho swift-syntax 603.0.2, lý do repo ghim
đúng bản này; Xcode trên máy CI có dùng hay không thì xem log build (có dòng biên dịch `SwiftSyntax` là không).

### Phải tin macro trong Xcode

Macro là code chạy trên máy build lúc biên dịch, nên Xcode không chạy macro của package khi người dùng chưa
đồng ý: lần đầu build, Xcode hiện lỗi *"Macro "…" from package "…" must be enabled before it can be used"* kèm
nút **Trust & Enable**. Bấm xong, Xcode ghi lại (trong `~/Library/org.swift.swiftpm/security/macros.json`, theo
tên package, tên target macro và "dấu vân tay" là commit của package) và không hỏi lại tới khi package đổi phiên bản.

Trên CI không có ai bấm, nên lệnh `xcodebuild` thêm cờ:

```bash
xcodebuild build-for-testing … -skipMacroValidation
```

(hoặc đặt cho cả máy: `defaults write com.apple.dt.Xcode IDESkipMacroFingerprintValidation -bool YES`). Tài liệu và
diễn đàn chỉ nói rõ yêu cầu này cho macro của package **tải từ xa**; chưa có nguồn nói rõ macro của package
**local** (`path:` trong repo, như `CIKit`) có bị hỏi hay không, nên repo thêm cờ cho chắc: không cần thì cờ
không làm gì. Lane `test`, `build_unsigned` và `beta` của [fastlane](bai-25-phat-hanh.md) cũng truyền cờ này.

Bỏ qua bước tin là an toàn ở đây vì macro nằm ngay trong repo, được review cùng Pull Request. Với macro của
package bên ngoài, cờ này nghĩa là chạy code của người khác trên máy build mà không hỏi: chỉ dùng khi đã ghim
phiên bản và tin package đó.

### Những cái giá khác

- **Thêm một thư viện ngoài** (swift-syntax) phải ghim và nâng phiên bản. `Package.swift` ghim
  `exact: "603.0.2"`; `Packages/CIKit/Package.resolved` được commit để `swift test` (Windows, Linux) dùng đúng
  commit đó. Xcode không đọc file này (nó dùng `Package.resolved` trong `CIApp.xcodeproj`, file này không được
  commit, giống với Firebase), nên với Xcode, `exact:` mới là thứ ghim phiên bản.
- **Khó đọc hơn hàm**: người đọc phải biết `#URL` sinh ra gì. Viết macro khi lợi ích rõ (bắt lỗi lúc biên dịch,
  bớt code lặp lại nhiều), không phải cho mọi việc một hàm làm được.
- **Test macro không chạy trên Simulator** (xem trên).

## Lệnh chạy

```powershell
swift test --package-path Packages/CIKit --filter CIMacrosTests
swift test --package-path Packages/CIKit
```

Xem thêm: [Chia module](bai-21-chia-module.md), [Chạy unit test trên Windows](test-tren-windows.md),
[WWDC23: Write Swift macros](https://developer.apple.com/videos/play/wwdc2023/10166/),
[WWDC23: Expand on Swift macros](https://developer.apple.com/videos/play/wwdc2023/10167/).

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [URL.swift](../Packages/CIKit/Sources/CIMacros/URL.swift): khai báo `@freestanding(expression)` và `#externalMacro`.
2. [CIMacrosPlugin.swift](../Packages/CIKit/Sources/CIMacrosPlugin/CIMacrosPlugin.swift): điểm vào `CompilerPlugin`, danh sách `providingMacros`.
3. [URLMacro.swift](../Packages/CIKit/Sources/CIMacrosPlugin/URLMacro.swift): `expansion` đi qua cây cú pháp, `check`, `URLMacroDiagnostic` (câu chữ, mã), `FixIt` thêm "https://".
4. [URLMacroTests.swift](../Packages/CIKit/Tests/CIMacrosTests/URLMacroTests.swift): `assertExpansion`, `error(...)`, `suggestsHTTPSWhenSchemeIsMissing`, `URLMacroCheckTests`.
5. [Package.swift](../Packages/CIKit/Package.swift): target `.macro`, phụ thuộc `CIShared` → `CIMacros` → `CIMacrosPlugin`, ghim `exact: "603.0.2"`.
6. [AppConfig.swift](../Packages/CIKit/Sources/CIShared/AppConfig.swift): chỗ dùng thật `#URL` trong app.

**Bài tập:**

1. *Gõ sai để thấy lỗi biên dịch.* Trong `AppConfig.swift`, bỏ `https://` khỏi `sourceCodeURL`. Chạy
   `swift build --package-path Packages/CIKit`: lỗi hiện ở dòng, cột nào, có đề xuất sửa gì? Thử thêm `#URL("https://ci local")`. Hoàn tác.
   Gợi ý: so câu chữ với bảng ở mục "Báo lỗi biên dịch"; lỗi kết thúc bằng `(from macro 'URL')`.
2. *Làm hỏng phần kiểm tra.* Trong `URLMacro.check`, xoá đoạn `if ["http", "https"].contains(...)` (kiểm tra tên máy).
   Chạy `swift test --package-path Packages/CIKit --filter CIMacrosTests`: test nào đỏ? Hoàn tác.
   Gợi ý: `rejectsHTTPWithoutHost` và tham số `"http://"` của `rejectsInvalidURLs`.
3. *Đổi câu chữ.* Sửa câu của `.empty` trong `URLMacroDiagnostic.message`, chạy lại lệnh ở bài 2. Rồi sửa câu của
   `URLMacroFixIt.addHTTPS` ("Thêm \"https://\" vào đầu"), chạy lại. Lần nào có test đỏ, vì sao hai lần khác nhau? Hoàn tác.
   Gợi ý: hàm `error(...)` trong test lấy câu từ chính `diagnostic.message`, còn câu của đề xuất sửa được viết thẳng
   trong `suggestsHTTPSWhenSchemeIsMissing`.
4. *Mở rộng: cảnh báo `http://`.* Cho `#URL("http://…")` vẫn mở rộng được nhưng kèm **cảnh báo** "nên dùng https". Thêm
   một `DiagnosticMessage` mới có `severity` là `.warning`, báo bằng `context.diagnose(...)` thay vì `throw`, rồi viết test
   với `assertExpansion` (có cả `expandedSource` lẫn `diagnostics`).
   Gợi ý: `throw` dừng việc mở rộng, `context.diagnose` thì không; `DiagnosticSpec` có tham số `severity:`. Đừng đưa
   cảnh báo vào `check` (nó đang trả `nil` cho `http://192.168.1.10:8080/api/v1` trong `acceptsValidURLs`).

**Tự kiểm tra:**

1. Macro chạy ở đâu và lúc nào? Nó có nằm trong app trên iPhone không?
2. Vì sao phải tách `CIMacros` và `CIMacrosPlugin` thành hai target?
3. Vì sao `#URL(address)` không được, và vì sao macro không thể kiểm tra địa chỉ có mở được không?
4. Vì sao kiểm tra bằng `encodingInvalidCharacters: false` làm dấu `!` trong code sinh ra không bao giờ crash?
5. Vì sao test của macro không chạy trên iPhone Simulator, và CI cần cờ `-skipMacroValidation` để làm gì?
