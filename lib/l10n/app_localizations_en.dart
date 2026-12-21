// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'Device language';

  @override
  String get galleryTitle => 'Gallery';

  @override
  String galleryCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count artworks',
      one: '1 artwork',
    );
    return 'Brushloom · $_temp0';
  }

  @override
  String get importButton => 'Import';

  @override
  String get importFromFiles => 'From Files (.ora layers / image)';

  @override
  String get importFromPhotos => 'From Photos';

  @override
  String get pasteFromClipboard => 'Paste image from clipboard';

  @override
  String get newArtwork => 'New artwork';

  @override
  String get emptyTitle => 'No artworks yet';

  @override
  String get emptyHint =>
      'Create a new canvas or import an .ora file or image to start.';

  @override
  String get createFirst => 'Create your first artwork';

  @override
  String storeOpenFailed(String error) {
    return 'Couldn\'t open the artwork storage: $error';
  }

  @override
  String openFailed(String name, String error) {
    return 'Couldn\'t open \"$name\": $error';
  }

  @override
  String get timelapseLost =>
      'Couldn\'t read the saved time-lapse; it starts again from the current picture.';

  @override
  String get clipboardNoImage => 'No image on the clipboard';

  @override
  String get pastedImageName => 'Pasted image';

  @override
  String importFailed(String error) {
    return 'Couldn\'t import the file: $error';
  }

  @override
  String get renameArtwork => 'Rename artwork';

  @override
  String duplicated(String name) {
    return 'Duplicated \"$name\"';
  }

  @override
  String get artworkEmpty => 'This artwork is still empty';

  @override
  String get noMergedImage =>
      'The file has no flattened image; open the artwork and export PNG';

  @override
  String deleteTitle(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String get deleteBody =>
      'The artwork, its layers and its time-lapse are removed from this device for good. This can\'t be undone.';

  @override
  String get cancel => 'Cancel';

  @override
  String get delete => 'Delete';

  @override
  String get rename => 'Rename';

  @override
  String get duplicate => 'Duplicate';

  @override
  String get shareOra => 'Share .ora (layers)';

  @override
  String get sharePng => 'Share PNG';

  @override
  String errorGeneric(String error) {
    return 'Error: $error';
  }

  @override
  String get imageDefaultName => 'Image';

  @override
  String today(String time) {
    return 'Today $time';
  }

  @override
  String yesterday(String time) {
    return 'Yesterday $time';
  }

  @override
  String cardDetails(int width, int height, int layers, String when) {
    String _temp0 = intl.Intl.pluralLogic(
      layers,
      locale: localeName,
      other: '$layers layers',
      one: '1 layer',
    );
    return '$width×$height · $_temp0 · $when';
  }

  @override
  String get moreOptions => 'Options';

  @override
  String get presetScreenLandscape => 'Screen (landscape)';

  @override
  String get presetScreenPortrait => 'Screen (portrait)';

  @override
  String get presetSquare => 'Square';

  @override
  String get preset43 => '4:3 landscape';

  @override
  String get nameLabel => 'Name';

  @override
  String get canvasSize => 'Canvas size (px)';

  @override
  String get custom => 'Custom';

  @override
  String get widthLabel => 'Width';

  @override
  String get heightLabel => 'Height';

  @override
  String edgeRange(int min, int max) {
    return 'Each side from $min to $max px.';
  }

  @override
  String get create => 'Create';

  @override
  String get untitled => 'Untitled';

  @override
  String artworkNumber(int n) {
    return 'Artwork $n';
  }

  @override
  String copyOf(String name) {
    return '$name (copy)';
  }

  @override
  String get artworkNameHint => 'Artwork name';

  @override
  String get save => 'Save';

  @override
  String saveFailed(String error) {
    return 'Couldn\'t save the artwork: $error';
  }

  @override
  String get notSavedTitle => 'Not saved yet';

  @override
  String get notSavedBody =>
      'The latest changes aren\'t saved. Go back to the gallery anyway?';

  @override
  String get stay => 'Stay';

  @override
  String get discardChanges => 'Discard changes';

  @override
  String renameFailed(String error) {
    return 'Couldn\'t rename: $error';
  }

  @override
  String exportImageFailed(String error) {
    return 'Couldn\'t export the image: $error';
  }

  @override
  String readImageFailed(String error) {
    return 'Couldn\'t read the image: $error';
  }

  @override
  String get clipboardWebHint =>
      'Couldn\'t read the clipboard. On the web, press ⌘V / Ctrl+V while on the canvas.';

  @override
  String openImageFailed(String error) {
    return 'Couldn\'t open the image: $error';
  }

  @override
  String get oraOpensInGallery =>
      '.ora files open as their own artwork: Gallery → Import.';

  @override
  String openFileFailed(String error) {
    return 'Couldn\'t open the file: $error';
  }

  @override
  String saveOraFailed(String error) {
    return 'Couldn\'t save the .ora file: $error';
  }

  @override
  String get renderFailed => 'couldn\'t render the picture';

  @override
  String get menuImportPhoto => 'Import image from Photos';

  @override
  String get menuImportFile => 'Import image from Files';

  @override
  String get menuShareOra => 'Share layered file (.ora)';

  @override
  String get exportPng => 'Export PNG';

  @override
  String get exportPngTransparent => 'Export PNG (transparent)';

  @override
  String get menuTimelapse => 'Time-lapse (watch / export video)';

  @override
  String get fitScreen => 'Fit to screen';

  @override
  String get lastSaveFailed => 'The last save failed; it will try again';

  @override
  String get toolBrushHint => 'Brush (tap again to pick a brush)';

  @override
  String get toolEraser => 'Eraser';

  @override
  String get toolFill => 'Fill';

  @override
  String get layers => 'Layers';

  @override
  String get undoDone => 'Undo';

  @override
  String get redoDone => 'Redo';

  @override
  String get layerHiddenDraw => 'This layer is hidden — show it to draw';

  @override
  String get layerHiddenFill => 'This layer is hidden — show it to fill';

  @override
  String get imageAddedAsLayer => 'Image added as a new layer';

  @override
  String get pencilDetected =>
      'Apple Pencil detected — fingers are now for gestures only';

  @override
  String layerNumber(int n) {
    return 'Layer $n';
  }

  @override
  String get oraInvalid => 'Not a valid OpenRaster (.ora) file';

  @override
  String get oraNoStack => 'stack.xml is missing from the .ora file';

  @override
  String get oraNoSize => 'stack.xml has no canvas size';

  @override
  String get oraNoLayers => 'The .ora file has no layers';

  @override
  String timelapseBroken(String reason) {
    return 'Damaged time-lapse: $reason';
  }

  @override
  String get tlBadFormat => 'wrong format';

  @override
  String get tlNewerVersion => 'made by a newer version of the app';

  @override
  String get tlUnknownOp => 'unknown operation';

  @override
  String get tlLayerNoImage => 'layer without image';

  @override
  String tlUnknownEvent(int tag) {
    return 'unknown event $tag';
  }

  @override
  String get tlTruncated => 'the file is cut off';

  @override
  String get tlSlow =>
      'The device couldn\'t keep up, so the video may be a little longer than planned.';

  @override
  String videoExported(String format, String size) {
    return 'Exported $format video ($size MB)';
  }

  @override
  String timelapseFailed(String error) {
    return 'Time-lapse failed: $error';
  }

  @override
  String get noStrokesYet => 'No strokes yet to build a time-lapse from.';

  @override
  String mode30s(String duration) {
    return '30 seconds ($duration)';
  }

  @override
  String modeFull(String duration) {
    return 'Full ($duration)';
  }

  @override
  String timelapseInfo(int strokes, int width, int height, String duration) {
    String _temp0 = intl.Intl.pluralLogic(
      strokes,
      locale: localeName,
      other: '$strokes strokes',
      one: '1 stroke',
    );
    return '$_temp0 · video $width×$height, 30 fps, $duration long';
  }

  @override
  String hiddenLayersInfo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count layers',
      one: '1 layer',
    );
    return '$_temp0 hidden from the time-lapse';
  }

  @override
  String get cancelExport => 'Cancel export';

  @override
  String get stop => 'Stop';

  @override
  String get play => 'Play';

  @override
  String get exportRealtimeHint =>
      'Records in real time, takes about as long as the video';

  @override
  String get exportNativeHint =>
      'Encodes H.264 MP4 on the iPad, faster than the video length';

  @override
  String get packaging => 'Packaging…';

  @override
  String get exportVideo => 'Export video';

  @override
  String get videoUnsupportedNative =>
      'Video export is available on iPad and on the web.';

  @override
  String get videoUnsupportedDevice => 'This device can\'t export video yet.';

  @override
  String get videoUnsupportedBrowser =>
      'This browser can\'t record video (MediaRecorder).';

  @override
  String get videoCreateFailed => 'Couldn\'t create the video';

  @override
  String get eraserTitle => 'Eraser — tip shape';

  @override
  String get brushLibrary => 'Brush library';

  @override
  String get fingerDrawing => 'Draw with finger';

  @override
  String get fingerDrawingHint =>
      'Turn off when using Apple Pencil, for palm rejection';

  @override
  String get fillHint =>
      'Tap a closed area to fill it on the selected layer. The area is found from all visible layers.';

  @override
  String fillTolerance(int percent) {
    return 'Colour threshold: $percent%';
  }

  @override
  String get smoothingTitle => 'Stroke smoothing';

  @override
  String get presetOff => 'Off';

  @override
  String get presetLight => 'Light';

  @override
  String get presetLineArt => 'Line art';

  @override
  String get presetVerySmooth => 'Very smooth';

  @override
  String get streamLine => 'StreamLine';

  @override
  String get streamLineHint =>
      'The line trails the pencil on a string. Removes small wobbles.';

  @override
  String get stabilization => 'Stabilization';

  @override
  String get stabilizationHint =>
      'Averages the stroke, more the faster you draw: fast strokes come out straight and evenly curved.';

  @override
  String get motionFiltering => 'Motion filter';

  @override
  String get motionFilteringHint =>
      'Removes hand tremor at any speed without making fast strokes lag.';

  @override
  String get expression => 'Expression';

  @override
  String get expressionHint =>
      'With motion filter: lets quick flicks through for a livelier line.';

  @override
  String get brushPen => 'Ink pen';

  @override
  String get brushPencil => 'Pencil';

  @override
  String get brushMarker => 'Marker';

  @override
  String get brushAirbrush => 'Airbrush';

  @override
  String get brushCalligraphy => 'Calligraphy';

  @override
  String get blendNormal => 'Normal';

  @override
  String get blendMultiply => 'Multiply';

  @override
  String get blendDarken => 'Darken';

  @override
  String get blendColorBurn => 'Color Burn';

  @override
  String get blendScreen => 'Screen';

  @override
  String get blendLighten => 'Lighten';

  @override
  String get blendColorDodge => 'Color Dodge';

  @override
  String get blendAdd => 'Add';

  @override
  String get blendOverlay => 'Overlay';

  @override
  String get blendSoftLight => 'Soft Light';

  @override
  String get blendHardLight => 'Hard Light';

  @override
  String get blendDifference => 'Difference';

  @override
  String get blendExclusion => 'Exclusion';

  @override
  String get blendHue => 'Hue';

  @override
  String get blendSaturation => 'Saturation';

  @override
  String get blendColor => 'Color';

  @override
  String get blendLuminosity => 'Luminosity';

  @override
  String get colorTitle => 'Colour';

  @override
  String get recentColors => 'Recent';

  @override
  String get palette => 'Palette';

  @override
  String get addLayer => 'Add layer';

  @override
  String layerOpacity(String name, int percent) {
    return 'Opacity \"$name\": $percent%';
  }

  @override
  String get blend => 'Blend';

  @override
  String get hideFromTimelapse => 'Hide from time-lapse';

  @override
  String get hideFromTimelapseHint =>
      'Still visible while drawing, but left out of the video (e.g. a sketch layer)';

  @override
  String get mergeDown => 'Merge down';

  @override
  String get clearLayer => 'Clear';

  @override
  String get deleteLayer => 'Delete layer';

  @override
  String get eyedropperHint => 'Eyedropper (or hold one finger on the canvas)';

  @override
  String get undoHint => 'Undo (two-finger tap)';

  @override
  String get redoHint => 'Redo (three-finger tap)';

  @override
  String get historyMenu => 'History (rewind, restore, branch)';

  @override
  String get historyTitle => 'History';

  @override
  String historySteps(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count steps',
      one: '1 step',
    );
    return '$_temp0';
  }

  @override
  String historySince(String date) {
    return 'since $date';
  }

  @override
  String historyStepOf(int step, int total) {
    return 'Step $step / $total';
  }

  @override
  String get histStart => 'Blank canvas';

  @override
  String histStroke(String brush) {
    return 'Stroke · $brush';
  }

  @override
  String histErase(String brush) {
    return 'Eraser · $brush';
  }

  @override
  String get histSelect => 'Select layer';

  @override
  String get histDuplicate => 'Duplicate layer';

  @override
  String get histClear => 'Clear layer';

  @override
  String get histMove => 'Reorder layers';

  @override
  String get histVisibility => 'Show / hide layer';

  @override
  String get histOpacityStart => 'Start opacity change';

  @override
  String get histOpacity => 'Layer opacity';

  @override
  String get histBlend => 'Blend mode';

  @override
  String histAddImage(String name) {
    return 'Image \"$name\"';
  }

  @override
  String get histLoad => 'Opened file';

  @override
  String get histRestore => 'Restored from history';

  @override
  String get historyRestore => 'Restore to here';

  @override
  String get historyBranch => 'New artwork from here';

  @override
  String get historyRecoverLayer => 'Recover a layer';

  @override
  String get historyRestored => 'Restored. Undo brings the newer version back.';

  @override
  String historyBranched(String name) {
    return 'Created \"$name\" in the gallery';
  }

  @override
  String branchName(String name) {
    return '$name (branch)';
  }

  @override
  String restoredLayerName(String name) {
    return '$name (recovered)';
  }

  @override
  String layerRecovered(String name) {
    return 'Recovered layer \"$name\"';
  }

  @override
  String get historySizeChanged =>
      'The canvas had a different size then; use \"New artwork from here\".';

  @override
  String historyRebuilding(int done, int total) {
    return 'Rebuilding… $done/$total';
  }

  @override
  String get historyNow => 'Now';

  @override
  String get historyPickLayer => 'Pick a layer from that moment';

  @override
  String get historyEmpty => 'Nothing in the history yet.';

  @override
  String get historyTimeUnknown => 'time unknown';

  @override
  String historyBranchFailed(String error) {
    return 'Couldn\'t create the artwork: $error';
  }

  @override
  String get tlLength => 'Length';

  @override
  String get tlFormat => 'Frame';

  @override
  String get fmtOriginal => 'Canvas';

  @override
  String get fmtPortrait => '9:16';

  @override
  String get fmtSquare => '1:1';

  @override
  String get fmtPortraitHint => 'Portrait for TikTok, Reels and Shorts';

  @override
  String get followCam => 'Follow-cam';

  @override
  String get followCamHint =>
      'Zooms in where you draw and pulls back to the whole picture at the end.';

  @override
  String get trimAndSpeed => 'Trim & speed';

  @override
  String get trimHint =>
      'Drag the two handles to cut the start and end. Tap the bar to place the marker and pick a segment.';

  @override
  String segmentInfo(int n, int count) {
    return 'Segment $n of $count';
  }

  @override
  String get splitHere => 'Split at marker';

  @override
  String get mergeNext => 'Join with next';

  @override
  String get resetEdit => 'Reset';

  @override
  String get watermarkSection => 'Watermark & signature';

  @override
  String get watermarkTextLabel => 'Text, e.g. @yourname';

  @override
  String get signatureLayer => 'Signature from a layer';

  @override
  String get signatureNone => 'None';

  @override
  String get signatureHint =>
      'Tip: sign on its own layer and hide it from the time-lapse, so it is stamped on the video but not drawn in it.';

  @override
  String get signatureEmpty => 'That layer is empty';

  @override
  String get watermarkCorner => 'Corner';

  @override
  String watermarkOpacity(int percent) {
    return 'Opacity $percent%';
  }

  @override
  String videoLength(String length) {
    return 'Video $length';
  }

  @override
  String get assistMenu => 'Assistant (AI)';

  @override
  String get assistTitle => 'Assistant';

  @override
  String get assistIntro =>
      'Smart helpers for flatting, cleaning lines and choosing colours. They run entirely on this device: your artwork is never uploaded.';

  @override
  String get assistEnable => 'Turn on the assistant';

  @override
  String get assistOn => 'Assistant on';

  @override
  String get assistFlatsTitle => 'Auto flat colours';

  @override
  String get assistFlatsHint =>
      'Uses the selected layer as line art and puts a flat colour in every closed area, on a new layer underneath. Pick each area later with the fill tool or the eyedropper to recolour.';

  @override
  String assistGap(int px) {
    return 'Close gaps up to $px px';
  }

  @override
  String get assistFillBackground => 'Colour the background too';

  @override
  String get assistUsePalette => 'Use the suggested palette';

  @override
  String get assistMakeFlats => 'Make flats';

  @override
  String assistFlatsDone(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count areas coloured',
      one: '1 area coloured',
    );
    return '$_temp0 on \"$name\"';
  }

  @override
  String get assistFlatsNone =>
      'No closed areas found on this layer. Try closing bigger gaps.';

  @override
  String get assistFlatsLayer => 'Flats';

  @override
  String get assistCleanTitle => 'Clean up lines';

  @override
  String get assistCleanHint =>
      'Removes stray dots and faint smudges from the selected layer. The lines themselves are not redrawn. Undo brings everything back.';

  @override
  String assistSpeck(int px) {
    return 'Dots smaller than $px px';
  }

  @override
  String get assistFaint => 'Remove faint smudges';

  @override
  String get assistClean => 'Clean selected layer';

  @override
  String assistCleanDone(int count, int pixels) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dots',
      one: '1 dot',
    );
    return 'Removed $_temp0 ($pixels px)';
  }

  @override
  String get assistCleanNothing => 'Nothing to clean on this layer';

  @override
  String get assistPaletteTitle => 'Palette ideas';

  @override
  String get assistPaletteHint => 'Tap a colour to paint with it.';

  @override
  String get assistFromPicture => 'From your picture';

  @override
  String get assistComplementary => 'Complementary';

  @override
  String get assistAnalogous => 'Analogous';

  @override
  String get assistTriadic => 'Triadic';

  @override
  String get assistSplit => 'Split complementary';

  @override
  String get assistShades => 'Light to dark';

  @override
  String get assistColorPicked => 'Colour selected';

  @override
  String get assistWorking => 'Working…';

  @override
  String assistFailed(String error) {
    return 'The assistant couldn\'t finish: $error';
  }

  @override
  String histAssistFlats(String name) {
    return 'Assistant: $name';
  }

  @override
  String get histAssistClean => 'Assistant: clean up';

  @override
  String get finishToPen => 'Finish line to the pencil';

  @override
  String get finishToPenOff => 'Off: the line ends where it is, like Procreate';

  @override
  String get finishToPenOn => 'On: on lift the line runs on to the lift point';

  @override
  String get finishToPenHint =>
      'With StreamLine the line trails the pencil. Off, lifting stops the line where you see it, so the end is easy to place. On, it catches up to the lift point, which can flick.';

  @override
  String get aiButton => 'AI character';

  @override
  String get aiTitle => 'AI character rig';

  @override
  String get aiIntro =>
      'Pick a picture of a character. The AI draws it as cut-out parts (hidden areas filled in) in your chosen view, already placed on a skeleton, ready to animate.';

  @override
  String get aiSignIn =>
      'Sign in with Apple to use AI characters. Your credits stay with your Apple ID.';

  @override
  String get aiOnlyIos => 'AI characters are available in the iPad app.';

  @override
  String aiCredits(int count) {
    return '$count credits';
  }

  @override
  String get aiBuy => 'Buy credits';

  @override
  String get aiBuyTitle => 'Buy credits';

  @override
  String aiProductCredits(int count) {
    return '$count AI characters';
  }

  @override
  String get aiNoProducts => 'No credit packs are available right now.';

  @override
  String aiBought(int count) {
    return '$count credits added';
  }

  @override
  String aiPurchaseFailed(String error) {
    return 'Purchase failed: $error';
  }

  @override
  String get aiPickImage => 'Pick a character picture';

  @override
  String get aiChangeImage => 'Change picture';

  @override
  String get aiViews => 'Views';

  @override
  String get aiViewSide => 'Side (facing right)';

  @override
  String get aiViewFront => 'Front';

  @override
  String aiGenerate(int cost) {
    return 'Generate · $cost credit';
  }

  @override
  String get aiNeedCredits => 'Not enough credits';

  @override
  String get aiWorking =>
      'Drawing the parts… about 2 minutes. You can leave this screen; the result will be in the list.';

  @override
  String aiFailed(String reason) {
    return 'Failed: $reason. Your credit was given back.';
  }

  @override
  String get aiModeration => 'this picture is not allowed';

  @override
  String get aiRecent => 'Recent';

  @override
  String get aiNoJobs => 'Nothing yet';

  @override
  String get aiOpen => 'Open as artwork';

  @override
  String get aiShareOra => 'Share .ora';

  @override
  String get aiExpired => 'This result has expired';

  @override
  String get aiSignOut => 'Sign out';

  @override
  String get aiDeleteAccount => 'Delete account';

  @override
  String get aiDeleteAccountBody =>
      'Deletes your AI account, its credits and results. This cannot be undone.';

  @override
  String aiError(String error) {
    return 'Something went wrong: $error';
  }

  @override
  String get aiStatusQueued => 'Waiting';

  @override
  String get aiStatusRunning => 'Drawing';

  @override
  String get aiStatusDone => 'Ready';

  @override
  String get aiStatusFailed => 'Failed';

  @override
  String get toolMoveHint =>
      'Move layer (V): drag to move the art on the active layer';

  @override
  String get layerHiddenMove => 'The layer is hidden: show it to move it';

  @override
  String get histTranslate => 'Move layer content';
}
