// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Vietnamese (`vi`).
class AppLocalizationsVi extends AppLocalizations {
  AppLocalizationsVi([String locale = 'vi']) : super(locale);

  @override
  String get language => 'Ngôn ngữ';

  @override
  String get languageSystem => 'Theo thiết bị';

  @override
  String get galleryTitle => 'Thư viện';

  @override
  String galleryCount(int count) {
    return 'Brushloom · $count tác phẩm';
  }

  @override
  String get importButton => 'Nhập';

  @override
  String get importFromFiles => 'Từ Tệp (.ora nhiều lớp / ảnh)';

  @override
  String get importFromPhotos => 'Từ thư viện ảnh';

  @override
  String get pasteFromClipboard => 'Dán ảnh từ clipboard';

  @override
  String get newArtwork => 'Tác phẩm mới';

  @override
  String get emptyTitle => 'Chưa có tác phẩm nào';

  @override
  String get emptyHint =>
      'Tạo canvas mới hoặc nhập file .ora / ảnh để bắt đầu.';

  @override
  String get createFirst => 'Tạo tác phẩm đầu tiên';

  @override
  String storeOpenFailed(String error) {
    return 'Không mở được kho tác phẩm: $error';
  }

  @override
  String openFailed(String name, String error) {
    return 'Không mở được \"$name\": $error';
  }

  @override
  String get timelapseLost =>
      'Không đọc được time-lapse cũ; time-lapse sẽ bắt đầu lại từ bức tranh hiện tại.';

  @override
  String get clipboardNoImage => 'Clipboard không có ảnh';

  @override
  String get pastedImageName => 'Ảnh dán';

  @override
  String importFailed(String error) {
    return 'Không nhập được file: $error';
  }

  @override
  String get renameArtwork => 'Đổi tên tác phẩm';

  @override
  String duplicated(String name) {
    return 'Đã nhân bản \"$name\"';
  }

  @override
  String get artworkEmpty => 'Tác phẩm này còn trống';

  @override
  String get noMergedImage =>
      'File thiếu ảnh gộp, hãy mở tác phẩm rồi xuất PNG';

  @override
  String deleteTitle(String name) {
    return 'Xoá \"$name\"?';
  }

  @override
  String get deleteBody =>
      'Tác phẩm, các lớp và time-lapse sẽ bị xoá vĩnh viễn khỏi máy, không khôi phục được.';

  @override
  String get cancel => 'Huỷ';

  @override
  String get delete => 'Xoá';

  @override
  String get rename => 'Đổi tên';

  @override
  String get duplicate => 'Nhân bản';

  @override
  String get shareOra => 'Chia sẻ .ora (nhiều lớp)';

  @override
  String get sharePng => 'Chia sẻ PNG';

  @override
  String errorGeneric(String error) {
    return 'Lỗi: $error';
  }

  @override
  String get imageDefaultName => 'Ảnh';

  @override
  String today(String time) {
    return 'Hôm nay $time';
  }

  @override
  String yesterday(String time) {
    return 'Hôm qua $time';
  }

  @override
  String cardDetails(int width, int height, int layers, String when) {
    return '$width×$height · $layers lớp · $when';
  }

  @override
  String get moreOptions => 'Tuỳ chọn';

  @override
  String get presetScreenLandscape => 'Màn hình (ngang)';

  @override
  String get presetScreenPortrait => 'Màn hình (dọc)';

  @override
  String get presetSquare => 'Vuông';

  @override
  String get preset43 => '4:3 ngang';

  @override
  String get nameLabel => 'Tên';

  @override
  String get canvasSize => 'Kích thước canvas (px)';

  @override
  String get custom => 'Tự chọn';

  @override
  String get widthLabel => 'Rộng';

  @override
  String get heightLabel => 'Cao';

  @override
  String edgeRange(int min, int max) {
    return 'Mỗi cạnh từ $min đến $max px.';
  }

  @override
  String get create => 'Tạo';

  @override
  String get untitled => 'Không tên';

  @override
  String artworkNumber(int n) {
    return 'Tác phẩm $n';
  }

  @override
  String copyOf(String name) {
    return '$name (bản sao)';
  }

  @override
  String get artworkNameHint => 'Tên tác phẩm';

  @override
  String get save => 'Lưu';

  @override
  String saveFailed(String error) {
    return 'Không lưu được tác phẩm: $error';
  }

  @override
  String get notSavedTitle => 'Chưa lưu được';

  @override
  String get notSavedBody =>
      'Thay đổi mới nhất chưa được lưu. Vẫn quay về thư viện?';

  @override
  String get stay => 'Ở lại';

  @override
  String get discardChanges => 'Bỏ thay đổi';

  @override
  String renameFailed(String error) {
    return 'Không đổi tên được: $error';
  }

  @override
  String exportImageFailed(String error) {
    return 'Không xuất được ảnh: $error';
  }

  @override
  String readImageFailed(String error) {
    return 'Không đọc được ảnh: $error';
  }

  @override
  String get clipboardWebHint =>
      'Không đọc được clipboard. Trên web hãy bấm ⌘V / Ctrl+V khi đang ở canvas.';

  @override
  String openImageFailed(String error) {
    return 'Không mở được ảnh: $error';
  }

  @override
  String get oraOpensInGallery =>
      'File .ora mở thành tác phẩm riêng: về Thư viện → Nhập.';

  @override
  String openFileFailed(String error) {
    return 'Không mở được file: $error';
  }

  @override
  String saveOraFailed(String error) {
    return 'Không lưu được file .ora: $error';
  }

  @override
  String get renderFailed => 'không tạo được ảnh';

  @override
  String get menuImportPhoto => 'Nhập ảnh từ thư viện';

  @override
  String get menuImportFile => 'Nhập ảnh từ Tệp';

  @override
  String get menuShareOra => 'Chia sẻ file nhiều lớp (.ora)';

  @override
  String get exportPng => 'Xuất PNG';

  @override
  String get exportPngTransparent => 'Xuất PNG (nền trong suốt)';

  @override
  String get menuTimelapse => 'Time-lapse (xem / xuất video)';

  @override
  String get fitScreen => 'Vừa màn hình';

  @override
  String get lastSaveFailed => 'Lần lưu gần nhất bị lỗi, sẽ thử lại';

  @override
  String get toolBrushHint => 'Bút (chạm lần nữa để chọn loại bút)';

  @override
  String get toolEraser => 'Tẩy';

  @override
  String get toolFill => 'Đổ màu';

  @override
  String get layers => 'Lớp';

  @override
  String get undoDone => 'Hoàn tác';

  @override
  String get redoDone => 'Làm lại';

  @override
  String get layerHiddenDraw => 'Lớp đang bị ẩn — bật hiển thị để vẽ';

  @override
  String get layerHiddenFill => 'Lớp đang bị ẩn — bật hiển thị để đổ màu';

  @override
  String get imageAddedAsLayer => 'Đã thêm ảnh thành lớp mới';

  @override
  String get pencilDetected =>
      'Đã nhận Apple Pencil — ngón tay chỉ dùng cho cử chỉ';

  @override
  String layerNumber(int n) {
    return 'Lớp $n';
  }

  @override
  String get oraInvalid => 'File không phải OpenRaster (.ora) hợp lệ';

  @override
  String get oraNoStack => 'Thiếu stack.xml trong file .ora';

  @override
  String get oraNoSize => 'stack.xml không có kích thước canvas';

  @override
  String get oraNoLayers => 'File .ora không có lớp nào';

  @override
  String timelapseBroken(String reason) {
    return 'Time-lapse hỏng: $reason';
  }

  @override
  String get tlBadFormat => 'sai định dạng';

  @override
  String get tlNewerVersion => 'phiên bản mới hơn app';

  @override
  String get tlUnknownOp => 'thao tác lạ';

  @override
  String get tlLayerNoImage => 'lớp thiếu ảnh';

  @override
  String tlUnknownEvent(int tag) {
    return 'sự kiện lạ $tag';
  }

  @override
  String get tlTruncated => 'file bị cắt ngang';

  @override
  String get tlSlow =>
      'Máy xử lý không kịp nên video có thể dài hơn dự kiến một chút.';

  @override
  String videoExported(String format, String size) {
    return 'Đã xuất video $format ($size MB)';
  }

  @override
  String timelapseFailed(String error) {
    return 'Lỗi khi tạo time-lapse: $error';
  }

  @override
  String get noStrokesYet => 'Chưa có nét vẽ nào để dựng time-lapse.';

  @override
  String mode30s(String duration) {
    return '30 giây ($duration)';
  }

  @override
  String modeFull(String duration) {
    return 'Đầy đủ ($duration)';
  }

  @override
  String timelapseInfo(int strokes, int width, int height, String duration) {
    return '$strokes nét · video $width×$height, 30 fps, dài $duration';
  }

  @override
  String hiddenLayersInfo(int count) {
    return '$count lớp ẩn khỏi time-lapse';
  }

  @override
  String get cancelExport => 'Huỷ xuất';

  @override
  String get stop => 'Dừng';

  @override
  String get play => 'Xem';

  @override
  String get exportRealtimeHint =>
      'Ghi theo thời gian thực, mất khoảng bằng độ dài video';

  @override
  String get exportNativeHint =>
      'Mã hoá H.264 MP4 ngay trên iPad, nhanh hơn độ dài video';

  @override
  String get packaging => 'Đang đóng gói…';

  @override
  String get exportVideo => 'Xuất video';

  @override
  String get videoUnsupportedNative =>
      'Xuất video hiện có trên iPad và bản web.';

  @override
  String get videoUnsupportedDevice => 'Thiết bị này chưa hỗ trợ xuất video.';

  @override
  String get videoUnsupportedBrowser =>
      'Trình duyệt này không hỗ trợ ghi video (MediaRecorder).';

  @override
  String get videoCreateFailed => 'Không tạo được video';

  @override
  String get eraserTitle => 'Tẩy — kiểu đầu tẩy';

  @override
  String get brushLibrary => 'Thư viện bút';

  @override
  String get fingerDrawing => 'Vẽ bằng ngón tay';

  @override
  String get fingerDrawingHint =>
      'Tắt khi dùng Apple Pencil để chống chạm lòng bàn tay';

  @override
  String get fillHint =>
      'Chạm vào vùng kín để đổ màu vào lớp đang chọn. Vùng được xác định theo tất cả các lớp đang hiển thị.';

  @override
  String fillTolerance(int percent) {
    return 'Ngưỡng màu: $percent%';
  }

  @override
  String get smoothingTitle => 'Làm mượt nét';

  @override
  String get presetOff => 'Tắt';

  @override
  String get presetLight => 'Nhẹ';

  @override
  String get presetLineArt => 'Line art';

  @override
  String get presetVerySmooth => 'Rất mượt';

  @override
  String get streamLine => 'StreamLine';

  @override
  String get streamLineHint =>
      'Nét đi theo bút như kéo bằng sợi dây. Khử gợn nhỏ.';

  @override
  String get stabilization => 'Ổn định';

  @override
  String get stabilizationHint =>
      'Lấy trung bình nét, càng vẽ nhanh càng mạnh: kéo nhanh ra đường thẳng, cong đều.';

  @override
  String get motionFiltering => 'Lọc rung';

  @override
  String get motionFilteringHint =>
      'Cắt rung tay ở mọi tốc độ mà không làm nét nhanh bị trễ.';

  @override
  String get expression => 'Biểu cảm';

  @override
  String get expressionHint =>
      'Đi kèm Lọc rung: giữ lại các nét vẩy nhanh cho sinh động.';

  @override
  String get brushPen => 'Bút mực';

  @override
  String get brushPencil => 'Bút chì';

  @override
  String get brushMarker => 'Bút dạ';

  @override
  String get brushAirbrush => 'Phun sơn';

  @override
  String get brushCalligraphy => 'Thư pháp';

  @override
  String get blendNormal => 'Bình thường';

  @override
  String get blendMultiply => 'Nhân (Multiply)';

  @override
  String get blendDarken => 'Tối hơn (Darken)';

  @override
  String get blendColorBurn => 'Đốt màu (Color Burn)';

  @override
  String get blendScreen => 'Phủ sáng (Screen)';

  @override
  String get blendLighten => 'Sáng hơn (Lighten)';

  @override
  String get blendColorDodge => 'Né màu (Color Dodge)';

  @override
  String get blendAdd => 'Cộng (Add)';

  @override
  String get blendOverlay => 'Lớp phủ (Overlay)';

  @override
  String get blendSoftLight => 'Ánh sáng dịu (Soft Light)';

  @override
  String get blendHardLight => 'Ánh sáng gắt (Hard Light)';

  @override
  String get blendDifference => 'Hiệu (Difference)';

  @override
  String get blendExclusion => 'Loại trừ (Exclusion)';

  @override
  String get blendHue => 'Sắc độ (Hue)';

  @override
  String get blendSaturation => 'Bão hoà (Saturation)';

  @override
  String get blendColor => 'Màu (Color)';

  @override
  String get blendLuminosity => 'Độ sáng (Luminosity)';

  @override
  String get colorTitle => 'Màu sắc';

  @override
  String get recentColors => 'Gần đây';

  @override
  String get palette => 'Bảng màu';

  @override
  String get addLayer => 'Thêm lớp';

  @override
  String layerOpacity(String name, int percent) {
    return 'Độ mờ \"$name\": $percent%';
  }

  @override
  String get blend => 'Hoà trộn';

  @override
  String get hideFromTimelapse => 'Ẩn khỏi time-lapse';

  @override
  String get hideFromTimelapseHint =>
      'Vẫn thấy khi vẽ, nhưng không xuất hiện trong video (vd. lớp phác thảo)';

  @override
  String get mergeDown => 'Gộp xuống';

  @override
  String get clearLayer => 'Xoá nội dung';

  @override
  String get deleteLayer => 'Xoá lớp';

  @override
  String get eyedropperHint => 'Hút màu (hoặc giữ một ngón tay trên canvas)';

  @override
  String get undoHint => 'Hoàn tác (chạm 2 ngón)';

  @override
  String get redoHint => 'Làm lại (chạm 3 ngón)';

  @override
  String get historyMenu => 'Lịch sử (tua lại, khôi phục, rẽ nhánh)';

  @override
  String get historyTitle => 'Lịch sử';

  @override
  String historySteps(int count) {
    return '$count bước';
  }

  @override
  String historySince(String date) {
    return 'từ $date';
  }

  @override
  String historyStepOf(int step, int total) {
    return 'Bước $step / $total';
  }

  @override
  String get histStart => 'Canvas trống';

  @override
  String histStroke(String brush) {
    return 'Nét vẽ · $brush';
  }

  @override
  String histErase(String brush) {
    return 'Tẩy · $brush';
  }

  @override
  String get histSelect => 'Chọn lớp';

  @override
  String get histDuplicate => 'Nhân bản lớp';

  @override
  String get histClear => 'Xoá nội dung lớp';

  @override
  String get histMove => 'Đổi thứ tự lớp';

  @override
  String get histVisibility => 'Ẩn / hiện lớp';

  @override
  String get histOpacityStart => 'Bắt đầu chỉnh độ mờ';

  @override
  String get histOpacity => 'Độ mờ lớp';

  @override
  String get histBlend => 'Chế độ hoà trộn';

  @override
  String histAddImage(String name) {
    return 'Ảnh \"$name\"';
  }

  @override
  String get histLoad => 'Mở file';

  @override
  String get histRestore => 'Khôi phục từ lịch sử';

  @override
  String get historyRestore => 'Khôi phục về đây';

  @override
  String get historyBranch => 'Tác phẩm mới từ đây';

  @override
  String get historyRecoverLayer => 'Lấy lại lớp';

  @override
  String get historyRestored =>
      'Đã khôi phục. Hoàn tác để lấy lại bản mới hơn.';

  @override
  String historyBranched(String name) {
    return 'Đã tạo \"$name\" trong Thư viện';
  }

  @override
  String branchName(String name) {
    return '$name (nhánh)';
  }

  @override
  String restoredLayerName(String name) {
    return '$name (khôi phục)';
  }

  @override
  String layerRecovered(String name) {
    return 'Đã lấy lại lớp \"$name\"';
  }

  @override
  String get historySizeChanged =>
      'Lúc đó canvas có kích thước khác; hãy dùng \"Tác phẩm mới từ đây\".';

  @override
  String historyRebuilding(int done, int total) {
    return 'Đang dựng lại… $done/$total';
  }

  @override
  String get historyNow => 'Hiện tại';

  @override
  String get historyPickLayer => 'Chọn lớp ở thời điểm đó';

  @override
  String get historyEmpty => 'Chưa có gì trong lịch sử.';

  @override
  String get historyTimeUnknown => 'không rõ thời gian';

  @override
  String historyBranchFailed(String error) {
    return 'Không tạo được tác phẩm: $error';
  }

  @override
  String get tlLength => 'Thời lượng';

  @override
  String get tlFormat => 'Khung hình';

  @override
  String get fmtOriginal => 'Như canvas';

  @override
  String get fmtPortrait => '9:16';

  @override
  String get fmtSquare => '1:1';

  @override
  String get fmtPortraitHint => 'Dọc cho TikTok, Reels, Shorts';

  @override
  String get followCam => 'Camera theo nét vẽ';

  @override
  String get followCamHint =>
      'Tự zoom vào chỗ đang vẽ, cuối video lùi ra cho thấy cả bức tranh.';

  @override
  String get trimAndSpeed => 'Cắt & tốc độ';

  @override
  String get trimHint =>
      'Kéo hai đầu để cắt phần đầu / cuối. Chạm vào thanh để đặt vạch và chọn đoạn.';

  @override
  String segmentInfo(int n, int count) {
    return 'Đoạn $n / $count';
  }

  @override
  String get splitHere => 'Chia tại vạch';

  @override
  String get mergeNext => 'Gộp với đoạn sau';

  @override
  String get resetEdit => 'Đặt lại';

  @override
  String get watermarkSection => 'Watermark & chữ ký';

  @override
  String get watermarkTextLabel => 'Chữ, vd. @tencuaban';

  @override
  String get signatureLayer => 'Chữ ký từ một lớp';

  @override
  String get signatureNone => 'Không dùng';

  @override
  String get signatureHint =>
      'Mẹo: ký trên một lớp riêng và ẩn lớp đó khỏi time-lapse: chữ ký được đóng lên video mà không bị vẽ lại trong video.';

  @override
  String get signatureEmpty => 'Lớp này trống';

  @override
  String get watermarkCorner => 'Góc';

  @override
  String watermarkOpacity(int percent) {
    return 'Độ đậm $percent%';
  }

  @override
  String videoLength(String length) {
    return 'Video $length';
  }

  @override
  String get assistMenu => 'Trợ lý (AI)';

  @override
  String get assistTitle => 'Trợ lý';

  @override
  String get assistIntro =>
      'Các công cụ thông minh giúp tô màu phẳng, làm sạch nét và chọn màu. Chạy hoàn toàn trên máy: tranh của bạn không được gửi đi đâu.';

  @override
  String get assistEnable => 'Bật trợ lý';

  @override
  String get assistOn => 'Đang bật trợ lý';

  @override
  String get assistFlatsTitle => 'Tô màu nền phẳng tự động';

  @override
  String get assistFlatsHint =>
      'Dùng lớp đang chọn làm nét viền, tô mỗi vùng kín một màu phẳng trên lớp mới bên dưới. Sau đó dùng công cụ đổ màu để đổi màu từng vùng.';

  @override
  String assistGap(int px) {
    return 'Khép khe hở tới $px px';
  }

  @override
  String get assistFillBackground => 'Tô cả nền bên ngoài';

  @override
  String get assistUsePalette => 'Dùng bảng màu gợi ý';

  @override
  String get assistMakeFlats => 'Tạo màu phẳng';

  @override
  String assistFlatsDone(int count, String name) {
    return 'Đã tô $count vùng trên lớp \"$name\"';
  }

  @override
  String get assistFlatsNone =>
      'Không thấy vùng kín nào trên lớp này. Thử tăng mức khép khe hở.';

  @override
  String get assistFlatsLayer => 'Màu phẳng';

  @override
  String get assistCleanTitle => 'Làm sạch nét';

  @override
  String get assistCleanHint =>
      'Xoá các đốm lẻ và vệt mờ trên lớp đang chọn. Bản thân nét vẽ không bị vẽ lại. Hoàn tác để lấy lại như cũ.';

  @override
  String assistSpeck(int px) {
    return 'Đốm nhỏ hơn $px px';
  }

  @override
  String get assistFaint => 'Xoá vệt mờ';

  @override
  String get assistClean => 'Làm sạch lớp đang chọn';

  @override
  String assistCleanDone(int count, int pixels) {
    return 'Đã xoá $count đốm ($pixels px)';
  }

  @override
  String get assistCleanNothing => 'Lớp này không có gì cần làm sạch';

  @override
  String get assistPaletteTitle => 'Gợi ý bảng màu';

  @override
  String get assistPaletteHint => 'Chạm vào một màu để vẽ bằng màu đó.';

  @override
  String get assistFromPicture => 'Từ bức tranh';

  @override
  String get assistComplementary => 'Bổ túc';

  @override
  String get assistAnalogous => 'Tương đồng';

  @override
  String get assistTriadic => 'Bộ ba';

  @override
  String get assistSplit => 'Bổ túc tách';

  @override
  String get assistShades => 'Sáng đến tối';

  @override
  String get assistColorPicked => 'Đã chọn màu';

  @override
  String get assistWorking => 'Đang xử lý…';

  @override
  String assistFailed(String error) {
    return 'Trợ lý không làm được: $error';
  }

  @override
  String histAssistFlats(String name) {
    return 'Trợ lý: $name';
  }

  @override
  String get histAssistClean => 'Trợ lý: làm sạch nét';

  @override
  String get finishToPen => 'Kéo nét tới chỗ nhấc bút';

  @override
  String get finishToPenOff => 'Tắt: nét dừng đúng chỗ đang vẽ, như Procreate';

  @override
  String get finishToPenOn => 'Bật: khi nhấc bút, nét chạy tiếp tới chỗ nhấc';

  @override
  String get finishToPenHint =>
      'Khi có StreamLine, nét đi sau đầu bút. Tắt: nhấc bút là nét dừng đúng chỗ bạn thấy, dễ đặt điểm kết thúc. Bật: nét bắt kịp chỗ nhấc bút, có thể bị vẩy.';

  @override
  String get aiButton => 'Nhân vật AI';

  @override
  String get aiTitle => 'Nhân vật AI để rig';

  @override
  String get aiIntro =>
      'Chọn ảnh một nhân vật. AI vẽ lại thành các bộ phận rời (vẽ bù phần bị che) theo góc nhìn bạn chọn, đã gắn sẵn lên xương để làm animation.';

  @override
  String get aiSignIn =>
      'Đăng nhập bằng Apple để dùng nhân vật AI. Credit đi theo Apple ID của bạn.';

  @override
  String get aiOnlyIos => 'Nhân vật AI có trong ứng dụng trên iPad.';

  @override
  String aiCredits(int count) {
    return '$count credit';
  }

  @override
  String get aiBuy => 'Mua credit';

  @override
  String get aiBuyTitle => 'Mua credit';

  @override
  String aiProductCredits(int count) {
    return '$count nhân vật AI';
  }

  @override
  String get aiNoProducts => 'Hiện chưa có gói credit nào.';

  @override
  String aiBought(int count) {
    return 'Đã cộng $count credit';
  }

  @override
  String aiPurchaseFailed(String error) {
    return 'Mua không thành công: $error';
  }

  @override
  String get aiPickImage => 'Chọn ảnh nhân vật';

  @override
  String get aiChangeImage => 'Đổi ảnh';

  @override
  String get aiViews => 'Góc nhìn';

  @override
  String get aiViewSide => 'Nhìn ngang (quay phải)';

  @override
  String get aiViewFront => 'Chính diện';

  @override
  String aiGenerate(int cost) {
    return 'Tạo · $cost credit';
  }

  @override
  String get aiNeedCredits => 'Không đủ credit';

  @override
  String get aiWorking =>
      'Đang vẽ các bộ phận… khoảng 2 phút. Bạn có thể rời màn hình này, kết quả sẽ nằm trong danh sách.';

  @override
  String aiFailed(String reason) {
    return 'Lỗi: $reason. Credit đã được hoàn lại.';
  }

  @override
  String get aiModeration => 'ảnh này không được phép';

  @override
  String get aiRecent => 'Gần đây';

  @override
  String get aiNoJobs => 'Chưa có gì';

  @override
  String get aiOpen => 'Mở thành tranh';

  @override
  String get aiShareOra => 'Chia sẻ .ora';

  @override
  String get aiExpired => 'Kết quả này đã hết hạn';

  @override
  String get aiSignOut => 'Đăng xuất';

  @override
  String get aiDeleteAccount => 'Xoá tài khoản';

  @override
  String get aiDeleteAccountBody =>
      'Xoá tài khoản AI cùng credit và kết quả. Không thể hoàn tác.';

  @override
  String aiError(String error) {
    return 'Có lỗi: $error';
  }

  @override
  String get aiStatusQueued => 'Đang chờ';

  @override
  String get aiStatusRunning => 'Đang vẽ';

  @override
  String get aiStatusDone => 'Xong';

  @override
  String get aiStatusFailed => 'Lỗi';

  @override
  String get toolMoveHint =>
      'Di chuyển (V): kéo để dời nét vẽ trên lớp đang chọn';

  @override
  String get layerHiddenMove => 'Lớp đang ẩn: hãy hiện lớp để di chuyển';

  @override
  String get histTranslate => 'Di chuyển nội dung lớp';
}
