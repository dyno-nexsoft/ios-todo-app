# Bài 26: Swift Concurrency nâng cao

[← Bài 25](bai-25-phat-hanh.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 27 →](bai-27-widget-tuong-tac.md)

Từ Bài 8, màn Log đã tự hỏi lại phần log mới theo byte offset. Bài này đưa log trực tiếp vào cả màn chi tiết
job. Làm ngây thơ (mỗi màn một vòng hỏi máy chủ) thì hai màn cùng xem một job gửi gấp đôi yêu cầu và thấy log
lệch nhau, rời màn hình quên dừng thì vòng hỏi chạy mãi, và một lời gọi cũ trả về muộn có thể ghi vào dữ liệu
mới. Tab Máy chủ thì tải từng phần nối đuôi nhau, một phần lỗi kéo theo cả màn. Bài này giải các vấn đề đó bằng công cụ có sẵn của
Swift Concurrency, và test được hết mà không phải chờ thời gian thật.

Các bài trước đã dùng `async`/`await`, `Task`, `async let` và `actor` (`DemoCIServer`) ở mức cơ bản. Bài này
dùng phần còn lại của Swift Concurrency vào ba chức năng thật của app:

| Chức năng | Ở đâu trong app | Kỹ thuật |
| --- | --- | --- |
| **Log trực tiếp**: màn chi tiết job đang chạy hiện log mới theo thời gian thực, tự cuộn xuống cuối, có nút tạm dừng cuộn | `LiveLogHub`, `LogViewModel` (CIFeatures), `LiveLogSection`, `LogView` (app) | `AsyncStream`, `onTermination`, `actor`, reentrancy, `.task(id:)` |
| **Tìm trong log**: ô tìm kiếm ở màn Log, chỉ hiện các dòng có chữ cần tìm | `LogViewModel.searchText`, `LogSearch` | debounce bằng đồng hồ + huỷ Task cũ, `Task.checkCancellation`, `@concurrent` |
| **Làm mới song song**: tab Máy chủ tải tình trạng, job đang chạy và thống kê cùng lúc; danh sách job hỏi lại các job chưa xong ở trang 2, 3 | `StatusViewModel.load`, `JobsViewModel.refreshUnfinishedTail`, `Concurrently` | `withTaskGroup`, `withThrowingTaskGroup`, giới hạn số task, gom lỗi từng phần |

Mọi phần trên có unit test chạy bằng **đồng hồ giả** (`ManualClock`): không test nào phải chờ chu kỳ 2 giây
hay 300 ms debounce thật, nên test chạy tức thì và luôn cho cùng kết quả, cả trên Windows
(`swift test --package-path Packages/CIKit`).

## AsyncSequence và AsyncStream

`AsyncSequence` là "dãy giá trị đến dần theo thời gian", đọc bằng `for await`:

```swift
for await event in events {   // chờ từng sự kiện; hết dãy thì vòng lặp kết thúc
    apply(event)
}
```

`AsyncStream` là cách tự làm một `AsyncSequence` từ code "đẩy" giá trị ra (callback, vòng hỏi máy chủ…):
một bên giữ **continuation** và gọi `yield(_:)` mỗi khi có giá trị, `finish()` khi hết; bên kia `for await`.

```swift
// LiveLogHub.events(jobID:): tạo stream và continuation cùng lúc
let (stream, continuation) = AsyncStream.makeStream(of: LiveLogEvent.self)
continuation.yield(.received(data))   // phát một sự kiện
continuation.finish()                 // kết thúc: vòng `for await` bên nghe thoát ra
continuation.onTermination = { [weak self] _ in   // gọi khi stream kết thúc vì BẤT KỲ lý do gì
    guard let self else { return }
    Task { await self.unsubscribe(subscriberID, from: jobID) }
}
```

`onTermination` được gọi cả khi bên phát `finish()` lẫn khi bên nghe thôi nghe (Task đang `for await` bị huỷ,
hay stream bị bỏ đi). Đó là chỗ để dọn dẹp: ở đây là báo hub bớt một người nghe. `[weak self]`: hub giữ
continuation, continuation giữ closure này; giữ `self` mạnh thì thành vòng tham chiếu.

**Bộ đệm** (`bufferingPolicy`): mặc định `.unbounded`, bên nghe chậm thì sự kiện xếp hàng chờ. Có thể chọn
`.bufferingNewest(n)` để bỏ sự kiện cũ (hợp với "vị trí GPS mới nhất"), nhưng log thì không được bỏ đoạn nào,
nên giữ mặc định.

### AsyncStream hay AsyncThrowingStream?

`AsyncThrowingStream` giống `AsyncStream` nhưng kết thúc được bằng lỗi: `continuation.finish(throwing: error)`,
bên nghe viết `for try await`. Lỗi làm **kết thúc** stream. Với log trực tiếp, mất mạng một lần không phải lý do
để dừng hẳn: hub báo lỗi rồi thử lại sau 2 giây. Vì vậy hub dùng `AsyncStream` không ném lỗi, lỗi đi như một
sự kiện bình thường:

```swift
public enum LiveLogEvent: Sendable, Equatable {
    case received(Data)    // phần log mới
    case failed(String)    // lần đọc này lỗi; stream vẫn chạy
    case finished          // job xong, đã đọc phần cuối; sau đó stream kết thúc
}
```

`AsyncThrowingStream` hợp khi lỗi đúng là "hết": ví dụ đọc một file, hay `URLSession.bytes(for:)` (đọc từng
byte của một câu trả lời HTTP đang tải về; `.lines` cho từng dòng). Nếu máy chủ CI có API stream log (giữ kết
nối và gửi dần), app sẽ dùng nó:

```swift
let (bytes, _) = try await session.bytes(for: request)
for try await line in bytes.lines { … }   // mất kết nối thì ném lỗi, vòng lặp dừng
```

Lúc viết bài này, app chỉ dùng `GET /jobs/{id}/log?offset=` (đọc log từ byte thứ n), nên hub hỏi lại theo chu kỳ
(polling, 2 giây) và **bọc** việc đó thành stream: màn hình chỉ thấy một dãy sự kiện, không biết bên dưới là
polling hay stream thật. Đổi sang stream thật chỉ phải sửa hub, và [Bài 32](bai-32-server-sent-events.md) đã làm
đúng như vậy: giờ hub nghe luồng SSE `GET /jobs/{id}/events` trước, chỉ quay về hỏi mỗi 2 giây khi luồng không
dùng được (máy chủ cũ, mạng chặn kết nối dài). Màn hình không đổi gì.

### Vòng đời: từ View tới máy chủ

```
LiveLogSection  .task(id: jobID) { await model.follow() }
      │  rời màn hình / job xong / đổi job → SwiftUI huỷ Task
      ▼
LogViewModel.follow()   for await event in await liveLogs.events(jobID:)
      │  Task bị huỷ → `for await` thoát → stream kết thúc → onTermination
      ▼
LiveLogHub (actor)      unsubscribe(): hết người nghe → feed.task.cancel()
      │
      ▼
vòng đọc của feed       `await api.log(...)` / `clock.sleep(...)` ném CancellationError → dừng
```

Không chỗ nào phải tự gọi "stop": huỷ đi từ View xuống tới lời gọi mạng. `.task(id:)` khác `.task` ở chỗ đổi
`id` thì SwiftUI huỷ Task cũ và chạy Task mới (ở đây: đổi sang job khác).

Job xong thì vòng đọc tự phát `.finished` và đóng mọi stream; màn chi tiết cũng ẩn mục "Log trực tiếp" (trạng
thái job không còn `.running`), nên Task của mục bị huỷ theo.

## Structured và unstructured concurrency

| | Structured (có cấu trúc) | Unstructured (không cấu trúc) |
| --- | --- | --- |
| Cách viết | `async let`, `withTaskGroup`, `withThrowingTaskGroup`, `.task` của SwiftUI | `Task { }`, `Task.detached { }` |
| Sống bao lâu | Không sống quá khối code tạo ra nó: hàm chỉ trả về khi mọi task con đã xong | Tới khi tự xong hoặc bị huỷ, dù nơi tạo đã xong từ lâu |
| Huỷ | Huỷ cha thì con bị huỷ theo, tự động | Phải giữ tham chiếu `Task` và tự gọi `cancel()` |
| Lỗi | Lỗi của con đi lên cha | Nằm trong `task.value`, không ai đọc thì mất |
| Trong app | `StatusViewModel.load`, `Concurrently.results`, `.task(id:)` | Vòng đọc của hub (`feed.task`), lần tìm có debounce (`searchTask`) |

Mặc định nên dùng structured: trình biên dịch và runtime lo việc huỷ và chờ. Dùng `Task { }` khi việc phải
**sống lâu hơn** lời gọi tạo ra nó: vòng đọc log bắt đầu khi người nghe đầu tiên đến và kéo dài qua nhiều lời
gọi `events(jobID:)`. Đổi lại hub phải giữ `Task` trong `Feed` và tự `cancel()` khi hết người nghe.

`Task { }` tạo trong code `@MainActor` (hay trong một actor) chạy trên chính actor đó, kế thừa độ ưu tiên.
`Task.detached` thì không kế thừa gì; app không cần nó: việc nặng (tìm trong log) được đưa ra luồng nền bằng
`@concurrent` (xem dưới).

## TaskGroup

### Mỗi phần một kết quả: tab Máy chủ

Trước Bài 26, `StatusViewModel.load` gọi `async let` cho health và status, xong mới tải thống kê. `async let`
hợp khi **số việc cố định** và cần **tất cả** cùng thành công. Tab Máy chủ thì khác: thống kê chỉ tải mỗi phút
(số việc thay đổi), và mỗi phần hiện độc lập (health lỗi vẫn nên hiện job đang chạy). Nên dùng `withTaskGroup`,
mỗi task con trả một `Part` mang `Result` của riêng nó:

```swift
private enum Part: Sendable {
    case health(Result<ServerHealth, any Error>)
    case status(Result<ServerStatus, any Error>)
    case stats(Result<JobPage, any Error>)
}

let parts = await withTaskGroup(of: Part.self) { group in
    group.addTask { await .health(Concurrently.capture { try await api.health() }) }
    group.addTask { await .status(Concurrently.capture { try await api.status() }) }
    if includeStats { group.addTask { … } }
    var parts: [Part] = []
    for await part in group { parts.append(part) }   // task nào xong trước nhận trước
    return parts
}
```

Task con chỉ **trả dữ liệu**; gán vào thuộc tính của ViewModel làm sau đó, trên main actor. Task con không
chạm vào ViewModel (không cần, và Swift 6 cũng không cho: ViewModel là `@MainActor`, task con thì không).

### Giới hạn số task chạy cùng lúc: `Concurrently.results`

`JobsViewModel.refreshHead` chỉ tải lại trang đầu. Job chưa xong ở trang 2, 3 (máy chủ bận, hàng đợi dài) giữ
mãi trạng thái lúc tải. `refreshUnfinishedTail` hỏi lại từng job đó bằng `api.job(id:)`, nhưng không gửi 50
yêu cầu một lúc: máy chủ CI nội bộ thường nhỏ, URLSession cũng chỉ mở vài kết nối tới một máy chủ, phần còn lại
xếp hàng rồi dễ hết giờ chờ. Cách làm là **cửa sổ trượt**: mở trước `maxConcurrent` task con, một task xong thì
mới mở task kế.

```swift
try await withThrowingTaskGroup(of: (Key, Result<Value, any Error>).self) { group in
    var pending = keys[...]
    for _ in 0..<min(maxConcurrent, keys.count) {
        if let key = pending.popFirst() { add(key) }
    }
    while let (key, result) = try await group.next() {   // chờ task con nào xong trước
        results[key] = result
        if let next = pending.popFirst() {
            try Task.checkCancellation()   // đã bị huỷ: dừng mở việc mới
            add(next)
        }
    }
}
```

Hai điểm cần để ý:

- **Lỗi từng phần không làm hỏng cả nhóm.** Trong `withThrowingTaskGroup`, task con ném lỗi ra là cả nhóm bị
  huỷ. Ở đây task con bắt lỗi và trả `Result.failure` cho khoá của nó; các việc khác chạy tiếp. Job nào hỏi
  lỗi thì danh sách giữ bản cũ.
- **Huỷ.** Lỗi duy nhất ném ra khỏi nhóm là `CancellationError` từ `Task.checkCancellation()`. Khi khối của
  nhóm ném lỗi, nhóm huỷ các task con còn lại và **chờ chúng kết thúc** rồi mới trả lỗi: không task con nào bị
  bỏ rơi chạy tiếp ngầm. Vì thế dùng `withThrowingTaskGroup` dù task con không bao giờ ném.

Sau khi chờ, `refreshUnfinishedTail` chỉ thay job **còn trong danh sách hiện tại**, theo mã job: trong lúc chờ,
người dùng có thể đã đổi bộ lọc hay kéo để làm mới. Đó cũng là bài học reentrancy, chỉ khác là trên main actor.

## actor và reentrancy

### Vì sao `LiveLogHub` là actor, không phải `@MainActor`

Màn chi tiết job (mục "Log trực tiếp") và màn Log có thể cùng xem một job. Không có hub, mỗi màn tự hỏi máy chủ
mỗi 2 giây: gấp đôi số yêu cầu, và hai màn thấy log lệch nhau. Hub giữ cho mỗi job một **feed**: một vòng đọc,
bộ đệm byte đã đọc (để phát lại cho người đến sau), danh sách người nghe. Trạng thái này bị đọc ghi từ nhiều nơi
cùng lúc: vòng đọc chạy nền, màn hình đăng ký và huỷ, `onTermination` gọi từ luồng bất kỳ.

- `actor` bảo đảm mỗi lúc chỉ một đoạn code chạm vào trạng thái đó, và Swift 6 kiểm tra lúc biên dịch: gọi
  hàm của actor từ bên ngoài bắt buộc `await`.
- `@MainActor` cũng bảo đảm điều đó, nhưng bằng cách đưa mọi việc lên main thread. Hub không vẽ gì; nối byte,
  cắt bộ đệm 2 MB, phát sự kiện mà chạy trên main thread thì tranh chỗ với việc cuộn và vẽ log. Actor riêng chạy
  trên luồng nền; chỉ `LogViewModel` (`@MainActor`) nhận sự kiện trên main thread để cập nhật giao diện.

Quy tắc chung: kiểu nào gắn với giao diện (ViewModel, store của View) thì `@MainActor`; kiểu nào giữ trạng thái
dùng chung mà không vẽ gì (bộ đệm, bộ đếm, cache, máy chủ giả `DemoCIServer`) thì `actor`.

### Reentrancy: actor chỉ "khoá" giữa hai lần `await`

Actor không chạy hai đoạn code cùng lúc, nhưng **ở mỗi `await`, actor nhả ra** và có thể làm việc khác trong
lúc chờ. Đoạn code trước và sau `await` không phải một khối liền. Vòng đọc của hub:

```swift
while isCurrent(jobID, generation), let offset = feeds[jobID]?.offset {
    let chunk = try await api.log(id: jobID, offset: offset)   // ← actor nhả ra ở đây
    // Trong lúc chờ máy chủ: người nghe cuối rời đi (feed bị xoá), rồi một màn mới mở ra
    // (feed MỚI cho cùng job, generation mới). Nếu không kiểm tra lại, lời gọi CŨ này sẽ ghi
    // "dòng 1" vào feed MỚI, và feed mới tự đọc "dòng 1" lần nữa: log bị lặp.
    guard isCurrent(jobID, generation) else { return }
    deliver(chunk, jobID: jobID)
    …
}
```

Cách phòng:

1. Sau mỗi `await`, kiểm tra lại trạng thái (ở đây so `generation` của feed), không tin giá trị đã đọc trước đó.
2. Đọc giá trị cần dùng **ngay trước** `await` (như `offset`), sửa trạng thái **ngay sau** khi kiểm tra lại.
3. Không giữ bản sao cả struct qua `await` rồi ghi đè lại: thay đổi của người khác trong lúc chờ sẽ mất.

Dựa vào cờ huỷ (`Task.isCancelled`) là chưa đủ: huỷ trong Swift là hợp tác, một request đã gửi đi vẫn có thể
trả về bình thường sau khi bị huỷ. Test `staleRequestDoesNotTouchNewFeed` dựng đúng tình huống trên (máy chủ
giả giữ lời gọi lại, không phản ứng khi bị huỷ); bỏ dòng `guard isCurrent` là test đỏ.

`unsubscribe` và `events` thì không có `await` bên trong, nên mỗi hàm chạy trọn một mạch: đăng ký người nghe,
phát lại phần đã đọc, rồi mới trả stream ra. Không có khoảng hở để lỡ sự kiện.

### `onTermination` không chạy trong actor

Closure `onTermination` có thể chạy ở luồng bất kỳ (luồng của Task vừa bị huỷ), không phải trong actor, nên
không sửa thẳng `feeds` được. Nó tạo một `Task { await self.unsubscribe(…) }` để nhờ actor làm. `[weak self]`
vì hub giữ continuation, continuation giữ closure: giữ mạnh thì thành vòng tham chiếu.

## Huỷ task

Huỷ trong Swift là **hợp tác** (cooperative): `task.cancel()` chỉ bật một cờ, không dừng code đang chạy. Các
hàm chờ của hệ thống (`Task.sleep`, `clock.sleep`, `URLSession`) tự xem cờ và ném `CancellationError`. Code tự
viết chạy lâu thì phải tự xem:

| Cách | Dùng khi | Trong app |
| --- | --- | --- |
| `Task.isCancelled` | Muốn tự quyết làm gì khi bị huỷ (dừng im lặng, dọn dẹp) | Vòng đọc của hub: bị huỷ thì không báo "lỗi mạng" |
| `try Task.checkCancellation()` | Dừng ngay bằng `CancellationError` | `LogSearch`: cứ 500 dòng kiểm tra một lần; `Concurrently`: trước khi mở việc mới; sau khi tìm xong (kết quả đã cũ thì bỏ) |
| `withTaskCancellationHandler` | Code đang **treo** chờ một callback/continuation, không tự thấy cờ huỷ | Đồng hồ giả `ManualClock`: đánh thức lời gọi `sleep` đang chờ bằng `CancellationError` |

`withTaskCancellationHandler(operation:onCancel:)` chạy `onCancel` **ngay lúc** `cancel()` được gọi, ở luồng
của người gọi, có thể song song với `operation`. Nên hai bên dùng chung một khoá, và phải xử lý trường hợp
huỷ xảy ra **trước** khi kịp đăng ký continuation (`onCancel` chạy rồi mà chưa có gì để đánh thức). Xem
`Tests/CIFeaturesTests/Support/ManualClock.swift`. Trong app thật, chỗ cần nó thường là khi bọc API kiểu
callback (delegate, completion handler) thành `async`.

Lỗi do huỷ không phải lỗi thật: đừng hiện cho người dùng hay gửi Crashlytics (xem `reportIfRepeated` trong
`JobsViewModel`, nhánh `catch` của vòng đọc trong hub).

### Debounce ô tìm kiếm

Tìm trong 20.000 dòng log (mỗi dòng phải bỏ dấu, đổi chữ thường) mất vài chục mili giây: không nên làm sau mỗi
phím gõ. **Debounce**: chờ người dùng ngừng gõ 300 ms rồi mới tìm.

```swift
public var searchText = "" {
    didSet { if searchText != oldValue { scheduleSearch(debounce: true) } }
}

private func scheduleSearch(debounce: Bool) {
    searchTask?.cancel()                            // 1. huỷ lần tìm cũ (đang chờ hoặc đang tìm)
    …
    searchTask = Task { [weak self] in
        do {
            if debounce { try await clock.sleep(for: Self.searchDebounce) }   // 2. chờ 300 ms
            guard let lines = self?.buffer.displayLines else { return }
            let found = try await LogSearch.matchingLines(in: lines, query: query)  // 3. tìm ở luồng nền
            try Task.checkCancellation()            // 4. đã có lần tìm mới hơn: bỏ kết quả này
            self?.matchingLines = found
        } catch {}                                  // chỉ có thể là CancellationError
    }
}
```

Gõ "t", "te", "testmerge" liền nhau: hai Task đầu bị huỷ, lệnh chờ của chúng ném `CancellationError`, chỉ Task
cuối chờ đủ 300 ms và tìm thật. Log có dòng mới trong lúc đang tìm thì tìm lại ngay, không chờ.

`clock.sleep(for:)` thay cho `Task.sleep(for:)`: hai lệnh như nhau, nhưng đồng hồ được truyền vào qua `init`
nên test thay được bằng đồng hồ giả. Cách khác trong SwiftUI là `.task(id: searchText) { try? await
Task.sleep(for: .milliseconds(300)); … }`: đổi chữ thì SwiftUI tự huỷ Task cũ. Ở đây debounce nằm trong
ViewModel để unit test được trên Windows.

**`@concurrent`** (Swift 6.2): `LogSearch.matchingLines` luôn chạy trên luồng nền của Swift, kể cả khi được
gọi từ main actor. Từ Swift 6.2, hàm `async` không gắn actor có thể chạy trên actor của nơi gọi (khi bật chế độ
`NonisolatedNonsendingByDefault`, mặc định trong project Xcode mới); ghi rõ `@concurrent` để không phụ thuộc
cấu hình đó.

## Sendable trong Swift 6

Swift 6 kiểm tra lúc biên dịch mọi giá trị đi qua ranh giới giữa các actor (main actor ↔ hub ↔ task con):

- Dữ liệu đi qua là `Sendable`: `LiveLogEvent`, `Part`, `Result<Value, any Error>` (`Error` là `Sendable`),
  `[String]` của các dòng log, `Job`, `LogChunk`.
- Closure chạy ở task khác phải `@Sendable`: `operation` của `Concurrently.results` chỉ bắt `api`
  (`any CIAPI`, protocol `CIAPI: Sendable`) và khoá.
- `any Clock<Duration>` là `Sendable` vì protocol `Clock` kế thừa `Sendable`, nên ViewModel và actor giữ được
  đồng hồ và gọi nó từ Task.
- `ManualClock` là `final class` có trạng thái thay đổi: tự bảo vệ bằng `NSLock` và khai báo
  `@unchecked Sendable` (trình biên dịch không tự kiểm được khoá). Không dùng `Mutex` vì cần iOS 18.
- Lỗi gặp khi viết bài: hàm trợ giúp `eventually(_:)` của test nhận một closure đọc thuộc tính `@MainActor`.
  Hàm `async` không gắn actor thì closure bị "gửi" sang luồng khác, Swift 6 báo "sending value of non-Sendable
  type risks causing data races". Sửa bằng tham số `isolation: isolated (any Actor)? = #isolation`: hàm chạy
  trên actor của nơi gọi, closure không phải đi đâu cả.

## Test không phụ thuộc thời gian thật: đồng hồ giả

Code cần chờ nhận đồng hồ qua `init`, giống `any CIAPI`:

```swift
public init(api: any CIAPI, interval: Duration = AppConfig.Refresh.log,
            clock: any Clock<Duration> = ContinuousClock(), …)
```

App dùng mặc định `ContinuousClock()` (đồng hồ thật). Test truyền `ManualClock`: thời gian chỉ trôi khi test
gọi `advance(by:)`.

```swift
let clock = ManualClock()
let hub = LiveLogHub(api: api, interval: .seconds(2), clock: clock)
var events = await hub.events(jobID: "j").makeAsyncIterator()

let first = await events.next()            // lần đọc đầu
await clock.waitForSleepers()              // vòng đọc đã tới chỗ chờ 2 giây
await api.append("dòng 2\n")
clock.advance(by: .seconds(2))             // "2 giây trôi qua" ngay lập tức
let second = await events.next()           // == .received("dòng 2\n")
```

- `waitForSleepers()` chờ tới khi code thật sự đang treo ở `clock.sleep`. Thiếu bước này, test có thể
  `advance` trước khi code kịp ngủ, rồi code ngủ với giờ hẹn mới và không bao giờ dậy.
- `advance(by: .milliseconds(299))` rồi kiểm tra "chưa tìm", `advance(by: .milliseconds(1))` rồi kiểm tra "đã
  tìm": kiểm được chính xác ngưỡng 300 ms, điều không làm được với đồng hồ thật.
- Khi kết quả đến qua một Task không có "tay cầm" để `await` (ví dụ `onTermination`), test dùng
  `eventually { … }`: lặp `Task.yield()` tới khi điều kiện đúng, không chờ thời gian thật.

Kiểm tra test có bắt được lỗi không: tạm bỏ `guard isCurrent(...)` sau `await api.log` thì
`staleRequestDoesNotTouchNewFeed` đỏ; trả lại thì xanh. Chạy lặp 20 lần liên tiếp đều xanh (không flaky).

Một lỗi tìm ra nhờ đọc lại code, rồi viết test giữ nó (`followingAgainDoesNotDuplicateLines`): `.task` của
SwiftUI chạy lại mỗi lần View hiện lại (chuyển tab rồi quay về), tức `follow()` được gọi lần nữa trên cùng
ViewModel. Hub phát lại log từ đầu cho lần nghe mới; nếu ViewModel nối thêm thay vì thay hẳn, mọi dòng bị lặp.
Nên sự kiện `.received` đầu tiên của mỗi lần nghe luôn thay toàn bộ bộ đệm.

## Chạy test

```powershell
swift test --package-path Packages/CIKit --filter "LiveLogHubTests|ConcurrentlyTests|LogSearchTests|LiveLogViewModelTests|ParallelRefreshTests"
```

| Nhóm test (`Tests/CIFeaturesTests/LiveLogHubTests.swift`, `ConcurrencyTests.swift`) | Kiểm tra |
| --- | --- |
| `LiveLogHubTests` | Log mới đến theo chu kỳ, job xong thì stream kết thúc; hai màn chung một vòng đọc, người đến sau được phát lại; lỗi mạng rồi đọc lại được; job đã xong chỉ đọc một lần; người nghe cuối rời đi thì vòng đọc dừng; reentrancy; cắt bộ đệm ở đầu dòng |
| `ConcurrentlyTests` | Không bao giờ quá giới hạn số task; lỗi từng việc giữ riêng; bị huỷ thì không mở thêm việc |
| `LogSearchTests` | Tìm không dấu, không phân biệt hoa thường, đủ mọi từ; dừng khi Task bị huỷ |
| `LiveLogViewModelTests` | Debounce (gõ 3 phím chỉ tìm 1 lần, đúng 300 ms); log mới đến thì tìm lại ngay; `follow()` kết thúc khi job xong; nghe lại (quay về màn hình) không lặp dòng |
| `ParallelRefreshTests` | Tab Máy chủ: status lỗi vẫn giữ health; job chưa xong ở trang 2 được cập nhật |

UI test `CIAppUITests/LiveLogTests.swift` (chỉ chạy trên CI macOS, máy chủ giả lập): mở job 108 đang chạy,
thấy dòng log mới xuất hiện (ảnh `36-log-truc-tiep`), bấm tạm dừng rồi tiếp tục cuộn; mở log job 107, gõ vào ô
tìm kiếm thì chỉ còn các dòng khớp.

## Giới hạn

- **Windows:** mọi test logic của bài (bảng trên) chạy bằng `swift test`, nhờ đồng hồ giả nên không phụ thuộc tốc
  độ máy. `@concurrent` cần Swift 6.2 trở lên (máy Windows của bài học dùng Swift 6.4.3).
- **CI macOS:** build `LiveLogSection`, `LogView` (SwiftUI) và chạy `CIAppUITests/LiveLogTests.swift` (ảnh `36-log-truc-tiep`).
- Không cần iPhone thật hay tài khoản Apple trả phí. Log trực tiếp với máy chủ CI thật thì cần máy chủ đang chạy job.

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [LiveLogHub.swift](../Packages/CIKit/Sources/CIFeatures/JobDetail/LiveLogHub.swift): `events(jobID:)`, `onTermination`, vòng đọc với `guard isCurrent` sau `await`.
2. [LogViewModel.swift](../Packages/CIKit/Sources/CIFeatures/JobDetail/LogViewModel.swift): `follow()` (`isFirstChunk`), `searchText` → `scheduleSearch`, `searchDebounce`.
3. [LogSearch.swift](../Packages/CIKit/Sources/CIFeatures/JobDetail/LogSearch.swift): `@concurrent`, `Task.checkCancellation()` mỗi 500 dòng.
4. [Concurrently.swift](../Packages/CIKit/Sources/CIFeatures/Concurrency/Concurrently.swift): cửa sổ trượt trong `withThrowingTaskGroup`, `capture`.
5. [ManualClock.swift](../Packages/CIKit/Tests/CIFeaturesTests/Support/ManualClock.swift): `withTaskCancellationHandler`, `waitForSleepers`, `eventually`.
6. [LiveLogSection.swift](../CIApp/Features/JobDetail/LiveLogSection.swift): `.task(id:)` nối View với `follow()`.

**Bài tập:**

1. **Bỏ kiểm tra huỷ.** Trong `Concurrently.results`, xoá dòng `try Task.checkCancellation()`. Chạy
   `swift test --package-path Packages/CIKit --filter ConcurrentlyTests`: `stopsStartingWorkWhenCancelled` đỏ.
   Trả lại.
   Gợi ý: `group.next()` không tự ném khi Task bị huỷ; ai sẽ ngăn việc mở 8 việc còn lại?
2. **Đổi debounce.** Đổi `searchDebounce` trong `LogViewModel.swift` thành `.milliseconds(500)`. Chạy
   `--filter LiveLogViewModelTests`: `searchWaitsUntilTypingStops` không đỏ mà **treo**, lệnh không bao giờ xong
   (dừng bằng Ctrl+C). Trả lại.
   Gợi ý: test dùng đồng hồ giả với hai bước `advance` 299 ms và 1 ms. Tới mốc 300 ms lần tìm vẫn đang ngủ chờ
   500 ms, và đồng hồ giả không bao giờ tự chạy tiếp, nên `await model.searchTask?.value` chờ mãi. Đây là mặt trái
   của đồng hồ giả. Thử thêm `@Test(.timeLimit(.minutes(1)))` cho test: sau một phút nó đỏ thay vì treo. Rồi sửa
   test để dùng `LogViewModel.searchDebounce` thay cho số 300 viết cứng.
3. **Làm lặp log.** Trong `follow()`, đổi `apply(event, replacesLog: isFirstChunk)` thành `replacesLog: false`.
   Chạy `--filter LiveLogViewModelTests`: `followingAgainDoesNotDuplicateLines` đỏ. Trả lại.
   Gợi ý: hub luôn phát lại log từ đầu cho người nghe mới; đọc lại đoạn cuối mục "Test không phụ thuộc thời gian thật".
4. **Mở rộng: test cho `maxConcurrent: 1`.** Thêm vào `ConcurrentlyTests` test `runsOneAtATime`: 3 khoá,
   `maxConcurrent: 1`, mỗi việc `clock.sleep(for: .seconds(1))`. Sau mỗi `advance` chỉ thêm đúng một việc được mở,
   cuối cùng `peak == 1` và kết quả đủ 3 khoá.
   Gợi ý: chép khung của `neverRunsMoreThanLimit` (`ManualClock`, `InFlightCounter`, `waitForSleepers(count:)`).

**Tự kiểm tra:**

1. `onTermination` của `AsyncStream` được gọi trong những trường hợp nào? Vì sao nó phải tạo `Task` để gọi `unsubscribe`?
2. Structured và unstructured concurrency khác nhau ở đâu? Trong app, chỗ nào dùng `Task { }` và vì sao?
3. Reentrancy của actor là gì? Vì sao chỉ dựa vào `Task.isCancelled` là chưa đủ để chống ghi nhầm vào feed mới?
4. Vì sao `LiveLogHub` là `actor` còn `LogViewModel` là `@MainActor`?
5. Đồng hồ giả giúp test được điều gì mà đồng hồ thật không làm được?

<details>
<summary>Gợi ý trả lời</summary>

1. Khi bên phát `finish()` và khi bên nghe thôi nghe (Task bị huỷ, stream bị bỏ); closure chạy ngoài actor nên phải nhờ actor sửa `feeds`.
2. Structured: không sống quá khối tạo ra nó, huỷ và lỗi tự lan; `Task { }` cho vòng đọc của hub và lần tìm có debounce vì chúng sống lâu hơn lời gọi tạo ra.
3. Actor nhả ra ở mỗi `await`; request đã gửi vẫn có thể trả về bình thường sau khi bị huỷ, nên phải so `generation`.
4. Hub giữ trạng thái dùng chung, không vẽ gì, nên chạy nền; ViewModel cập nhật giao diện nên ở main thread.
5. Chính xác tới từng mili giây (299 ms chưa tìm, 300 ms đã tìm), test chạy tức thì và không flaky.

</details>
