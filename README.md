# MyDraw

App vẽ trên iPad, viết bằng Flutter, lấy cảm hứng từ Procreate. Package ngoài duy nhất là `share_plus`, dùng để xuất ảnh.

## Tính năng

| Tính năng | Cách dùng |
|---|---|
| Lịch sử không giới hạn | Menu ☰ → Lịch sử: kéo thanh thời gian qua mọi bước từ lúc tạo tác phẩm, kể cả các lần mở app trước (lịch sử lưu cùng time-lapse, mỗi bước có giờ). **Khôi phục về đây** (hoàn tác được), **Tác phẩm mới từ đây** (rẽ nhánh, giữ lịch sử đến bước đó), **Lấy lại lớp** đã xoá |
| Time-lapse cho mạng xã hội | Khung **9:16** (TikTok, Reels, Shorts) hoặc 1:1, **camera theo nét vẽ** (zoom vào chỗ đang vẽ, cuối video lùi ra cả bức tranh), **cắt** đầu / cuối, **chia đoạn và chỉnh tốc độ** từng đoạn (¼× đến 8×), **watermark** chữ và **chữ ký lấy từ một lớp** ở góc tuỳ chọn. Watermark, khung và camera được nhớ cho lần sau |
| Trợ lý (AI) | Tắt sẵn, người dùng tự bật (menu ☰ → Trợ lý). Chạy hoàn toàn trên máy, không gửi tranh đi đâu. **Tô màu nền phẳng tự động**: dùng lớp đang chọn làm nét viền, mỗi vùng kín một màu trên lớp mới bên dưới, có khép khe hở và lựa chọn tô cả nền. **Làm sạch nét**: xoá đốm lẻ và vệt mờ, không vẽ lại nét. **Gợi ý bảng màu**: màu chính của bức tranh và các phối màu (bổ túc, tương đồng, bộ ba, bổ túc tách, sáng đến tối). Mọi thao tác hoàn tác được và có trong Lịch sử |
| Nhân vật AI (trả phí) | Gallery → Nhân vật AI. Đăng nhập bằng Apple, chọn ảnh một nhân vật; AI vẽ lại thành bộ phận rời (vẽ bù phần bị che) theo góc nhìn ngang và/hoặc chính diện, ghép sẵn lên xương, mở thành tranh nhiều lớp. 1 credit mỗi lần; tặng 2 credit khi đăng ký, mua thêm bằng In-App Purchase. Backend ở `server/` (brushloom.gamedevtoi.top) |
| Ngôn ngữ | Tiếng Việt và English. Mặc định theo ngôn ngữ của máy (ngôn ngữ khác thì dùng English); đổi ở nút 文A trong Thư viện, lựa chọn được nhớ. Chuỗi nằm trong `lib/l10n/app_en.arb` và `app_vi.arb` (Flutter gen-l10n); lời xin quyền iOS trong `ios/Runner/*.lproj/InfoPlist.strings` |
| Thư viện tác phẩm | Mở app là thấy danh sách tác phẩm (mới nhất trước) kèm ảnh thu nhỏ. **Tác phẩm mới** chọn kích thước (màn hình, vuông, 4:3, Full HD, 4K, A4 300 dpi hoặc tự nhập, tối đa 4096 px). **Nhập** tạo tác phẩm từ file .ora / ảnh / clipboard. Nút ⋯ (hoặc giữ lâu): đổi tên, nhân bản, chia sẻ .ora / PNG, xoá. Trong lúc vẽ, chạm tên ở thanh trên để đổi tên, nút **Thư viện** để quay về |
| Tự lưu | Lưu sau ~6 giây kể từ nét cuối, khi app xuống nền và khi về thư viện. iPad lưu vào thư mục Documents/Projects của app, web lưu vào IndexedDB của trình duyệt. Mỗi tác phẩm gồm file .ora (đủ các lớp, giữ id lớp), ảnh thu nhỏ và file time-lapse `.tl` (mọi nét kèm lực nhấn và thời gian, đổ màu, hoàn tác, thao tác lớp, ảnh đã nhập). Mở lại tác phẩm thì time-lapse tiếp tục từ chỗ cũ, video vẫn bắt đầu từ canvas trắng. Nhân bản cũng sao chép time-lapse |
| Canvas | Hai ngón: chụm để zoom, xoay, kéo để di chuyển. Xoay tự hít vào 0/90/180/270°. Nút ⛶ để vừa màn hình |
| Lớp (layer) | Thêm, chọn, ẩn/hiện, độ mờ, nhân bản, gộp xuống, xoá nội dung, xoá lớp, kéo tay nắm ≡ để đổi thứ tự |
| Loại bút | Bút mực (theo lực nhấn), bút chì (có hạt), bút dạ, phun sơn, thư pháp (ngòi dẹt 45°) |
| Nét bút | Thanh bên trái: kích thước 1–200px, độ mờ |
| Tẩy | Dùng được mọi kiểu đầu bút, có kích thước/độ mờ riêng |
| Đổ màu | Chạm vào vùng kín. Vùng được tính theo mọi lớp đang hiện, màu đổ vào lớp đang chọn. Chỉnh ngưỡng màu trong panel |
| Màu | Bảng HSV, bảng màu có sẵn, màu dùng gần đây |
| Hoàn tác / làm lại | Chạm **2 ngón** = hoàn tác, chạm **3 ngón** = làm lại (40 bước). Có cả nút ở thanh bên |
| Làm mượt nét | Panel bút (chạm lại nút bút) → "Làm mượt nét", giống Pressure & Smoothing của Procreate: **StreamLine** (nét theo bút như kéo bằng sợi dây, bắt kịp khi nhấc bút), **Ổn định** (lấy trung bình, càng vẽ nhanh càng mạnh), **Lọc rung** (cắt rung tay ở mọi tốc độ, bộ lọc 1€) và **Biểu cảm** (giữ lại nét vẩy nhanh). Có sẵn preset Tắt / Nhẹ / Line art / Rất mượt. Tính theo thời gian thật của sự kiện bút và theo pixel màn hình, nên cảm giác như nhau ở mọi mức zoom và mọi tần số Pencil. Nét nhanh được nội suy thành đường cong (Catmull-Rom) thay vì các đoạn thẳng |
| Hoà trộn lớp | Panel Lớp → "Hoà trộn": Multiply, Screen, Overlay, Soft/Hard Light, Add, Color, Luminosity… (17 chế độ) |
| Hút màu | **Giữ yên một ngón tay** ~0,5s trên canvas, hoặc bấm nút 💉 ở thanh bên rồi chạm/kéo. Vòng tròn: nửa trên là màu dưới ngón tay, nửa dưới là màu hiện tại |
| Xuất PNG | Menu ☰ → "Xuất PNG" (nền trắng) hoặc "Xuất PNG (nền trong suốt)". Trên app iPad mở bảng chia sẻ (Lưu hình ảnh); trên web thì tải file xuống (vào app Tệp) |
| Time-lapse | Menu ☰ → "Time-lapse": xem lại từng nét, chế độ 30 giây hoặc đầy đủ. Lớp bật "Ẩn khỏi time-lapse" không xuất hiện trong video. **Xuất video**: iPad mã hoá H.264 MP4 bằng AVAssetWriter (nhanh hơn độ dài video); web ghi bằng MediaRecorder theo thời gian thực |
| Dán / nhập ảnh | Menu ☰ → "Dán ảnh từ clipboard" (hoặc ⌘V với bàn phím), "Nhập ảnh từ thư viện", "Nhập ảnh từ Tệp". Ảnh thành một lớp mới, thu nhỏ cho vừa canvas và đặt giữa; hoàn tác được |
| File nhiều lớp (.ora) | Mở: Thư viện → "Nhập" → "Từ Tệp" (thành tác phẩm mới). Lưu ra ngoài: menu ☰ → "Chia sẻ file nhiều lớp (.ora)" hoặc ⋯ ở thư viện. OpenRaster giữ tên, thứ tự, vị trí, độ mờ, ẩn/hiện, chế độ hoà trộn của từng lớp; Krita / GIMP / MyPaint cũng mở được |
| Apple Pencil | Nhận lực nhấn. Lần đầu dùng Pencil thì ngón tay tự chuyển sang chỉ làm cử chỉ (chống chạm lòng bàn tay); bật lại được trong panel bút |

Chạm vào công cụ đang chọn lần nữa để mở cài đặt của nó (giống Procreate).

## Thử trên iPad qua web (không cần Mac)

Máy tính và iPad phải cùng một mạng Wi-Fi.

```bash
flutter build web --release --no-web-resources-cdn
python tool/serve_web.py          # in ra địa chỉ, ví dụ http://192.168.1.8:8080
```

Mở địa chỉ đó trong Safari trên iPad. Bấm Chia sẻ → "Thêm vào MH chính" để chạy toàn màn hình.
Sau khi sửa code: build lại rồi tải lại trang (server không cần khởi động lại).

Nếu iPad không vào được: cho phép Python qua Windows Firewall (mạng Private), hoặc chạy PowerShell
quyền Admin:

```powershell
New-NetFirewallRule -DisplayName "MyDraw web 8080" -Direction Inbound -Protocol TCP -LocalPort 8080 -Action Allow -Profile Private
```

## Chạy app iOS thật

Cần Flutter ≥ 3.27 (máy này đã cài Flutter 3.50.3 tại `D:\flutter`). Để build cho iPad thì cần máy Mac có Xcode.

```bash
cd mydraw
flutter test
flutter run -d <id-ipad>
```

Nên thêm vào `ios/Runner/Info.plist` để app chạy toàn màn hình trên iPad:

```xml
<key>UIRequiresFullScreen</key>
<true/>
```

Thử trên Windows bằng chuột (chuột trái vẽ, con lăn zoom, Ctrl+Z / Ctrl+Y, phím B/E/G để đổi công cụ):

```bash
flutter create --platforms=windows .
flutter run -d windows
```

## Đưa art từ Bone Anim sang Brushloom

```bash
# 1. Bone Anim: export {include:["project"]} → giải nén lấy <tên>.boneanim.json
# 2. Chuyển thành file nhiều lớp
python tool/boneanim_to_ora.py capybarra.boneanim.json capybarra.ora --preview preview.png
```

Mỗi slot thành một lớp, đặt đúng vị trí tư thế setup, theo thứ tự vẽ. Skin `default` và các skin
đang bật trong editor thì hiện; ảnh của các skin khác thành lớp **ẩn** tên `slot [skin]`, nằm ngay
trên slot của nó. Mặc định dựng ở độ phân giải gốc của art (tối đa 3×). Cần Pillow.

## Cấu trúc

```
lib/
  main.dart
  screens/studio_screen.dart    thanh trên, bố cục, panel
  widgets/drawing_canvas.dart   xử lý chạm/Pencil/cử chỉ + vẽ canvas
  widgets/*_panel.dart, side_bar.dart
  state/document.dart           layer, lịch sử undo/redo, công cụ, nét đang vẽ
  state/view_transform.dart     zoom/xoay/di chuyển canvas
  engine/stroke_renderer.dart   cách vẽ từng loại bút
  engine/stabilizer.dart        ổn định nét
  engine/flood_fill.dart        đổ màu (chạy trên isolate riêng)
  services/exporter.dart        xuất PNG qua share_plus
tool/serve_web.py               server web cho mạng LAN
```

Mỗi layer là một `ui.Image`. Khi nhấc bút, nét được "nướng" vào ảnh của layer. Layer là bất biến
nên mỗi bước undo chỉ giữ ảnh của layer đã thay đổi.

## Có thể làm tiếp

- Smudge, vùng chọn, biến đổi (transform)
- Lưu/mở file dự án nhiều lớp
- Vẽ nét theo từng đoạn để nét rất dài vẫn mượt
