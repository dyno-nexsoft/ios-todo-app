# Bài 32: Server-Sent Events (SSE)

[← Bài 31](bai-31-swift-macro.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 33 →](bai-33-trai-nghiem-kieu-apple.md)

Từ Bài 8, app biết có gì mới bằng cách **hỏi định kỳ** (polling): log hỏi `GET /jobs/{id}/log?offset=` mỗi
2 giây, danh sách job hỏi `GET /jobs` mỗi 5 giây, tab Máy chủ hỏi `GET /status` mỗi 5 giây. Đơn giản, nhưng
phần lớn câu hỏi được trả lời "không có gì mới", dòng log mới vẫn phải chờ tới 2 giây, và một job xong thì
danh sách chậm tới 5 giây mới thấy.

Máy chủ CI có sẵn **luồng sự kiện** theo chuẩn Server-Sent Events: app mở một kết nối HTTP và giữ nó, máy chủ
tự đẩy sự kiện về ngay khi có. Bài này cho app dùng luồng đó, vẫn giữ hỏi định kỳ làm **dự phòng**.

| Chức năng | Trước Bài 32 | Sau Bài 32 | Ở đâu trong code |
| --- | --- | --- | --- |
| Log trực tiếp (màn chi tiết job đang chạy, màn Log) | hỏi log mỗi 2 giây | log đến ngay qua `GET /jobs/{id}/events?raw=1`; rớt mạng thì nối lại, không mất, không lặp dòng | `LiveLogHub` (CIFeatures) |
| Danh sách job | tải lại trang đầu mỗi 5 giây | job mới/đổi trạng thái hiện ngay qua `GET /status/events`; tải lại mỗi 30 giây để dự phòng | `JobsViewModel.keepUpdated`, `StatusEventFollower` |
| Tab Máy chủ (đang chạy, hàng đợi) | tải lại mỗi 5 giây | hàng đợi đổi ngay; tình trạng và thống kê tải lại mỗi 30 giây | `StatusViewModel.keepUpdated` |
| Máy chủ cũ không có luồng, hoặc mạng chặn kết nối dài | | tự quay về hỏi định kỳ như cũ, không báo lỗi gì thêm | `CIError.meansStreamUnavailable` |

Giao diện không đổi: người dùng chỉ thấy log và danh sách cập nhật nhanh hơn. Phần đọc luồng, nối lại, chống
trùng log và quay về hỏi định kỳ đều có unit test chạy trên Windows.

## SSE là gì

Một câu trả lời HTTP **không bao giờ kết thúc** (cho tới khi một bên đóng), kiểu `Content-Type: text/event-stream`.
Thân của nó là chữ, chia thành **frame**; mỗi frame là vài dòng `tên: giá trị`, kết thúc bằng **một dòng trống**:

```
id: 1/0
event: started
data: {"seq":1,"type":"started","at":"2026-12-15T03:00:00.000Z","immediate":false}

id: 1/2048
event: log
data: {"chunk":"Resolving dependencies...\n","offset":2048}

: keepalive

id: 2/9120
event: finished
data: {"seq":2,"type":"finished","at":"2026-12-15T03:12:41.000Z","state":"succeeded","exit_code":0}

```

Chuẩn (WHATWG HTML, mục *Server-sent events*) chỉ có vài luật, `SSEParser` làm đúng từng luật:

| Luật | Ví dụ | Trong `SSEParser` |
| --- | --- | --- |
| Dòng kết thúc bằng LF, CR hoặc CRLF | `data: a\r\n` | `push(_ byte:)` tự tách dòng, CRLF bị cắt đôi giữa hai gói mạng vẫn là một lần xuống dòng |
| Dòng trống kết thúc frame | | `dispatch()` |
| Nhiều dòng `data:` nối bằng `\n` | `data: a` + `data: b` → `"a\nb"` | `dataLines.joined(separator: "\n")` |
| Bỏ **một** dấu cách sau dấu `:` | `data:  a` → `" a"` | `value.dropFirst()` khi bắt đầu bằng dấu cách |
| Dòng bắt đầu bằng `:` là chú thích | `: keepalive` | bỏ qua |
| `event:` vắng thì là `message` | | `SSEFrame(event: "message", …)` |
| `id:` được nhớ qua các frame sau, chứa NUL thì bỏ | | `lastEventID` |
| `retry:` chỉ nhận chữ số | `retry: 3000` | `retryMilliseconds` |
| Frame không có `data:` thì không phát | `id: 5` + dòng trống | chỉ cập nhật `lastEventID` |
| Frame dở dang khi luồng đóng thì bỏ | | không có hàm "phát nốt" |

**Vì sao không dùng `URLSession.AsyncBytes.lines`?** `lines` tiện để đọc từng dòng, nhưng nó **bỏ qua dòng
trống**, mà dòng trống chính là dấu hiệu kết thúc frame. Dùng `lines` thì hai frame liền nhau dính làm một. Nên
`HTTPCIClient` đọc từng **byte** và đưa cho `SSEParser.push(_:)`; `AsyncBytes` tự gom byte thành từng gói bên
trong, đọc từng byte không chậm.

Sau khi có frame (chữ), [StreamEvents.swift](../Packages/CIKit/Sources/CIModels/StreamEvents.swift) đọc JSON trong
`data:` thành sự kiện có kiểu. Loại sự kiện app chưa biết (máy chủ mới hơn app) thành `.unknown` / `.ignored`,
không làm hỏng luồng, giống `JobState.unknown` của Bài 8.

## So với hỏi định kỳ, WebSocket và push

| | Hỏi định kỳ | SSE | WebSocket | Push (APNs) |
| --- | --- | --- | --- | --- |
| Chiều dữ liệu | app hỏi, máy chủ trả | máy chủ → app | hai chiều | máy chủ → Apple → máy |
| Giao thức | HTTP thường | HTTP thường, câu trả lời không kết thúc | nâng cấp từ HTTP sang giao thức riêng | dịch vụ của Apple |
| Độ trễ | tới một chu kỳ (2–5 giây) | gần như tức thì | gần như tức thì | vài giây, không bảo đảm |
| Rớt mạng | lần hỏi sau tự đọc tiếp | nối lại, gửi `Last-Event-ID` để không mất sự kiện | tự viết cách nối lại và phát lại | Apple giữ thông báo cuối |
| App đóng | không chạy | không chạy | không chạy | **vẫn tới** |
| Cần gì ở máy chủ | không gì | một đường dẫn trả `text/event-stream` | máy chủ WebSocket | chứng chỉ APNs, tài khoản Apple Developer |

App chỉ cần **nghe** (log, trạng thái), không cần gửi gì ngược lên qua cùng kết nối, nên SSE vừa đủ: đi qua HTTP
thường (proxy, HTTPS, chứng chỉ tự ký của Bài 8 đều dùng lại được), và chuẩn đã có sẵn cách nối lại. WebSocket
hợp khi cần hai chiều (chat, cộng tác). Push là cách duy nhất khi app không mở, nhưng cần dịch vụ của Apple;
app này dùng chạy nền (Bài 23) cho trường hợp đó.

## Luồng của máy chủ CI

**Luồng một job**: `GET /api/v1/jobs/{id}/events?raw=1`, không cần API key (đọc là công khai).

| Sự kiện | Dữ liệu | `JobStreamEvent.Kind` |
| --- | --- | --- |
| `queued` | `position` | `.queued(position:)` |
| `started` | `immediate` | `.started(immediate:)` |
| `promoted` | | `.promoted` |
| `status` | `line` | `.status(line:)` |
| `log` | `chunk`, `offset` (chỉ khi `raw=1`) | `.log(chunk:)` |
| `error` | `message` (job có thể vẫn chạy) | `.error(message:)` |
| `finished` | `state`, `exit_code` (rồi luồng đóng) | `.finished(state:exitCode:)` |

Mọi sự kiện trừ `log` có `seq` (từ 1, tăng 1) và `at`. Với `raw=1`, `id:` của mọi frame là `<seq>/<offset>`: số
thứ tự sự kiện cuối và vị trí byte của log đã gửi tới đó.

**Luồng trạng thái**: `GET /api/v1/status/events` (gửi `X-API-Key` nếu có): `job_upsert` (bản tóm tắt một job),
`job_removed` (`{id}`), `status` (như `GET /status`), `notifications` và `changed` (app bỏ qua). Luồng này **không
phát lại**: `id` luôn là `0`; nối lại thì phải tự tải lại danh sách.

Cả hai luồng gửi dòng chú thích `: keepalive` mỗi 15 giây. Nguồn của luồng hỏng thì máy chủ gửi frame `error`
rồi đóng.

## Đường đi: từ View tới máy chủ

```
JobDetailView / LogView ─.task─▶ LogViewModel.follow() ─▶ LiveLogHub.events(jobID:)   (AsyncStream, Bài 26)
                                                              │ mỗi job một vòng đọc
                                                              ▼
                                      api.jobEvents(id:lastEventID:)  ── 404 / không hỗ trợ ──▶ poll(): api.log mỗi 2 giây
                                                              │
                     HTTPCIClient: URLSession.bytes(for:) ─▶ SSEParser ─▶ JobStreamEvent(frame:)
JobsView ─.task─▶ JobsViewModel.keepUpdated ─┬─▶ StatusEventFollower ─▶ api.statusEvents()
StatusView ─.task─▶ StatusViewModel.keepUpdated ┘  └─▶ tải lại định kỳ (5 giây, hoặc 30 giây khi luồng chạy)
```

- `CIAPI` có thêm hai hàm `jobEvents(id:lastEventID:)` và `statusEvents()`, trả `AsyncThrowingStream`. Một
  `extension CIAPI` cho **bản mặc định** ném `CIError.streamingUnsupported`: máy chủ giả trong test của các bài
  trước (`ScriptedCIAPI`, `ChunkedLogAPI`) không phải sửa gì, và chúng tự đi đường hỏi định kỳ như cũ.
- `HTTPCIClient.eventStream` dựng stream bằng `AsyncThrowingStream.makeStream`, đọc trong một `Task` riêng;
  `onTermination` huỷ Task đó, URLSession đóng kết nối. Không cần ai nhớ "đóng luồng".
- `DemoCIServer` (máy chủ giả lập: demo, UI test, ảnh chụp) cũng có luồng: job đang chạy in thêm một dòng log
  mỗi 2 giây, job xong thì gửi `finished`; luồng trạng thái mỗi giây so danh sách job với lần trước và phát
  `job_upsert`, `job_removed`, `status`. Hai hàm luồng của actor là `nonisolated` (hàm của protocol không `async`,
  nên không chạy trong actor được); việc phát chạy trong một Task gọi vào actor.

## Nối lại bằng Last-Event-ID

Rớt mạng giữa chừng (vào thang máy, đổi Wi-Fi sang 4G), `LiveLogHub.stream` làm như trình duyệt:

1. Báo người nghe `.failed(…)` (dòng báo lỗi như Bài 26), rồi chờ theo `RetryBackoff`: 1 s, 2 s, 4 s… tối đa
   30 s. Nối được thì đếm lại từ 1 s.
2. Mở lại luồng, gửi header `Last-Event-ID` = `id` của sự kiện cuối đã nhận (ví dụ `7/2048`). Máy chủ phát tiếp
   từ sau sự kiện 7 và từ byte 2048 của log: không lỡ `finished` xảy ra trong lúc rớt, không gửi lại log.

Tài liệu máy chủ nói rõ: `id` cũ quá thì máy chủ **gửi thừa** thay vì im lặng. Nên app tự chống trùng, dựa vào
vị trí byte. Mỗi đoạn log kết thúc ở byte `end` (phần `<offset>` của `id`), tức bắt đầu ở `end - số byte`. So với
`offset` (số byte app đã có):

| Trường hợp | Ví dụ (app có 4 byte) | `deliverStreamed` làm gì |
| --- | --- | --- |
| Đã có hết | đoạn `2..4` | bỏ (chỉ báo "đọc lại được" để xoá dòng lỗi) |
| Trùng một phần | đoạn `2..6` | chỉ lấy byte `4..6` |
| Nối tiếp | đoạn `4..6` | lấy cả đoạn |
| Hở một khúc (lỡ log) | đoạn `6..8` | đọc bù bằng `api.log(id:offset: 4)`, các đoạn sau trùng thì bị bỏ |

Vì log trực tiếp và hỏi định kỳ cùng dùng vị trí byte, chuyển qua lại giữa hai cách (luồng hỏng → hỏi định kỳ)
không mất, không lặp dòng.

**Luồng trạng thái** không phát lại, nên `StatusEventFollower` gọi `reconnected` mỗi lần nối lại được (sau sự
kiện `.connected`, do client tự thêm khi máy chủ trả 200, giống `onopen` của `EventSource`): danh sách job tải lại
trang đầu, tab Máy chủ tải lại tất cả.

Một chỗ dễ sai khác: sự kiện đến **trong lúc** đang tải lại. Trang tải về phản ánh máy chủ lúc nhận yêu cầu, có
thể cũ hơn sự kiện vừa đến. `JobsViewModel` giữ các sự kiện đến trong lúc tải (`eventsDuringLoad`) và áp lại sau
khi thay danh sách; `StatusViewModel` đếm số lần luồng gửi trạng thái và không ghi đè nếu số đó đổi trong lúc chờ.

## Keepalive và timeout

Kết nối im lặng lâu thì router, proxy, hay chính URLSession coi như chết và cắt. Máy chủ gửi `: keepalive` mỗi
15 giây để luôn có byte chạy qua. Phía app, `timeoutIntervalForRequest` của URLSession (`AppConfig.requestTimeout`
= 20 giây) là thời gian **chờ dữ liệu giữa hai lần nhận**, không phải tổng thời gian request: luồng sống hàng giờ
vẫn được, miễn mỗi 20 giây có ít nhất một byte. 15 < 20 nên keepalive giữ luồng sống; máy chủ thật sự im (mất
mạng mà TCP chưa biết) thì sau 20 giây URLSession báo lỗi và app nối lại.

## Vì sao trình duyệt cần token còn app thì không

`EventSource` của trình duyệt **không gửi được header**: không có cách đặt `X-API-Key`. Đặt key vào URL
(`?key=…`) thì key nằm trong log của máy chủ, proxy và lịch sử trình duyệt. Nên máy chủ có
`POST /jobs/{id}/stream-token`: trang web dùng key (trong header) xin một token chỉ đọc được đúng job đó, sống
2 giờ, rồi mới đặt token vào URL của `EventSource`.

App iOS tự dựng `URLRequest`, gửi được header nào cũng được, nên không cần token: luồng job không cần key, luồng
trạng thái gửi `X-API-Key` trong header như mọi request khác. Luật của repo vẫn giữ: **API key không bao giờ nằm
trong URL** (`HTTPEventStreamTests.statusStreamStartsWithConnectedAndSendsKeyInHeader` kiểm tra).

## Dự phòng: khi nào quay về hỏi định kỳ

| Tình huống | Nhận ra bằng | Làm gì |
| --- | --- | --- |
| Máy chủ cũ chưa có `/events` | 404, 405, 501 | hỏi định kỳ ngay, không thử lại |
| Máy chủ không trả được luồng | 406, hoặc 200 mà `Content-Type` không phải `text/event-stream` (proxy, trang web) | như trên (`.streamingUnsupported`) |
| Máy chủ gửi JSON app không đọc được | `CIError.decoding` | như trên: hỏi định kỳ vẫn chạy được |
| `CIAPI` không có luồng (bản mặc định trong `extension CIAPI`) | `.streamingUnsupported` | như trên |
| Rớt mạng, máy chủ khởi động lại | lỗi `transport`, luồng đóng mà chưa `finished` | nối lại có giãn cách |
| Nối hỏng 3 lần liền (`AppConfig.Streaming.maxFailedAttempts`) | không nhận được gì cả 3 lần | thôi luồng, hỏi định kỳ |

Quyết định nằm ở một chỗ: `CIError.meansStreamUnavailable` (CIAPI.swift). Lỗi `transport` (mất mạng) thì **không**:
đó là chuyện tạm thời, nối lại sau một lúc là được.

Danh sách job và tab Máy chủ **luôn** tải lại định kỳ song song với luồng (`withDiscardingTaskGroup` hai Task con),
chỉ thưa ra 30 giây khi luồng đang chạy: lỡ một sự kiện thì tối đa 30 giây sau vẫn đúng. Luồng rớt hẳn thì trở
lại 5 giây (sau lần chờ 30 giây đang dở).

## Huỷ luồng khi rời màn hình

Không có hàm "đóng luồng" nào phải nhớ gọi. Chuỗi huỷ đi từ SwiftUI xuống tới socket:

1. Rời màn hình → SwiftUI huỷ `.task` → `for await` trong `LogViewModel.follow()` dừng.
2. `AsyncStream` của hub kết thúc → `onTermination` → hub bớt một người nghe; hết người nghe thì huỷ Task đọc
   của job (Bài 26).
3. Task đọc bị huỷ → `for try await` trên luồng SSE dừng → `onTermination` của luồng huỷ Task của `HTTPCIClient`
   → URLSession đóng kết nối.

`JobsView` và `StatusView` gọi `keepUpdated` trong `.task`; huỷ Task cha thì cả hai Task con (nghe luồng, tải lại
định kỳ) bị huỷ. Vì rời tab là đóng luồng, lúc quay lại tab có thể đã lỡ job mới (ví dụ vừa bấm Build ở tab Build):
`JobsView` gọi `keepUpdated(every:catchUp: true)` khi danh sách đã tải từ trước, và `catchUp` tải lại trang đầu ngay
thay vì chờ lần tải lại định kỳ đầu tiên. Lần đầu mở tab thì không, vì `.task` vừa tải xong. Test `leavingScreenClosesStream` và `jobListAppliesStreamedChanges` kiểm tra kết nối đã đóng.

## Chạy test

```powershell
swift test --package-path Packages/CIKit --filter "SSEParserTests|StreamEventDecodingTests|JobListUpsertTests|HTTPEventStreamTests|DemoEventStreamTests|LiveLogStreamTests|StatusStreamViewModelTests|RetryBackoffTests"
```

| Nhóm test | File | Kiểm tra |
| --- | --- | --- |
| `SSEParserTests` | `Tests/CIModelsTests/ServerSentEventsTests.swift` | Ví dụ của máy chủ; nhiều dòng `data`; một dấu cách; CR, LF, CRLF (cả CRLF bị cắt đôi); chú thích; `id` không có `data`; byte đến lẻ tẻ; frame dở dang; BOM; `retry`; `id` có NUL |
| `StreamEventDecodingTests`, `JobListUpsertTests` | như trên | Đọc mọi loại sự kiện; `seq` và vị trí byte từ `id`; loại lạ; JSON hỏng; áp `job_upsert` vào danh sách (thay tại chỗ, thêm lên đầu, bỏ job cũ, theo bộ lọc) |
| `HTTPEventStreamTests` | `Tests/CINetworkingTests/EventStreamTests.swift` | URL, `raw=1`, `Last-Event-ID`, `Accept`; key chỉ trong header; 404 và `Content-Type` sai là "không hỗ trợ"; frame hỏng |
| `DemoEventStreamTests` | như trên | Máy chủ giả lập: job xong gửi cả log rồi `finished`; nối lại từ byte 10; job không có; mất mạng giả |
| `LiveLogStreamTests` | `Tests/CIFeaturesTests/LiveUpdatesTests.swift` | Log qua luồng, không hỏi định kỳ lần nào; nối lại với `Last-Event-ID`, không trùng; đọc bù khúc hở; 404 → hỏi định kỳ; hỏng 3 lần → hỏi định kỳ; rời màn hình → đóng kết nối; sự kiện `error` không phải lỗi kết nối |
| `StatusStreamViewModelTests`, `RetryBackoffTests` | như trên | Danh sách job áp sự kiện; nối lại thì tải lại; sự kiện giữa lúc tải không mất; máy chủ cũ vẫn tự làm mới; luồng chạy thì giãn ra 30 giây; tab Máy chủ; giãn cách 1, 2, 4… 30 |

Máy chủ giả có luồng cho test là [StreamingCIAPI.swift](../Packages/CIKit/Tests/CIFeaturesTests/Support/StreamingCIAPI.swift):
mỗi lần app mở luồng là một `Connection` test tự `send`, `drop` (rớt), `close`. Thời gian chờ trước khi nối lại
chạy bằng `ManualClock` như Bài 26, nên không test nào chờ 1 giây thật.

## CI kiểm chứng thế nào

- **Job Lint (Linux)**: `swift test` như trên Windows. `HTTPCIClient` đi đường của Windows/Linux (đọc hết câu trả lời).
- **Job test (macOS, Simulator)**: biên dịch app với Swift 6 (lỗi `Sendable`, actor isolation là lỗi biên dịch) và
  chạy các target test của CIKit có trong scheme, trong đó có `CINetworkingTests`: lúc này `HTTPEventStreamTests`
  đi đường thật của iOS (`URLSession.bytes(for:)` qua `StubURLProtocol`).
- **UI test** [LiveLogTests.swift](../CIAppUITests/LiveLogTests.swift): máy chủ giả lập có luồng, nên dòng log
  mới của job 108 ("Building for Apple TV") giờ đến qua SSE của `DemoCIServer` thay vì hỏi định kỳ. Thời gian vẫn
  như cũ (một dòng mỗi 2 giây) nên test và ảnh `36-log-truc-tiep` không đổi.

## Giới hạn

- **Windows/Linux:** FoundationNetworking không có `URLSession.bytes(for:)`. Bản thay thế trong `HTTPCIClient` đọc
  **hết** câu trả lời rồi mới tách frame: đúng với câu trả lời dựng sẵn trong test (có kết thúc), nhưng với máy chủ
  thật thì phải chờ luồng đóng. App chỉ chạy trên iOS nên không đi đường này; muốn thử luồng thật trên Windows thì
  dùng `curl -N` (xem bài tập).
- Job 108 của máy chủ giả lập in hết kịch bản rồi đứng ở trạng thái "đang chạy", không gửi `finished` (để các UI
  test và ảnh chụp mở job 108 luôn thấy job đang chạy). Job tạo trong phiên demo (Build, Chạy lại) thì chạy xong và
  luồng gửi `finished`.
- Màn chi tiết job vẫn hỏi lại trạng thái job mỗi 3 giây (`JobDetailViewModel`); chưa chuyển sang luồng.
- Đoạn log trong JSON là chuỗi Unicode. Nếu máy chủ cắt một ký tự nhiều byte ra hai đoạn, số byte app đếm được có
  thể lệch vị trí byte của máy chủ; khi đó `deliverStreamed` thấy "hở" và đọc bù bằng `api.log`, tự sửa lại.

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [ServerSentEvents.swift](../Packages/CIKit/Sources/CIModels/ServerSentEvents.swift): `SSEParser.push(_:)`, `parse(line:)`, `dispatch()`.
2. [StreamEvents.swift](../Packages/CIKit/Sources/CIModels/StreamEvents.swift): `JobStreamEvent(frame:)`, `parseID`, `StatusStreamEvent`.
3. [CIAPI.swift](../Packages/CIKit/Sources/CINetworking/CIAPI.swift): `jobEvents`, `statusEvents`, bản mặc định trong `extension`, `meansStreamUnavailable`.
4. [HTTPCIClient.swift](../Packages/CIKit/Sources/CINetworking/HTTPCIClient.swift): `eventStream` (`makeStream`, `onTermination`), `readEvents` (hai nhánh `#if canImport(Darwin)`), `checkEventStream`.
5. [LiveLogHub.swift](../Packages/CIKit/Sources/CIFeatures/JobDetail/LiveLogHub.swift): `run`, `stream`, `handle`, `deliverStreamed`.
6. [StatusEventFollower.swift](../Packages/CIKit/Sources/CIFeatures/Streaming/StatusEventFollower.swift) và [RetryBackoff.swift](../Packages/CIKit/Sources/CIFeatures/Streaming/RetryBackoff.swift), rồi `keepUpdated` trong [JobsViewModel.swift](../Packages/CIKit/Sources/CIFeatures/Jobs/JobsViewModel.swift) và [StatusViewModel.swift](../Packages/CIKit/Sources/CIFeatures/Status/StatusViewModel.swift).
7. [DemoCIServer.swift](../Packages/CIKit/Sources/CINetworking/DemoCIServer.swift): phần "Luồng sự kiện giả lập".

**Bài tập (làm được trên Windows):**

1. **Bỏ chống trùng log.** Trong `LiveLogHub.deliverStreamed`, đổi `Data(data.suffix(end - offset))` thành `data`.
   Chạy `swift test --package-path Packages/CIKit --filter LiveLogStreamTests`:
   `reconnectsWithLastEventIDWithoutDuplicates` và `catchesUpMissingLogWithOneRead` đỏ. Trả lại.
   Gợi ý: máy chủ gửi thừa sau khi nối lại; đoạn `2..6` khi app đã có 4 byte thì phần nào là mới?
2. **Quên gửi Last-Event-ID.** Trong `HTTPCIClient.jobEvents`, xoá dòng
   `streamRequest.setValue(lastEventID, forHTTPHeaderField: Header.lastEventID)`. Chạy
   `--filter HTTPEventStreamTests`: `readsJobStreamAndSendsLastEventID` đỏ. Trả lại.
   Gợi ý: không có header thì máy chủ phát lại từ đâu? App sẽ thấy gì (đọc lại mục "Nối lại bằng Last-Event-ID")?
3. **Quên tải lại khi nối lại.** Trong `JobsViewModel.followServerEvents`, đổi `reconnected: { await refreshHead() }`
   thành `reconnected: {}`. Chạy `--filter StatusStreamViewModelTests`: `reconnectReloadsJobList` đỏ. Trả lại.
   Gợi ý: vì sao luồng job không cần bước này mà luồng trạng thái lại cần?
4. **Mở rộng: thêm jitter.** Cho `RetryBackoff` nhận thêm một hàm sinh số ngẫu nhiên (`() -> Double`, mặc định
   `Double.random(in: 0..<1)`), và cộng thêm tối đa 20% vào mỗi lần chờ. Viết test trong `RetryBackoffTests` truyền
   hàm trả số cố định (ví dụ luôn `0.5`) và kiểm tra 1,1 s, 2,2 s, 4,4 s…
   Gợi ý: hàm phải `@Sendable` vì `RetryBackoff` là `Sendable`; giữ `maximum` là trần sau khi cộng.
5. **Thử với máy chủ thật (không bắt buộc).** Nếu có máy chủ CI đang chạy job, mở PowerShell:
   `curl.exe -N "https://<máy-chủ>/api/v1/jobs/<mã-job>/events?raw=1"` để xem từng frame đến, cả dòng `: keepalive`
   mỗi 15 giây. Không đưa địa chỉ máy chủ thật vào code hay tài liệu của repo.

**Tự kiểm tra:**

1. SSE khác hỏi định kỳ và WebSocket ở đâu? Vì sao app này chọn SSE, và vì sao vẫn giữ hỏi định kỳ?
2. Vì sao không đọc luồng bằng `bytes.lines`?
3. `id: 7/2048` nghĩa là gì? Nối lại với id đó thì máy chủ gửi gì, và app làm gì nếu máy chủ vẫn gửi thừa?
4. Vì sao luồng trạng thái cần tải lại danh sách sau khi nối lại, còn luồng job thì không?
5. Lỗi nào làm app thôi luồng ngay, lỗi nào làm app nối lại? Vì sao không thử lại mãi?
6. Vì sao `EventSource` của trình duyệt cần stream token, còn app iOS gửi thẳng API key được, và gửi ở đâu?
7. Rời màn hình thì kết nối SSE đóng lại nhờ những bước nào?

<details>
<summary>Gợi ý trả lời</summary>

1. Hỏi định kỳ: app hỏi, trễ tới một chu kỳ; SSE: máy chủ đẩy một chiều qua HTTP thường, có sẵn cách nối lại;
   WebSocket: hai chiều, giao thức riêng. App chỉ cần nghe nên SSE đủ; hỏi định kỳ để dự phòng máy chủ cũ, mạng
   chặn kết nối dài, hay lỡ sự kiện.
2. `lines` bỏ dòng trống, mà dòng trống là chỗ kết thúc frame.
3. Sự kiện số 7, log đã gửi tới byte 2048. Máy chủ phát tiếp từ sau sự kiện 7 và từ byte 2048; gửi thừa thì app
   so vị trí byte và bỏ phần đã có.
4. Luồng trạng thái không phát lại (`id` luôn 0): những gì đổi trong lúc rớt sẽ không bao giờ đến. Luồng job phát
   lại theo `Last-Event-ID`.
5. Thôi ngay: 404/405/406/501, sai `Content-Type`, JSON không đọc được, không hỗ trợ (thử lại cũng vô ích). Nối
   lại: mất mạng, luồng đóng giữa chừng. Hỏng 3 lần liền thì thôi, vì có thể mạng chặn kết nối dài; hỏi định kỳ
   chắc ăn hơn.
6. `EventSource` không đặt được header, mà key không được nằm trong URL. App tự dựng `URLRequest` nên đặt
   `X-API-Key` trong header.
7. SwiftUI huỷ `.task` → `for await` dừng → `onTermination` của hub → huỷ Task đọc → `onTermination` của luồng SSE
   → huỷ Task của `HTTPCIClient` → URLSession đóng kết nối.

</details>
