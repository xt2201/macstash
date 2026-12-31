# Lịch Sử Phiên Bản & Tính Năng Mới

## Phiên bản 2.31.1 (2026-12-31)

### An Toàn `Cmd + Click`, Chống Tự Hủy Phím Tắt & Nâng Cấp Nhận Diện Trackpad Pad

- **Bảo vệ `Cmd + Click`, `Cmd + Scroll` và `Cmd + Pinch`**: Trackpad Pad chuyển sang mặc định tắt (opt-in) với độ trễ kích hoạt `0.12s`, miễn trừ ngón tay đã đặt sẵn trên trackpad trước khi nhấn modifier, luôn cho cử chỉ đa ngón (cuộn/zoom 2 ngón) đi qua và nhường ngay khi nhấn click vật lý lúc đang ở trạng thái chờ.
- **Chống tự hủy khi gửi phím tắt tổng hợp**: `switchTabs`, `switchWindows` và `sendKeyChord` dùng nguồn `CGEventSource(.privateState)` có gắn thẻ nội bộ để vuốt liên tiếp nhiều nấc không làm tắt HUD hay nhiễm cờ `Command`.
- **Tách bạch kênh nhập liệu Trainer**: Khi không giữ phím bổ trợ chỉ dùng nét kéo trên ô vẽ; khi giữ phím bổ trợ mới thu raw multitouch và ẩn HUD nổi, triệt tiêu ghi đúp mẫu và cướp chuột.
- **Ổn định phần cứng & Recognizer**: Chống race condition `stop -> start` trong `MultitouchBridge`, đổi waveform ID `MTActuator` sang `3/6`, sửa toán học góc 90 độ (`hypot`/`atan2`), nhận diện 2 chiều cho `Circle` và `Crescent`, cache feature vector và chuyển ghi tắt/bật micro CoreAudio ra khỏi main thread.

---

## Phiên bản 2.31.0 (2026-12-31)

### Bề Mặt Điều Khiển Trackpad Pad, Cử Chỉ Vẽ Hình Mẫu & Bố Cục Theo Ứng Dụng

- **Trackpad Pad Kích Hoạt Bằng Phím Bổ Trợ**: Nhấn giữ `Command` (có thể tùy chỉnh trong Cài đặt) để biến MacBook Trackpad hoặc Magic Trackpad gắn ngoài thành bảng điều khiển ảo 4 vùng: hàng nút phía trên, thanh trượt dọc độ sáng/âm lượng, thanh ngang đáy tùy biến và vùng trung tâm vẽ cử chỉ. Nhấn bất kỳ phím ký tự nào (`Cmd+C`, `Cmd+V`, `Cmd+Tab`) sẽ tự tạm dừng ngay để không xung đột phím tắt.
- **HUD Nổi Liquid Glass Thời Gian Thực**: Hiển thị vị trí ngón tay, highlight vùng chạm, vệt sáng nét vẽ và nhãn xác nhận hành động trên panel nổi không cướp focus trên mọi Space và màn hình toàn phần.
- **Nhận Diện Hình Vẽ `$1 Unistroke + Protractor` & Dạy 3 Mẫu**: Tự dạy hình mẫu mới bằng cách vẽ 3 lần (kéo chuột hoặc vẽ trực tiếp trên trackpad) kèm chấm điểm độ đồng nhất và chế độ thử nhận diện. Tích hợp sẵn 4 hình mẫu: Chế độ tối (`Crescent`), Giữ máy thức (`Circle`), Tắt mic (`Checkmark`) và Chụp màn hình (`Bolt`).
- **Bố Cục Theo Ứng Dụng & Tắt Mic CoreAudio**: Tự đổi pad theo ứng dụng đang mở (`General`, `Coding`, `Media`, `Meeting` hoặc gắn app riêng), hỗ trợ tắt/bật micro qua CoreAudio, mở ứng dụng, tệp/thư mục/URL và gửi phím tắt.
- **Hướng Dẫn Quyền macOS 27**: Bổ sung ghi chú tên quyền `"Kiểm soát thiết bị và Quyền truy cập dữ liệu"` trên macOS 27+.

---

## Phiên bản 2.30.1 (2026-12-29)

### Khắc Phục Triệt Để Kẹt Bấm Lại, Chồng Lấn Edge Slider & Co Giãn Động Quick Hub

- **Bấm Lại / Giữ Mượt Mà 100%**: Chuyển cơ chế chạm (`Tắt tiếng / Tắt sáng 0% / Phát-Tạm dừng`) và nhấn giữ `0.35s` ở vòng tròn trung tâm sang state machine AppKit chuẩn xác trong `PassThroughHostingView` (`CornerHubPressState`), triệt tiêu lỗi kẹt thao tác sau khi mở Quick Hub.
- **Chống Chồng Lấn Tuyệt Đối Với Edge Slider**: Tự động ẩn và chặn Edge Slider bật đè khi Corner Dial hoặc Quick Hub đang mở; bổ sung tự chuyển xếp dọc trên màn hình hẹp hoặc khi đặt kích thước dial lớn.
- **Co Giãn Động & Chống Race Khi Đóng/Mở Nhanh**: Thêm `presentationGeneration` tránh animation đóng cũ ẩn nhầm Quick Hub mới mở và tự cập nhật chiều cao bảng khi mở mục `Ảo` hoặc tải xong chip Bluetooth.

---

## Phiên bản 2.30.0 (2026-12-29)

### Nhấn Giữ 0.35s Mở Quick Hub, Chạm Để Bật/Tắt Đồng Nhất & Bố Cục Không Chồng Lấn

- **Chạm Để Bật/Tắt Đồng Nhất + Nhấn Giữ `0.35s`**: Bỏ hoàn toàn mũi tên `^` trên icon loa. Chạm nhanh vào vòng tròn trung tâm ở mọi góc đều bật/tắt ngay tính năng chính (Tắt/bật tiếng, Tắt sáng 0%, Phát/Tạm dừng, Pomodoro, Giữ máy thức, Đèn bàn phím); nhấn giữ `0.35s` sẽ chạy vòng sáng tiến trình quanh viền rồi mở mượt Quick Hub.
- **Đặt Quick Hub Tách Bạch Hoàn Toàn**: Căn bảng Quick Hub nằm gọn bên ngoài bán kính dial (`dialSize + dialGap`), loại bỏ hoàn toàn hiện tượng đè lên Corner Dial hoặc Edge Slider.
- **Tối Ưu Bluetooth & Nguồn Âm Thanh**: Gom các thiết bị âm thanh ảo (Teams, Messenger Loopback, BlackHole) vào nút thu gọn `Ảo` để ưu tiên loa thật / AirPods, đồng thời bổ sung chip kết nối/ngắt nhanh từng thiết bị Bluetooth đã ghép đôi.

---

## Phiên bản 2.29.0 (2026-12-29)

### Nâng Cấp Kho Ảnh Chụp: Phím Tắt Không Cần Quyền, FSEvents, OCR Revision 3 & Kéo Thả Đa Ứng Dụng

- **Phím Tắt Toàn Hệ Thống Không Cần Quyền (`Carbon RegisterEventHotKey`)**: Mở Kho ảnh chụp (`Option+S`), Bảng nhanh con trỏ và Second Dock (`Control+Option+D`) hoạt động ngay lập tức mà không cần xin quyền Accessibility/Input Monitoring, đồng thời chặn phím rò rỉ (nhấn `Option+S` sẽ không còn gõ ra ký tự `ß` trong ứng dụng nền).
- **Theo Dõi Thư Mục Bằng `FSEvents`**: Nâng cấp từ `DispatchSource` sang `FSEventStream` cấp độ tệp để bắt chính xác các ảnh chụp ghi nguyên tử (atomic rename) trên macOS Sequoia và tự lọc tệp ẩn / tệp tạm.
- **OCR `Vision Revision 3` Chuẩn Thứ Tự Đọc & Bộ Nhớ Đệm**: Ghim `VNRecognizeTextRequestRevision3` kèm xử lý xoay EXIF giúp nhận diện dấu tiếng Việt chính xác hơn, tự sắp xếp văn bản theo hàng từ trên xuống / trái sang phải và lưu cache giúp bấm OCR lại phản hồi tức thì.
- **Kéo Thả & Sao Chép Đa Biểu Diễn (`fileURL + PNG + TIFF`)**: Kéo thả hoặc copy ảnh giờ cung cấp đồng thời cả đường dẫn tệp, PNG và TIFF giúp dán/thả mượt vào Slack, Discord, Chrome, Notion, Mail và Finder. Hình thu nhỏ bám đúng tâm con trỏ không nhảy vị trí khi bắt đầu kéo.
- **Xem Trước Tương Tác Trực Tiếp**: Cửa sổ xem trước ảnh khi di chuột có khoảng đệm giữ mở mượt mà kèm thanh nút Copy, OCR, Mở và Hiện trong Finder.

---

## Phiên bản 2.28.0 (2026-12-29)

### Ngăn Mở Rộng Corner Quick Hub, Bật/Tắt Bluetooth & Thao Tác Thông Minh Cho Từng Góc

- **Mở Rộng Điều Khiển Âm Thanh & Bluetooth**: Nhấn vào icon loa ở tâm Corner Dial Âm lượng sẽ mở nổi bảng Liquid Glass 2.0 **Quick Hub** ngay cạnh góc màn hình với thanh kéo âm lượng, nút tắt tiếng nhanh, **công tắc bật/tắt Bluetooth** (tải symbol `IOBluetooth` an toàn kèm fallback mở Cài đặt hệ thống), **chọn nguồn âm thanh đầu ra CoreAudio** tự phân loại icon (AirPods, tai nghe, loa trong, màn hình/HDMI, USB), và dải điều khiển nhạc mini.
- **Tính Năng Thông Minh Khi Nhấn Icon Trung Tâm Ở Mọi Góc**:
  - **Độ sáng màn hình**: Nhấn để **tắt hẳn ánh sáng (0% Blackout)** và tự nhớ mức sáng cũ để bật lại (tự khôi phục khi nhấn lại, kéo thanh trượt, nhấn phím F2 hoặc thoát app). Nhấn chuột phải hoặc nút vệ tinh để mở bảng chỉnh từng màn hình, preset `25/50/75/100%` và Ngủ màn hình.
  - **Media / Audio**: Nhấn trực tiếp để **Phát / Tạm dừng** tức thì kèm icon trạng thái trực quan; nhấn chuột phải để mở Quick Hub Âm thanh & Bluetooth.
  - **Pomodoro, Giữ máy thức & Đèn bàn phím**: Giữ thao tác bật/tắt nhanh khi nhấn trái, đồng thời mở bảng preset chuyên sâu khi nhấn chuột phải hoặc nút vệ tinh.
- **Vệ Tinh Điều Khiển Mới**: Bổ sung nút vệ tinh mở Quick Hub cho Độ sáng, Đèn bàn phím và trạng thái Âm lượng khi không phát nhạc (vẫn giữ nguyên bộ `-10s / Play-Pause / +10s` khi đang có nhạc).

---

## Phiên bản 2.27.1 (2026-12-29)

### Đồng Bộ Góc Thời Gian Thực, Vuốt 2 Ngón Siêu Mượt & Redesign Liquid Glass 2.0

- **Đồng Bộ Thời Gian Thực 60Hz Trên Corner Dial & Thanh Tua (`PlaybackClockAnchor`)**: Các góc điều khiển và thanh tua media giờ nội suy liên tục theo mốc đơn điệu `MediaRemote` (`elapsed + dt * playbackRate`) trong `TimelineView` 60Hz (tự tạm dừng khi ẩn/dừng phát), hiển thị trực tiếp độ lệch giây khi tua (`+0:08` / `-0:03`), kiểm chứng chính xác theo `seekOrigin` tránh giật ngược khi tua tinh và bổ sung fallback `MRMediaRemoteSetElapsedTime`.
- **Vuốt 2 Ngón Thích Ứng Tốc Độ (`PrecisionScrubEngine`)**: Vuốt chậm cho phép chỉnh chi li dưới 1 giây (rung haptic mỗi `1s`), vẩy nhanh để tua dài (`15s`), khóa trục thông minh loại bỏ đảo chiều do rung tay chéo và co giãn độ nhạy theo độ dài bài hát.
- **Chống Giật Độ Sáng Khi Kéo Liên Tục**: Gom lệnh ghi độ sáng theo từng màn hình kèm khoảng đệm đọc ngược ngắn giúp thao tác chỉnh sáng mượt mà không bị nháy số.
- **Redesign Liquid Glass 2.0, Bento 2.0 & Calm Pro-macOS**: Tinh chỉnh vật liệu kính trong sâu hơn với viền dual-rim hairline và bóng đổ 2 tầng, nâng cấp Menu Bar popover theo bố cục Bento 2.0, đồng bộ `CenterActionBadge` theo bảng màu `DSColor` mới, và làm dịu sidebar Settings theo hướng chỉ làm nổi tab đang chọn.

---

## Phiên bản 2.27.0 (2026-12-29)

### Cải Tiến Toàn Diện UI/UX, Đồng Bộ Backend & Tối Ưu Tài Nguyên Nền

- **Điều Khiển Pomodoro Nhanh Trên Menu Bar & Đồng Bộ Đa Bề Mặt**: Bổ sung ô Pomodoro kèm ngăn kéo chuyển chế độ Tập trung / Nghỉ ngay trên Menu Bar popover, đồng bộ trực tiếp theo thời gian thực với Corner Dial, Cursor Palette, Settings và widget Pomodoro trên Second Dock qua `PomodoroSharedBridge`.
- **Sửa Cầu Nối Điều Khiển Nhạc SideDock & Tua Trực Tiếp**: Chuẩn hóa lệnh `SideDockMediaCommand` giúp các nút Phát/Tạm dừng/Chuyển bài trên Second Dock hoạt động chính xác với `NowPlayingManager`, hỗ trợ kéo tua ngay trên thanh tiến trình widget, đồng thời tắt gọi mạng tìm lời bài hát `lrclib.net` để giữ chuẩn offline 100%.
- **Lưu Trữ JSON Atomic Hợp Nhất & Xuất Chẩn Đoán**: Nâng cấp lưu trữ sang file JSON atomic (`~/Library/Application Support/MacStash/settings.json`) kèm cô lập file lỗi, tự động migrate dữ liệu cũ từ `UserDefaults`, sao lưu trọn vẹn `appProfiles` + cấu hình cạnh, và bổ sung nút Xuất báo cáo chẩn đoán đã ẩn đường dẫn cá nhân trong tab Giới thiệu.
- **Cuộn Trackpad Mượt Hơn, Tốc Độ Chuyển Động Chuẩn & Phím Tắt Second Dock**: Bổ sung `ScrollDeltaAccumulator` khắc phục kẹt nấc trên Keep Awake và Timer, sửa công thức `animationSpeedMultiplier`, nối `brightnessStepFraction` vào điều khiển độ sáng, thêm phím tắt tùy chỉnh `Control+Option+D` bật/tắt Second Dock và sửa nhãn tham chiếu `Ctrl+Opt+1-8`.
- **Giảm Tải CPU Nền & Chuẩn Lazy Permission**: Chuyển `ScreenManager` sang theo dõi chuột theo sự kiện kèm watchdog theo nhu cầu, chỉ chạy timer Pomodoro khi đang đếm, chỉ xin quyền khi người dùng chủ động thao tác, bỏ cuộn lồng nhau trong tab Second Dock và ghi nhớ vị trí cửa sổ Settings.

---

## Phiên bản 2.26.3 (2026-12-16)

### Trích Xuất OCR Tức Thì (~100ms)

- **Khắc Phục Độ Trễ OCR Hàng Chục Giây**: Loại bỏ bước tự dò toàn bộ ~25 hệ chữ của Apple Vision bằng cơ chế giới hạn ngôn ngữ rõ ràng qua `ScreenshotOCRPolicy` (`en-US`, `vi-VN` và ngôn ngữ ưu tiên hệ thống), rút ngắn thời gian OCR ảnh Retina từ ~25 giây xuống còn ~100-150ms mà vẫn giữ nguyên độ chính xác `.accurate` và đầy đủ dấu tiếng Việt.

---

## Phiên bản 2.26.2 (2026-12-15)

### Tối Ưu Độ Mượt 120Hz Khi Di Chuột Vào Second Dock

- **Loại Bỏ Giật Lag Khi Di Chuột & Phóng To Tile**: Gỡ bỏ tình trạng dựng lại toàn bộ cây SwiftUI của Dock và re-composite lớp kính nền trên mỗi khung hình, đồng thời thêm độ trễ mượt cho tooltip `NSPopover` và đồng bộ nhịp ramp theo tần số quét màn hình (lên tới 120Hz ProMotion).
- **Ổn Định Vùng Hover Khi Icon Phóng To**: Cải thiện ranh giới nhận diện con trỏ (`DockMagnificationFringePolicy`) để khi di chuột lên phần trên của icon đang phóng to không bị sụp thu nhỏ bất ngờ dưới con trỏ, đồng thời không chạy polling ở vùng rìa trong suốt ngoài Dock.
- **Tối Ưu Menu Bar & Đồng Bộ Media**: Cải thiện độ ổn định khi bấm đóng popover trên Menu Bar, cache danh sách ứng dụng đang chạy trong `AppPickerMenu` và lọc trùng trạng thái/ảnh bìa phát nhạc.

---

## Phiên bản 2.26.1 (2026-12-11)

### Phản Hồi OCR Realtime & Tối Ưu Edge Peek

- **Trạng Thái Xử Lý Tức Thì & Xem Trước Văn Bản Đã Trích Xuất**: Khi bấm nút OCR (hoặc nhấn `T`), nút bấm và thanh trạng thái lập tức chuyển sang vòng xoay đang xử lý, sau đó đổi thành dấu tick xanh kèm đoạn trích văn bản vừa chép vào Clipboard (hoặc cảnh báo cam/đỏ nếu ảnh không có chữ hoặc lỗi).
- **Trạng Thái Trực Tiếp & Giữ Thời Gian Trên Edge Peek**: Thẻ tự hé ở cạnh màn hình giờ hiển thị trực tiếp trạng thái Copy/OCR, tự tạm dừng đếm ngược khi đang OCR và gia hạn hiển thị sau khi hoàn tất để bạn biết chắc chắn kết quả mà không cần bấm thử `Cmd+V`.

---

## Phiên bản 2.26.0 (2026-12-10)

### Kho Ảnh Chụp (Screenshot Shelf): Xem Nhanh, Kéo Thả Native & OCR Cục Bộ

- **Mở Kho Ảnh Chụp Tại Con Trỏ (`Option+S`)**: Bật ngay thanh dải ngang hoặc lưới Liquid Glass chứa ảnh chụp và video quay màn hình gần nhất ngay tại vị trí chuột mà không làm mất focus của ứng dụng nền.
- **Tự Động Đọc `com.apple.screencapture` & Lazy TCC**: Tự nhận diện thư mục chụp màn hình của macOS (hỗ trợ `~` và fallback `~/Desktop`), cho phép chọn thư mục tùy chỉnh qua `NSOpenPanel` kèm bookmark an toàn và banner hướng dẫn cấp quyền khi macOS chặn đọc thư mục.
- **Kéo Thả Native & Hover Preview**: Kéo đơn hoặc chọn nhiều tệp (`Cmd`/`Shift`) thả trực tiếp sang Slack, Figma, Chrome ngay từ cú nhấp đầu tiên (tự làm mờ shelf khi kéo ra ngoài); di chuột hoặc nhấn `Space` để xem trước ảnh độ phân giải cao và video lặp tắt tiếng.
- **Micro-Features Tối Ưu Workflow**: Tự hé **Auto-Peek Edge Pill** ở cạnh màn hình khi có ảnh/video mới, **Quick OCR** cục bộ qua Apple Vision (`T`), **Smart Copy** (`Cmd+C`), **Ghim lên đầu** (`P`), **Chia sẻ hệ thống**, và điều hướng đầy đủ bằng bàn phím.
- **Dọn Dẹp Phím Tắt**: Gỡ bỏ phím tắt bật/tắt vòng xoay góc cũ và `Control+Option+D`, gán `Option+S` cho **Kho Ảnh Chụp**.

---

## Phiên bản 2.25.3 (2026-12-10)

### Bộ Phân Tích Sóng Nhạc 7 Dải Tần Thực Tế & Equalizer Canvas Cân Đối

- **FFT 2048 Điểm Ngoài IOProc & Chia 7 Dải Tần Logarit**: Nâng cấp CoreAudio Process Tap lên phân giải `2048` điểm (`35 Hz - 12.5 kHz`), loại trừ PID của chính Stash, tự khởi động lại khi đổi thiết bị xuất âm thanh (loa/tai nghe Bluetooth) và bám sàn AGC `-58 dB` để nhảy trọn biên độ cả với bài phát ở âm lượng vừa phải.
- **Equalizer 7 Thanh Canvas Cân Đối & Tách Luồng 60fps**: Thiết kế lại `DancingVisualizerView` dạng 7 thanh pill sắc nét nở đối xứng quanh tâm Y (`22pt`), căn thẳng hàng cân đối cạnh cụm nút điều khiển trong `MenuBarNowPlayingCard`, `EdgeMediaIslandView` và `EdgeMediaControlView`, tách hoàn toàn cập nhật 60fps qua `AudioSpectrumStore` để không gây render lại thẻ nhạc.

---

## Phiên bản 2.25.2 (2026-12-10)

### Đồng Bộ Ảnh Bìa Nhạc Nhanh & Ổn Định Tuyệt Đối

- **Nén Ảnh Gọn & Giải Mã Ngoài Main Thread**: Ảnh bìa kích thước lớn được thu gọn qua `ImageIO` (`256px` JPEG) ngay trong `MacStashNowPlaying`, đồng thời toàn bộ quá trình parse JSON, giải mã ảnh và trích xuất màu nền được đưa sang `decodeQueue` giúp giao diện mượt và đồng bộ tức thì.
- **Khắc Phục Mất Ảnh Khi Chuyển Bài**: Sửa lỗi ghi đè chữ ký cache khiến payload `sessions` mất `artworkBase64` khi đổi bài, bổ sung thông báo thay đổi artwork riêng của MediaRemote kèm retry nhanh (`+0.22s`, `+0.55s`), cơ chế tự phục hồi `.requestRefresh` và LRU cache 24 bài hát.
- **Fallback Tự Động Cho Apple Music & Spotify**: Tự động lấy ảnh bìa qua AppleScript / URLSession ở nền nếu MediaRemote chưa trả ảnh cho Apple Music hoặc Spotify.

---

## Phiên bản 2.25.1 (2026-12-10)

### Tự Tắt Khi Bấm Ra Ngoài, Xử Lý Khoảng Trống Popover & Đồng Bộ Công Tắc Gập Nắp

- **Tự Động Đóng Khi Bấm Ra Ngoài Popover**: Bấm vào bất kỳ vùng nào ngoài khung Stash trên Menu Bar (hoặc chuyển sang ứng dụng khác) sẽ đóng popover ngay lập tức như các app macOS chuẩn.
- **Loại Bỏ Khoảng Trống Phía Trên & Mất Thanh Độ Sáng**: Đo chiều cao nội dung chính xác và cố định khung cuộn căn đỉnh (`alignment: .top`) giúp khung Keep Awake mở rộng mượt mà, không để khoảng đen thừa ở đầu popover và luôn giữ hiển thị thanh độ sáng màn hình.
- **Hết Cắt Chữ Badge & Đồng Bộ Trạng Thái Gập Nắp**: Di chuyển huy hiệu `Đang chống ngủ` vào ngay hàng `Gập nắp vẫn chạy` để không bị cắt `Đang chống...` và đồng bộ công tắc đúng theo `pmset -g` thực tế.

---

## Phiên bản 2.25.0 (2026-12-09)

### Chế Độ Gập Nắp Vẫn Chạy Thực Thụ (`pmset`) & Thiết Kế Lại Bảng Tùy Chọn Keep Awake

- **Chống Ngủ Khi Gập MacBook (`pmset -a disablesleep`)**: MacBook thực sự tiếp tục chạy tác vụ nền ngay cả khi gập màn hình, đi kèm huy hiệu trạng thái phần cứng trực tiếp, tự khôi phục ngủ bình thường khi tắt/hết giờ/pin yếu/thoát app và tự kiểm tra phục hồi khi mở lại app.
- **Giao Diện Keep Awake Inline Không Cắt Chữ**: Tách riêng `KeepAwakeOptionsDrawer` chuẩn Apple HIG với hai nút chế độ màn hình ngắn gọn + chú thích đầy đủ không bị dấu `...`, nút gạt `.switch` chuẩn macOS và công tắc **Gập nắp vẫn chạy** riêng biệt.

---

## Phiên bản 2.24.2 (2026-12-09)

### Mở Nhanh Menu Bar Không Lag, Bấm 2 Ngón Giữ Máy Thức & Ngăn Kéo Tùy Chọn Inline

- **Phản Hồi Menu Bar Tức Thì**: Loại bỏ các tác vụ CoreAudio, LaunchServices và MediaRemote chặn Main Thread khi bấm mở, đồng thời sửa xung đột `.leftMouseDown` của `.transient` để bấm là mở ngay mọi lúc.
- **Bấm 2 Ngón Kích Hoạt Keep Awake & Đổi Màu Logo**: Bấm 2 ngón (chuột phải) trực tiếp lên logo Stash trên thanh menu bar để bật/tắt nhanh chế độ giữ máy thức; logo tự động chuyển sang màu cam hổ phách nổi bật khi đang hoạt động.
- **Ngăn Kéo Keep Awake Inline**: Bấm mũi tên trên nút Giữ máy luôn thức sẽ mở bảng tùy chọn Liquid Glass ngay trong popover, cho phép chỉnh liên tiếp nhiều thông số mà không bị tắt cửa sổ.

---

## Phiên bản 2.24.1 (2026-12-09)

### Đồng Bộ Tức Thì Quyền Lịch/Nhắc Nhở & Toàn Bộ Cấu Hình Dock Mặc Định macOS

- **Tự Động Cập Nhật Widget Sau Khi Cấp Quyền**: Widget Lịch và Nhắc nhở nay tự động phát hiện trạng thái cấp quyền mới ngay khi quay lại ứng dụng hoặc trong vòng 1.5 giây trên màn hình, tải ngay sự kiện mà không cần khởi động lại.
- **Đồng Bộ Chuẩn Cấu Hình Dock Mặc Định macOS**: Thanh Dock phụ tự động đồng bộ `autohide`, `autohide-delay` (độ trễ ẩn/hiện), `autohide-time-modifier` (tốc độ hiệu ứng trượt), chỉ báo ứng dụng đang chạy và cập nhật trực tiếp khi cấu hình Dock macOS thay đổi (kèm nút **Sync Now** trong Cài đặt).

---

## Phiên bản 2.24.0 (2026-12-09)

### Quyền Truy Cập Thanh Dock Phụ, Keep Awake Chuẩn Vorssaint & Vuốt 2 Ngón Trên Thanh Trượt

- **Cấp Quyền Lịch / Nhắc Nhở / Thời Tiết Cho Thanh Dock Phụ**: Bổ sung đầy đủ khóa mô tả quyền hệ thống trong `Info.plist`, thêm bảng trạng thái Quyền truy cập ngay trong Cài đặt -> Thanh Dock, thiết kế lại giao diện cấp quyền trực quan (EN/VI) và kích hoạt hộp thoại xin quyền ngay khi bấm vào tiện ích Lịch/Nhắc nhở chưa cấp quyền.
- **Nút Giữ Máy Luôn Thức Bấm Mượt & Tính Năng Chuẩn Vorssaint**: Nút `Giữ máy luôn thức` hỗ trợ bấm trực tiếp để Bật/Tắt tức thì kèm menu chọn nhanh thời lượng (`15m`–`5h`, `∞`), chọn chế độ (`Giữ màn hình & Mac thức` hoặc `Cho phép tắt màn hình`), tự bật khi cắm sạc / gắn màn hình ngoài, bảo vệ tự tắt dưới 20% pin và tự khôi phục phiên khi mở lại app.
- **Vuốt 2 Ngón Trái/Phải Trên Thanh Trượt & Tua Nhạc**: Hỗ trợ vuốt hai ngón sang trái/phải trực tiếp trên thanh Âm lượng, Độ sáng màn hình, Đèn nền bàn phím và thanh tua Audio để điều chỉnh mượt với phản hồi xúc giác (haptic).

---

## Phiên bản 2.23.2 (2026-12-09)

### Sửa Tràn Thanh Menu Bar, Đồng Bộ Nút Tắt/Bật Nhanh & Cân Đối Lưới Menu Bar

- **Không Che Khuất Thanh Menu Bar**: Cửa sổ Menu Bar nay neo trực tiếp dưới biểu tượng status bar, đồng bộ kích thước trước khi hiển thị và kẹp chặt biên `visibleFrame.maxY` để không bao giờ tràn lên che thanh menu bar trên MacBook.
- **Đồng Bộ & Hoạt Động Thực Tế Các Nút Nhanh**: Sửa nút `La bàn` và `Khởi chạy` để đóng popover và mở công cụ ngay lập tức, đồng thời đồng bộ hai chiều trạng thái `Thanh Dock phụ` giữa `SideDockManager`, `SideDockEngineCoordinator` và lưới Menu Bar.
- **Lưới 2 Cột Cân Đối & Đồng Bộ Nền Pill**: Chuyển lưới nút tiện ích sang `LazyVGrid` 2 cột bằng nhau tuyệt đối và dùng chung khung Liquid Glass `32pt` cho cả 6 nút bao gồm `Giữ máy luôn thức`.

---

## Phiên bản 2.23.1 (2026-12-08)

### Ghim Nguồn Phát Khi Bấm Play/Pause & Đồng Bộ AppleScript

- **Không Nhảy Nguồn Khi Bấm Pause**: Bấm Play/Pause, Next/Prev hoặc kéo thanh tua sẽ tự ghim phiên hiện tại trong suốt phiên mở thẻ, tránh tự nhảy sang audio khác ngay sau khi bạn vừa tạm dừng bài đang nghe.
- **Cô Lập Điều Khiển Apple Music / Spotify**: Các lệnh Play/Pause/Next/Previous cho Apple Music và Spotify chạy trực tiếp qua AppleScript kèm `syncNow()` sau khi hoàn tất, đảm bảo bấm ở nguồn nào chỉ tác động đúng nguồn đó.

---

## Phiên bản 2.23.0 (2026-12-08)

### Nhận Diện Apple Music, Cô Lập Từng Trình Phát & Sóng Nhạc FFT Thực Tế

- **Apple Music & Điều Khiển Đúng Từng Trình Phát**: Sửa phân giải `MRPlayer` để nhận diện đầy đủ Apple Music (`Nhạc`) bên cạnh các tab trình duyệt, đồng thời cô lập hoàn toàn lệnh Play/Pause/Tua theo đúng PID đang chọn.
- **Mặc Định Nguồn Đang Phát & Sóng Nhạc Theo Audio Thực**: Tự động đồng bộ và chọn nguồn đang phát mỗi khi mở Menu Bar hoặc Edge Dynamic Island, hiển thị tên ứng dụng nguồn khi có nhiều audio, và phân tích phổ tần số CoreAudio (`CATapDescription` + `vDSP` FFT) nhảy đúng theo nhịp nhạc thực tế.

---

## Phiên bản 2.22.2 (2026-12-08)

### Đồng Bộ Realtime, Cô Lập Play/Pause & Tái Cấu Trúc Thanh Tua Chuẩn Senior

- **Play/Pause Chính Xác & Đồng Bộ Realtime 1.5s**: Khử lỗi nhảy nhầm trạng thái Play/Pause giữa các tiến trình cùng bundle (ví dụ tab trình duyệt và `WebKit.GPU`), dịch lệnh `Play(0)` / `Pause(1)` riêng biệt cho từng PID, giữ cố định thứ tự chấm phiên khi đổi trạng thái và đồng bộ vị trí tua tức thì ngay khi trình phát xác nhận.
- **Thanh Tua Hợp Nhất & Vuốt Toàn Thẻ**: Gom toàn bộ logic thanh tua về `MediaScrubberBarView` kèm con trỏ bàn tay khi di chuột, đồng thời mở rộng vùng vuốt 2 ngón đổi nguồn audio ra toàn bộ thẻ Đang phát trên Menu Bar và Edge Dynamic Island.

---

## Phiên bản 2.22.1 (2026-12-08)

### Sửa Dứt Điểm Tua Audio, Vuốt 2 Ngón & Lọc Trùng Phiên WebKit

- **Thanh Tua Audio Chuẩn AppKit**: Nâng cấp thanh tua trong thẻ Đang phát ở Menu Bar và Edge Bar bằng `ScrubberInteractionOverlay` (`trackEvents`), giúp bấm để nhảy tới vị trí hoặc kéo tua mượt mà ngay cả trong popover và panel không chiếm tiêu điểm.
- **Vuốt 2 Ngón & Chống Trùng Phiên WebKit.GPU**: Chuyển cơ chế bắt cử chỉ vuốt dọc 2 ngón sang local scroll monitor trong suốt (không che nút bấm), loại bỏ các phiên `com.apple.WebKit.GPU` bị nhân bản từ tiến trình phụ khác, tự động chuyển sang nguồn phát mới khi phiên cũ đang tạm dừng và tăng độ nảy sóng nhạc 30fps.

---

## Phiên bản 2.22.0 (2026-12-08)

### Chuyển Đổi Đa Nguồn Audio Bằng Vuốt 2 Ngón & Sửa Sóng Nhạc 30fps

- **Đa Nguồn Audio & Vuốt 2 Ngón Lên/Xuống**: Khi có nhiều trình phát nhạc hoặc tab trình duyệt cùng mở, vuốt 2 ngón lên/xuống trên thẻ Đang phát ở Menu Bar hoặc Edge Dynamic Island để chuyển đổi giữa các nguồn phát với hiệu ứng trượt dọc và chấm chỉ báo trang.
- **Sửa Dứt Điểm Sóng Nhạc 30fps & Tua Audio Trình Duyệt**: Gắn trực tiếp lifecycle `NSPopover` với rhythm engine, ưu tiên trình phát đang Play, bảo toàn `MRPlayer` mặc định và fallback lệnh tua theo `responseStatuses`.

---

## Phiên bản 2.21.4 (2026-12-08)

### Tua Nhạc Trực Tiếp & Sóng Nhạc Nhảy Theo Beat Trên Menu Bar

- **Tua Nhạc Trực Tiếp Trên Menu Bar**: Nâng cấp thanh tiến trình trong thẻ Đang phát thành thanh tua tương tác (bấm hoặc kéo để tua) kèm thời gian `MM:SS`.
- **Sóng Nhạc Nhảy Theo Nhịp 30fps**: Kích hoạt rhythm engine theo cơ chế ref-counting khi mở popover Menu Bar, giúp 5 cột sóng nhạc nhảy sống động theo nhịp điệu.

---

## Phiên bản 2.21.3 (2026-12-07)

### Tinh Gọn Menu Bar Control Center

- **Bố Cục Gọn Gàng Hơn**: Loại bỏ thẻ Ngữ cảnh hoạt động và thẻ Pomodoro dư thừa khỏi popover Menu Bar, sửa lỗi cắt chữ nút Thoát (`Thoát ⌘Q`) và căn trái pill chọn thiết bị âm thanh.

---

## Phiên bản 2.21.2 (2026-12-07)

### Tinh Chỉnh Menu Bar Control Center & Thanh Trượt Phần Cứng

- **Chống Cắt Chữ & Bố Cục Gọn Gàng**: Nới chiều rộng popover lên `328pt`, rút gọn nhãn `"Thanh cạnh"` / `"La bàn"` chống cắt chữ, gom Footer thành 1 hàng ngang, Việt hóa badge hồ sơ mặc định và tách bạch sóng nhạc khỏi tên nghệ sĩ.
- **Thanh Trượt `TactileHardwareSlider` & Pomodoro Kính Mờ**: Thay thanh trượt xanh mặc định bằng thanh trượt capsule theo màu chức năng (Âm lượng / Độ sáng / Đèn phím) và đồng bộ nút Pomodoro theo phong cách Liquid Glass.

---

## Phiên bản 2.21.1 (2026-12-07)

### Tối Ưu Độ Ổn Định, Chống Tự Thu Gọn Menu & Sửa Bố Cục

- **Hoàn Thiện Radial Launcher & La Bàn**: Giữ đúng mục đang chọn khi đổi chế độ lúc đang lọc, đồng bộ góc xoay wedge khi số lượng kết quả đổi, làm mượt chuyển động góc 90 độ trên la bàn và chống cắt chữ ở tâm.
- **Dynamic Island & Menu Bar Đồng Bộ**: Chống tự thu gọn Dynamic Island khi đang mở menu chọn thiết bị âm thanh, đồng bộ tiến trình phát nhạc ngay khi mở Menu Bar và hỗ trợ bấm preset độ sáng cho cả đa màn hình.
- **Bố Cục Second Dock Trong Cài Đặt**: Loại bỏ khung lồng kép quanh các `Form` trong **Cài đặt > Thanh Dock** và mở rộng `SettingsSearchIndex`.

---

## Phiên bản 2.21.0 (2026-12-07)

### Nâng Cấp Floating HUDs, Menu Bar Command Center & Tìm Kiếm Sâu

- **Radial Launcher & La Bàn Từ Tính Thế Hệ Mới**: Hỗ trợ gõ để lọc trực tiếp trên bánh xe (`Backspace`/`Esc`), tâm thông minh hiện icon + phím tắt, menu chuột phải trên từng ô (Mở, Hiện trong Finder, Ẩn/Thoát, Xóa), kéo thả sắp xếp đồng bộ hover 2 chiều trong Cài đặt, cùng cung sáng 90 độ cho `CursorPaletteView`.
- **Dynamic Island & Trung Tâm Điều Khiển Menu Bar**: Bổ sung quầng sáng theo ảnh bìa album, bong bóng thời gian khi tua và nút đổi thiết bị phát âm thanh ngay trên Dynamic Island; thêm thẻ **Đang phát** và nút mở nhanh La bàn trong Menu Bar.
- **Tìm Kiếm Sâu Trong Cài Đặt & Đồng Bộ Second Dock**: Hỗ trợ `Cmd+F` tìm kiếm sâu mọi tùy chọn và `Cmd+1..9` chuyển nhanh tab, đồng bộ giao diện `Second Dock` theo chuẩn `SettingsCard` song ngữ EN/VI, đồng thời khắc phục các key dịch thiếu (bao gồm `"corners.browseApps"`).

---

## Phiên bản 2.20.1 (2026-12-07)

### Tối Ưu Độ Chính Xác, Độ Mượt 120Hz & Logic Mở App

- **Bắt Điểm Flick & Thả Phím Chính Xác Tuyệt Đối**: Tính lại góc con trỏ ngay tại thời điểm thả phím `Control+Option` và tách biệt điều hướng bàn phím (`Mũi tên`, `A–Z`) khỏi timer chuột đứng yên.
- **Xoay Ô Sáng 120Hz & Hiệu Ứng Bloom**: Chuyển động xoay ô chọn mượt mà theo đường ngắn nhất trên GPU, hiệu ứng mở bánh xe, chấm báo chạy căn giữa chuẩn xác và bấm được toàn bộ vùng ô chọn.
- **Mở App/Tệp Tin Tin Cậy**: Khắc phục xung đột phím `Option` khi mở tệp/thư mục (`Command+Click` để hiện trong Finder) và cải thiện việc phục hồi cửa sổ đang thu nhỏ.

---

## Phiên bản 2.20.0 (2026-12-07)

### Bánh Xe Khởi Chạy Ứng Dụng (Kiểu Launchy)

- **Giữ `Control+Option` Mở Bánh Xe Liquid Glass**: Gọi ngay bánh xe khởi chạy tại vị trí con trỏ hoặc giữa màn hình để mở nhanh ứng dụng, tệp, thư mục đã ghim hoặc chuyển đổi giữa các ứng dụng đang chạy.
- **Chế Độ Giữ & Thả Hoặc Bật/Tắt**: Rê chuột về phía biểu tượng và thả phím `Control+Option` để mở tức thì, hoặc đưa chuột về tâm để hủy. Nhấn `Tab` (hoặc nhấp vào tâm) để đổi giữa **Bảng tùy chỉnh** và **Đang chạy**, hỗ trợ phím mũi tên, `1–9` và `A–Z`.
- **Tab Cài Đặt `Trình Khởi Chạy` Riêng Biệt**: Tùy chỉnh bán kính bánh xe, kích thước icon, vùng hủy ở tâm, kéo thả sắp xếp ứng dụng/tệp/thư mục, quy tắc mở app (`Standard`, `Hide Other Apps`, `Toggle Hide`) và xuất/nhập JSON.

---

## Phiên bản 2.19.0 (2026-12-07)

### Tinh Gọn Kiến Trúc & Loại Bỏ Ngăn Kéo Cạnh

- **Loại Bỏ Hoàn Toàn Stash Shelf & Quick Scratchpad**: Gỡ bỏ triệt để tính năng Kệ thả tệp (Stash Shelf), Ghi chú nhanh (Scratchpad), cử chỉ lắc chuột khi kéo tệp và các phím tắt, cấu hình liên quan để giữ MacStash gọn nhẹ và tập trung.
- **Giao Diện Điều Khiển Tinh Gọn**: Tối giản các mục Cài đặt (General, Hot Corners, Shortcuts), Vòng xoay góc, Thanh trượt cạnh và Trung tâm điều khiển Menu Bar xoay quanh 4 trụ cột: Corner Dials, Edge Sliders, Cursor Palette và Second Dock.
- **Tương Thích Cấu Hình Cũ An Toàn**: Các tệp `settings.json` cũ từng gán `stashShelf` hoặc `scratchpad` được tự động chuyển về trạng thái tắt (`.none`) mà không làm mất cài đặt khác.

---

## Phiên bản 2.18.1 (2026-12-01)

### Khôi Phục Dock macOS Gốc Tin Cậy & Cài Đặt Hợp Nhất

- **Khôi Phục Dock macOS Gốc Như Cũ**: Khi tắt Second Dock hoặc thoát MacStash, hệ thống tự động khôi phục nguyên trạng cấu hình Dock macOS ban đầu (tự ẩn, độ trễ, hiệu ứng nảy và hoạt ảnh mở app), kể cả khi phiên trước bị tắt đột ngột.
- **Hợp Nhất Cài Đặt Second Dock**: Đồng bộ toàn bộ giao diện cài đặt **Settings > Second Dock** trực tiếp vào `SideDockEngine` để mọi thay đổi có hiệu lực tức thì.
- **Ổn Định Hệ Thống, Bảo Mật & Giao Diện**: Bổ sung xác thực chữ ký Apple Code Signature cùng kiểm tra SHA-256 và Zip-Slip cho tiện ích ngoài, sửa lỗi nhận diện toàn màn hình, tối ưu `NowPlaying`, chống cướp focus ở popover và hoàn thiện nhãn VoiceOver cùng bản dịch EN/VI.

---

## Phiên bản 2.18.0 (2026-11-12)

### Tích Hợp Toàn Diện `SideDockEngine` & 18 Tiện Ích Hợp Nhất

- **Kiến Trúc `SideDockEngine` Đầy Đủ**: Nâng cấp Second Dock lên trọn bộ động cơ cửa sổ, sóng phóng đại, kính thực thời (`LiveGlassBackdrop`), Menu Catalog, bộ giao diện tích hợp (`BundledThemes`), Launchpad (`Control+Option+L`), Live Window Switcher (`Option+Tab`), chừa không gian hệ thống và trình chỉnh sửa Dock trực quan.
- **18 Tiện Ích Độc Quyền Của MacStash Hợp Nhất**: Đưa `Clock`, `Pomodoro`, `File Shelf`, `Clipboard History`, `Quick Note`, `Screenshot`, `Color Picker`, `Unit Converter`, `Bookmarks`, `Weather`, `Batteries`, `System Stats`, `Photo Frame`, `Search`, `Calendar` và `Now Playing` thành tiện ích chuẩn `WidgetKind` ngay trong bộ chọn Widget, Smart Stack, thẻ mở rộng khi rê chuột và cài đặt từng tiện ích.
- **Đồng Bộ Now Playing & Cài Đặt Thống Nhất**: Kết nối `NowPlayingManager` hai chiều với widget Now Playing của Second Dock và hợp nhất toàn bộ cấu hình trực tiếp vào tab **Settings > Second Dock**.

---

## Phiên bản 2.17.0 (2026-11-12)

### Nâng Cấp Toàn Diện Second Dock Chuẩn ProMotion

- **Hiệu Ứng Phóng Đại Gợn Sóng, Nhãn Nổi & Kéo Thả Trực Tiếp**: Rê chuột qua các ứng dụng ghim và đang chạy tạo sóng phóng đại cosin mượt mà 120Hz trên cả 4 cạnh màn hình, nhãn nổi Liquid Glass tức thì, hiệu ứng nảy khi mở app, ô Thùng rác kéo thả để xóa tệp, ô khôi phục cửa sổ thu nhỏ và kéo thả sắp xếp/ghim trực tiếp từ Finder.
- **Smart Stack, Nhóm Ứng Dụng & Mặt Tiện Ích Trực Tiếp**: Gộp nhiều tiện ích vào một ô duy nhất với cuộn hai ngón để chuyển trang (`SmartStackItem`), tạo nhóm ứng dụng 2x2 kèm tổng huy hiệu thông báo, và chuyển đổi biểu tượng Calendar, Weather, Music, Spotify, Clock, Reminders, Activity Monitor sang mặt tiện ích sống.
- **Xem Trước Cửa Sổ Trực Tiếp & Trình Chuyển Cửa Sổ (`Option+Tab`)**: Rê chuột vào app đang chạy để xem ảnh thu nhỏ trực tiếp qua `ScreenCaptureKit` kèm khung viền sáng cửa sổ thật trên màn hình và nút Tập trung/Thu nhỏ/Đóng, hoặc nhấn `Option+Tab` (tùy chọn thay `Cmd+Tab`) để chuyển cửa sổ toàn cục khi thả phím bổ trợ.
- **Launchpad Toàn Màn Hình (`Control+Option+L`)**: Trình mở ứng dụng có tìm kiếm tức thì, lọc theo danh mục, tạo thư mục tùy chỉnh, điều hướng bàn phím và chỉnh số cột/kích thước ngay trong giao diện.
- **18 Tiện Ích Cục Bộ, Mở Rộng Popover, Menu Ngữ Cảnh & Biểu Tượng Tùy Chỉnh**: Bổ sung tiện ích **Batteries** (pin Mac + thiết bị Bluetooth) và **Photo Frame**, thẻ mở rộng hỗ trợ nhập phím, menu hành động nhanh theo từng app (New Window/Tab/Xcode Run & Test), tác vụ AppleScript/Shell/Menu-Click, tùy chỉnh icon riêng và tự động chuyển hồ sơ theo ứng dụng đang dùng.

---

## Phiên bản 2.16.12 (2026-11-12)

### Khắc Phục Lưu Ảnh Bìa Cũ Trên Thanh Cạnh Khi Phát Bài Không Có Ảnh

- **Xóa Ảnh Bìa Cũ Tức Thì Khi Đổi Bài Không Có Ảnh**: Khắc phục lỗi khi phát nhạc trên Music hoặc các trình phát khác, nếu chuyển từ bài có ảnh bìa sang bài không có ảnh bìa, thanh cạnh âm lượng (Edge Bar) và Dynamic Island vẫn giữ lại ảnh bìa và màu sắc của bài cũ. Nay giao diện lập tức chuyển về biểu tượng nốt nhạc mặc định cùng tông màu chuẩn.
- **Ảnh Bìa Audio Gọn Sạch Hơn**: Bỏ dấu chấm màu hiển thị đè trên góc ảnh bìa audio của thanh cạnh Edge Bar để phần hiển thị ảnh bìa gọn gàng hơn.

---

## Phiên bản 2.16.11 (2026-11-12)

### Cân Đối Hình Học Nút Tròn Góc Màn Hình & Đối Xứng Bán Kính

- **Định Vị Cân Đối Nút Tròn Trung Tâm (Center Action Hub)**: Khắc phục triệt để lỗi mất cân đối thẩm mỹ khi hình tròn trung tâm nằm quá xa góc máy và bị dí sát đường kẻ cung tròn bên ngoài. Tinh chỉnh khoảng cách lề góc theo tỷ lệ chuẩn 4.0pt - 8.0pt, đưa nút tròn về vị trí ôm sát góc máy tự nhiên và gọn gàng.
- **Đối Xứng Bán Kính Tuyệt Đối Giữa Góc Máy Và Đường Kẻ Màu**: Đồng bộ bán kính đường kẻ cung tròn bao ngoài (`hubHaloArcRadius`) luôn cách đều mép ngoài nút tròn một khoảng đúng bằng khoảng cách từ đỉnh góc máy tới mép trong nút tròn (`badgeCornerInnerMargin`), tạo tỷ lệ đối xứng 1:1 hoàn hảo và thoáng đãng trên mọi kích thước (100pt - 250pt).

---

## Phiên bản 2.16.10 (2026-11-12)

### Triệt Tiêu Nhảy Nháy Icon Âm Lượng & Tự Ẩn Sát Viền Thanh Cạnh

- **Triệt Tiêu Lỗi Nhảy Nháy Icon Âm Lượng Trên Đảo Nhạc**: Khắc phục triệt để xung đột vùng nhận chuột làm thanh dọc âm lượng nhảy nháy liên tục khi rê chuột vào icon loa sau khi mở phần tua audio. Rê chuột vào ảnh audio mở đảo tua nhạc sạch sẽ; rê vào icon loa sẽ hiện cột âm lượng ổn định; rời khỏi icon loa sang các nút khác sẽ ẩn cột âm lượng; di chuột thẳng lên cột âm lượng sẽ thu gọn phần tua và quay lại giao diện âm lượng ban đầu (Mode A).
- **Thu Hẹp Vùng Tự Ẩn Sát Thanh Cạnh & Trả Click Nền Tức Thì**: Co vùng nhận diện thanh cạnh Mode A từ `340pt` về khớp sát chiều rộng thực `56pt` của thanh trượt (`~74pt` cả lề). Chỉ cần đưa chuột ra khỏi phần diện tích thanh trượt một khoảng nhỏ theo chiều ngang, thanh cạnh lập tức nhường quyền click lại cho ứng dụng nền và tự ẩn mượt sau `0.12s`.

---

## Phiên bản 2.16.9 (2026-11-12)

### Ẩn Thanh Âm Lượng Khi Rời Icon & Tự Động Quay Lại Chỉnh Âm Lượng Ban Đầu

- **Ẩn Thanh Âm Lượng Khi Rời Icon Loa**: Khi di chuyển trỏ chuột ra khỏi biểu tượng loa sang các phần khác trên đảo nhạc, thanh dọc chỉnh âm lượng sẽ tự động ẩn đi gọn gàng, trả lại không gian thoáng đãng cho phần tua nhạc.
- **Tự Động Quay Lại Cột Chỉnh Âm Lượng Khi Di Lên**: Khi đang rê chuột ở icon loa mà di chuột lên phía thanh dọc chỉnh âm lượng, phần tua nhạc sẽ tự động thu gọn lại và đưa bạn quay trở về giao diện cột chỉnh âm lượng nguyên bản ban đầu (Mode A) ngay dưới đầu ngón tay.

---

## Phiên bản 2.16.8 (2026-11-12)

### Khắc Phục Cắt Viền Thanh Cạnh Âm Thanh & Chống Nhảy Rung Icon Volume

- **Triệt Tiêu Hoàn Toàn Lỗi Cắt Phần Trên Cột Âm Thanh**: Tinh giản cụm điều khiển phát nhạc trên thanh cạnh Mode A về 3 nút chuẩn (Lùi bài, Phát/Tạm dừng, Chuyển bài) kèm khoảng cách 6pt đồng nhất, tiết kiệm 54pt chiều cao. Kết hợp lề đáy 60pt mới, nút tác vụ trên đỉnh luôn nằm an toàn bên trong khung hiển thị với hơn 70pt khoảng trống phía trên.
- **Giữ Cố Định Thanh Âm Lượng & Triệt Tiêu Hiệu Ứng Nhảy Rung**: Khi mở thanh trượt âm lượng từ Dynamic Island, thanh trượt được giữ cố định mượt mà trong suốt thời gian rê chuột trên đảo nhạc hoặc cột âm lượng. Thay thế chuyển động bắn từ đáy lên bằng hiệu ứng phóng to mờ dần gắn chặt tại chỗ, đồng thời cô lập animation giúp đảo nhạc không bị rung giật mỗi khi rê chuột qua lại icon loa.
- **Đồng Bộ Tọa Độ Tương Tác**: Cập nhật vùng nhận chuột cho cử chỉ vuốt 2 ngón tua nhạc và nhận diện nút volume khớp chuẩn với lề 60pt mới.

---

## Phiên bản 2.16.7 (2026-11-12)

### Mở Rộng Tua Nhạc Ngay Tại Chỗ & Triệt Tiêu Nhảy Vị Trí

- **Mở Rộng Tua Nhạc Sang Bên Ngay Tại Chỗ**: Khi rê chuột vào ảnh bìa bài hát để tua nhạc, thanh Dynamic Island mở rộng sang ngang mượt mà ngay tại đúng vị trí của ảnh bìa. Giao diện hoàn toàn không còn bị nhảy dịch lên giữa màn hình, giữ trỏ chuột nằm trọn vẹn trong thanh điều khiển.
- **Thanh Volume Thả Xuống Cố Định Vững Chắc**: Khi di chuột sang biểu tượng loa, cột chỉnh âm lượng trượt ra phía trên đảo nhạc một cách tự nhiên trong khi đảo nhạc vẫn giữ nguyên vị trí cố định, không rung lắc.
- **Khớp Vùng Nhận Chuột Vuốt Tua 2 Ngón**: Đồng bộ tọa độ nhận tương tác và kiểm tra nút âm lượng với vị trí đảo nhạc mới, giúp thao tác vuốt 2 ngón tua nhạc nhạy bén và không bị mất hover.

---

## Phiên bản 2.16.6 (2026-11-12)

### Căn Giữa Hoàn Hảo & Đồng Bộ Vị Trí Thanh Trượt Cạnh Màn Hình

- **Căn Giữa Trục Dọc Cho Cả Hai Thanh Cạnh**: Cả Thanh trượt cạnh trái và cạnh phải nay được đặt tại chính giữa màn hình theo phương thẳng đứng. Nội dung thanh trượt bên trong cửa sổ hiển thị được căn giữa thay vì bị kéo xuống đáy, giúp thanh trượt xuất hiện ngay tại vị trí trỏ chuột thay vì bị lệch xuống dưới.
- **Phối Hợp Tương Tác Nhịp Nhàng Giữa Thanh Cạnh & Ngăn Kéo**: Giải quyết triệt để tình trạng cạnh tranh kích hoạt rê chuột giữa Thanh cạnh và Ngăn kéo Stash Shelf khi nằm cùng một mép màn hình. Thao tác rê chuột thông thường mở thanh trượt cạnh tại vị trí giữa, kéo thả tệp từ Finder sẽ mở Stash Shelf để nhận file, và thanh trượt cạnh tạm ẩn khi ngăn kéo đang mở.
- **Đồng Bộ Vùng Nhận Chuột Dynamic Island**: Cập nhật vùng nhận chuột cho Dynamic Island và thanh volume thả xuống khớp hoàn hảo với bố cục căn giữa mới.

---

## Phiên bản 2.16.5 (2026-11-12)

### Sửa Lỗi Vuốt 2 Ngón Tua Nhạc & Chuyển Chế Độ Icon Âm Lượng

- **Sửa Chiều Vuốt Ngang 2 Ngón Khi Tua Nhạc**: Chuẩn hóa hướng cuộn theo đúng quy ước trục `NSEvent` của macOS, khắc phục tình trạng vuốt 2 ngón sang phải bị tua lùi trên Dynamic Island thanh cạnh (cũng như Góc nóng và Vòng xoay con trỏ) ở cả hai chế độ bật/tắt Natural Scrolling.
- **Chuyển Sang Chỉnh Âm Lượng Khi Rê Chuột Vào Icon Loa**: Khi đưa con trỏ lên biểu tượng Âm lượng ở mép ngoài Dynamic Island, thao tác vuốt 2 ngón (cả lên/xuống lẫn phải/trái) lập tức chuyển từ tua nhạc sang tăng/giảm âm lượng hệ thống và tự động quay lại tua nhạc ngay khi bạn rời chuột khỏi icon loa.

---

## Phiên bản 2.16.4 (2026-11-12)

### Bản Vá Khẩn Cấp Khắc Phục Treo Ứng Dụng Sau Khi Cập Nhật

- **Sửa lỗi không mở được app sau khi cập nhật v2.16.3**: Loại bỏ vòng lặp dựng lại giao diện SwiftUI vô hạn gây treo app và chiếm 100% CPU ngay lúc khởi động do cập nhật thuộc tính `@Published` của đèn nền bàn phím bên trong chu trình vẽ `CornerDialView.body`. Ứng dụng nay mở tức thì và hoạt động ổn định.
- **Tách Bạch Cơ Chế Đọc Phần Cứng Thuần Túy**: Tách hàm đọc trực tiếp trạng thái phần cứng không gây đột biến `@Published` (`currentHardwareBrightness()`, `readBrightnessLevel(for:)`) cho giao diện, đồng thời lọc bỏ các thông báo `objectWillChange` dư thừa khi âm lượng hoặc độ sáng chưa thay đổi.

---

## Phiên bản 2.16.3 (2026-11-12)

### Tua Nhạc Vuốt Dọc 2 Ngón, Căn Chuẩn Chấm Tua & Đại Tu Hit-Test

- **Vuốt Dọc 2 Ngón Tua Nhạc Trên Dynamic Island**: Khi đã di chuột qua audio và mở trình tua Dynamic Island, thao tác vuốt dọc 2 ngón lên/xuống sẽ tua nhạc mượt mà tương đồng với thanh trượt cạnh và hoàn toàn không làm thay đổi nhầm âm lượng hệ thống. Âm lượng chỉ thay đổi khi bạn chủ động đưa chuột vào thanh volume thả xuống.
- **Động Cơ Tua Nhạc Chuẩn Xác**: Khắc phục mã lệnh MediaRemote `SeekToPlaybackPosition` (`24` thay vì `48`), định tuyến chuẩn PID trình phát và bổ sung dự phòng AppleScript cho Spotify / Apple Music cùng bộ đệm đồng bộ sau khi tua.
- **Chấm Tròn Tua Khớp Chính Xác 100%**: Sửa thứ tự modifier `.scaleEffect` và `.position` trên thanh tua để chấm tròn và vạch tiến trình luôn khớp tâm từ 0% đến 100% không bị lệch.
- **Đồng Bộ Toàn Hệ Thống**: Chuẩn hóa chuyển đổi toạ độ `hitTest` cho toàn bộ 4 góc nóng, ngăn kéo, thanh cạnh và Second Dock; hỗ trợ phím `Esc` đóng thanh cạnh trái và vòng xoay góc; tách vùng dọc chống đè giữa Ngăn kéo và Thanh cạnh trái; và đồng bộ trực tiếp đèn nền bàn phím phần cứng.

---

## Phiên bản 2.16.2 (2026-11-12)

### Sửa Lỗi Ổn Định Thanh Cạnh

- **Thanh cạnh không còn biến mất khi rê chuột vào ảnh bìa nhạc**: Vùng tương tác của thanh cạnh nay đủ cao để chứa toàn bộ thanh, nên khi mở bảng điều khiển âm thanh kiểu Dynamic Island thanh vẫn hiển thị.
- **Kích thước cửa sổ thanh cạnh ổn định**: Cửa sổ thanh cạnh giữ kích thước cố định để vùng nhận chuột luôn khớp với những gì bạn nhìn thấy.

---

## Phiên bản 2.16.1 (2026-11-12)

### Vuốt 2 Ngón Tua Nhạc, Chuẩn Hóa Cài Đặt & Khắc Phục Trùng Đè

- **Vuốt 2 Ngón Trên Trackpad Tua Nhạc**: Khi di chuột vào khu vực Media Island trên thanh cạnh hoặc góc nóng, người dùng có thể vuốt ngang bằng 2 ngón tay sang trái/phải để tua lùi hoặc tua tiến bài hát. Hỗ trợ tự động đảo chiều theo Natural Scrolling, co giãn bước tua theo độ dài bài hát, phản hồi mượt 120fps và rung xúc giác (haptic detent ticks) mỗi 5 giây tua.
- **Nút Âm Lượng Thả Xuống Sát Mép Dynamic Island**: Thêm nút biểu tượng Âm lượng nằm ở vị trí sát mép viền nhất của đảo âm thanh (bên phải nút Next ở cạnh phải, bên trái nút Previous ở cạnh trái); khi hover sẽ trượt thanh volume xuống bám sát mép màn hình với tông màu kính hòa trộn theo ảnh bìa.
- **Chuẩn Hóa Thẻ Cài Đặt Chống Tràn Viền**: Chuyển đổi toàn bộ các thanh Segmented Picker đa ngữ trong Cài đặt (tab Góc Nóng, Cài Đặt Chung, Giao Diện, Màn Hình) sang bố cục dọc full-width và phân tách hàng cấu hình cạnh Trái/Phải độc lập, xóa bỏ hiện tượng tràn thẻ và cắt chữ.
- **Bảo Đảm Khoảng Cách An Toàn Trên Góc Nóng**: Quy chuẩn lại toạ độ cực và bán kính của Center Badge cùng các nút vệ tinh, bảo đảm khoảng hở an toàn >= 8.0pt ở cỡ chuẩn và >= 3.0pt ở cỡ tối thiểu (110pt), loại bỏ hoàn toàn việc nút Play/Pause bị che lấp bởi viền huy hiệu trung tâm.
- **Đồng Bộ Thời Gian Tua Thực Tế**: Khắc phục lỗi thanh tua bị reset về 0 khi di chuột; định kỳ đối soát vị trí phát thực tế từ Spotify, Music và trình phát hệ thống.

---

## Phiên bản 2.16.0 (2026-11-11)

### Dynamic Island Âm Thanh, Thanh Trượt Cạnh Kép & Tua Nhạc Độc Lập

- **Mở Rộng Âm Thanh Kiểu Dynamic Island Trên Thanh Cạnh**: Khi rê chuột qua ảnh bìa nhạc nhỏ gọn ở cuối thanh trượt, widget sẽ chuyển động mở rộng ngang mượt mà kiểu Dynamic Island hiển thị tên bài hát, nghệ sĩ, sóng nhạc, thanh tua nhạc tương tác và 5 nút điều khiển (Bài trước, Lùi 10s, Phát/Dừng, Tiến 10s, Bài tiếp), giữ cho thanh trượt dọc luôn gọn gàng.
- **Thanh Trượt Cạnh Kép (Hỗ Trợ Đồng Thời Cả Hai Bên Trái & Phải)**: Người dùng có thể tùy chọn kích hoạt cả hai bên mép màn hình cùng lúc (mặc định), với cấu hình tác vụ độc lập cho từng bên (ví dụ Cạnh trái cho Độ sáng / Tua nhạc, Cạnh phải cho Âm lượng).
- **Tác Vụ Tua & Điều Khiển Đa Phương Tiện Độc Lập (`mediaPlayback`)**: Bổ sung tính năng điều khiển âm thanh độc lập có thể gán riêng cho bất kỳ góc nóng hoặc thanh trượt cạnh nào, biến góc nóng thành đĩa xoay tua nhạc chuyên nghiệp và thanh cạnh thành thanh tua tiến độ bài hát.
- **Khắc Phục Trùng Lặp Nút Vệ Tinh Góc Nóng**: Định vị lại các nút vệ tinh âm thanh (Lùi 10s, Phát/Dừng, Tiến 10s) vào quỹ đạo bên trong với khoảng cách rộng rãi, loại bỏ hoàn toàn hiện tượng nút bấm đè lên viền cung đo âm lượng.

---

## Phiên bản 2.15.0 (2026-11-11)

### Đồng Bộ Phần Cứng Trực Tiếp, Tua Nhạc & Tối Ưu Góc Tiện Ích

- **Đồng bộ Phần cứng Tức thì**: Truy vấn trực tiếp độ sáng màn hình vật lý và âm lượng CoreAudio từ hệ thống macOS. Mọi thao tác bấm phím vật lý trên bàn phím Mac (F1/F2 hoặc phím âm lượng) lập tức cập nhật chuẩn xác lên núm xoay góc nóng và thanh trượt cạnh màn hình, loại bỏ hoàn toàn hiện tượng lệch trạng thái.
- **Tính năng Tua Nhạc & Điều khiển Đa phương tiện**: Bổ sung thanh tua nhạc tương tác trực tiếp trên cả Thanh trượt cạnh và Vòng xoay góc nóng. Hỗ trợ kéo tua đến vị trí mong muốn, nút Tua tới 10 giây (`goforward.10`), Tua lùi 10 giây (`gobackward.10`) cùng nhãn thời gian thực (`1:24 / 3:45`) cho Apple Music, Spotify và trình phát hệ thống.
- **Thả Tệp Trực Tiếp Vào Góc Nóng & Phím Vệ Tinh**: Cho phép kéo thả trực tiếp tệp tin vào góc nóng được gán cho Kệ thả tệp Stash Shelf. Vành xoay của góc tiện ích bổ sung các nút vệ tinh một chạm để mở ngăn kéo, sao chép ghi chú nhanh, kích hoạt giữ máy thức vô hạn hoặc dọn sạch tệp.
- **Thẻ Tiện Ích Trên Thanh Trượt Cạnh**: Thanh cạnh màn hình khi gán cho Ghi chú, Kệ thả tệp hoặc Giữ máy thức (Caffeine) chuyển sang giao diện thẻ chuyên dụng với xem trước nội dung và các mốc đặt sẵn (Tắt, 15p, 30p, 1h, 2h, Vô hạn) thay vì thanh trượt 0-100% chung chung.
- **Tự Động Kích Hoạt Ngăn Kéo**: Thiết lập bất kỳ góc nóng hoặc thanh cạnh nào sang Ghi chú hoặc Kệ thả tệp sẽ tự động dựng và cấp quyền hiển thị cho lớp phủ ngăn kéo mà không cần bật thủ công trong Cài đặt.

---

## Phiên bản 2.14.0 (2026-11-11)

### Đại tu toàn diện UI/UX và Logic Nghiệp Vụ

- **Cửa sổ Cài đặt Sidebar chuẩn macOS**: Thiết kế lại toàn bộ Cài đặt từ dạng tab cũ sang bố cục sidebar chia 3 nhóm (8 mục) với chấm trạng thái trực tiếp, công tắc tổng ở đầu sidebar và các thẻ `SettingsCard` sạch đẹp.
- **Tổng quan & Góc nóng trực quan**: Bổ sung bảng trạng thái 6 module bấm nhảy nhanh, tùy chọn thời lượng Giữ máy thức mặc định, Sơ đồ màn hình tương tác (nhấp chọn trực tiếp 4 góc, Thanh trượt cạnh hoặc Ngăn kéo), cùng trình chọn ứng dụng đồ họa (`AppPickerHelper`) khi tạo Hồ sơ ứng dụng và Danh sách loại trừ.
- **Studio Liquid Glass Trực Tiếp**: Cho phép kéo thử trực tiếp trên vòng xoay mẫu ngay trong tab Giao diện với nền Sáng/Tối giả lập, chuyển đổi 4 góc, thử rung xúc giác & âm thanh, và đồng bộ Light/Dark trên toàn bộ cửa sổ và lớp phủ.
- **Menu Bar Control Center**: Nâng cấp menu bar popover `296pt` với thẻ ngữ cảnh, đồng hồ Pomodoro, danh sách màn hình tối ưu bộ nhớ đệm, 6 ô bật/tắt module nhanh và nút mở Hướng dẫn sử dụng (`Command+?`).
- **Màn hình, Pomodoro, Phím tắt & Thông tin**: Bổ sung Ngưỡng sáng tối đa phần cứng và nút Mức nhanh 25/50/75/100%, vòng đếm ngược Pomodoro lớn kèm nút chọn chế độ, Bộ ghi phím tắt Keycap với kiểm tra xung đột tự động (`ShortcutValidator`), trạng thái cập nhật Sparkle 2, Onboarding minh họa vector và trình đọc Hướng dẫn Markdown chuẩn bảng/callout.
- **Thanh Dock thứ hai & Tùy biến Tiện ích**: Thêm bảng cấu hình riêng từng tiện ích (`WidgetConfigSheet` cho Thời tiết theo thành phố, Đồng hồ Kim/Điện tử/Thẻ lật & Múi giờ, Hiệu năng Hệ thống, Lịch/Nhắc nhở tự cập nhật khi hệ thống đổi dữ liệu, Dấu trang), giữ nguyên trạng thái widget không bị reset khi đổi ứng dụng đang mở, kéo cửa sổ Dock nổi mượt 1:1, và đo % CPU delta chuẩn xác (`CPUTickSample`).
- **Khắc phục triệt để đối xứng Cạnh Trái/Phải & Hiệu năng**: Sửa lỗi nhận diện cạnh khi đặt Thanh trượt ở bên trái hoặc Ngăn kéo ở bên phải bằng `CornerGeometry`, đồng bộ hai chiều `AppState.settings`, chỉ chạy bộ dựng sóng nhạc 30fps khi overlay mở, giảm tần suất poll âm thanh lúc nhàn rỗi và áp dụng đồng bộ dải chặn sáng phần cứng.

---

## Phiên bản 2.13.1 (2026-04-17)

### Sửa lỗi & Tinh chỉnh Tương tác

- Khắc phục nhận diện thao tác vuốt ngang trackpad trên vòng xoay góc và tối ưu độ tương phản vật liệu kính.
