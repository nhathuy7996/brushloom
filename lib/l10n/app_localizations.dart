import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_vi.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('vi')
  ];

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'Device language'**
  String get languageSystem;

  /// No description provided for @galleryTitle.
  ///
  /// In en, this message translates to:
  /// **'Gallery'**
  String get galleryTitle;

  /// No description provided for @galleryCount.
  ///
  /// In en, this message translates to:
  /// **'Brushloom · {count, plural, =1{1 artwork} other{{count} artworks}}'**
  String galleryCount(int count);

  /// No description provided for @importButton.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get importButton;

  /// No description provided for @importFromFiles.
  ///
  /// In en, this message translates to:
  /// **'From Files (.ora layers / image)'**
  String get importFromFiles;

  /// No description provided for @importFromPhotos.
  ///
  /// In en, this message translates to:
  /// **'From Photos'**
  String get importFromPhotos;

  /// No description provided for @pasteFromClipboard.
  ///
  /// In en, this message translates to:
  /// **'Paste image from clipboard'**
  String get pasteFromClipboard;

  /// No description provided for @newArtwork.
  ///
  /// In en, this message translates to:
  /// **'New artwork'**
  String get newArtwork;

  /// No description provided for @emptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No artworks yet'**
  String get emptyTitle;

  /// No description provided for @emptyHint.
  ///
  /// In en, this message translates to:
  /// **'Create a new canvas or import an .ora file or image to start.'**
  String get emptyHint;

  /// No description provided for @createFirst.
  ///
  /// In en, this message translates to:
  /// **'Create your first artwork'**
  String get createFirst;

  /// No description provided for @storeOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the artwork storage: {error}'**
  String storeOpenFailed(String error);

  /// No description provided for @openFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open \"{name}\": {error}'**
  String openFailed(String name, String error);

  /// No description provided for @timelapseLost.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read the saved time-lapse; it starts again from the current picture.'**
  String get timelapseLost;

  /// No description provided for @clipboardNoImage.
  ///
  /// In en, this message translates to:
  /// **'No image on the clipboard'**
  String get clipboardNoImage;

  /// No description provided for @pastedImageName.
  ///
  /// In en, this message translates to:
  /// **'Pasted image'**
  String get pastedImageName;

  /// No description provided for @importFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t import the file: {error}'**
  String importFailed(String error);

  /// No description provided for @renameArtwork.
  ///
  /// In en, this message translates to:
  /// **'Rename artwork'**
  String get renameArtwork;

  /// No description provided for @duplicated.
  ///
  /// In en, this message translates to:
  /// **'Duplicated \"{name}\"'**
  String duplicated(String name);

  /// No description provided for @artworkEmpty.
  ///
  /// In en, this message translates to:
  /// **'This artwork is still empty'**
  String get artworkEmpty;

  /// No description provided for @noMergedImage.
  ///
  /// In en, this message translates to:
  /// **'The file has no flattened image; open the artwork and export PNG'**
  String get noMergedImage;

  /// No description provided for @deleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"?'**
  String deleteTitle(String name);

  /// No description provided for @deleteBody.
  ///
  /// In en, this message translates to:
  /// **'The artwork, its layers and its time-lapse are removed from this device for good. This can\'t be undone.'**
  String get deleteBody;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @duplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get duplicate;

  /// No description provided for @shareOra.
  ///
  /// In en, this message translates to:
  /// **'Share .ora (layers)'**
  String get shareOra;

  /// No description provided for @sharePng.
  ///
  /// In en, this message translates to:
  /// **'Share PNG'**
  String get sharePng;

  /// No description provided for @errorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String errorGeneric(String error);

  /// No description provided for @imageDefaultName.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get imageDefaultName;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today {time}'**
  String today(String time);

  /// No description provided for @yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday {time}'**
  String yesterday(String time);

  /// No description provided for @cardDetails.
  ///
  /// In en, this message translates to:
  /// **'{width}×{height} · {layers, plural, =1{1 layer} other{{layers} layers}} · {when}'**
  String cardDetails(int width, int height, int layers, String when);

  /// No description provided for @moreOptions.
  ///
  /// In en, this message translates to:
  /// **'Options'**
  String get moreOptions;

  /// No description provided for @presetScreenLandscape.
  ///
  /// In en, this message translates to:
  /// **'Screen (landscape)'**
  String get presetScreenLandscape;

  /// No description provided for @presetScreenPortrait.
  ///
  /// In en, this message translates to:
  /// **'Screen (portrait)'**
  String get presetScreenPortrait;

  /// No description provided for @presetSquare.
  ///
  /// In en, this message translates to:
  /// **'Square'**
  String get presetSquare;

  /// No description provided for @preset43.
  ///
  /// In en, this message translates to:
  /// **'4:3 landscape'**
  String get preset43;

  /// No description provided for @nameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get nameLabel;

  /// No description provided for @canvasSize.
  ///
  /// In en, this message translates to:
  /// **'Canvas size (px)'**
  String get canvasSize;

  /// No description provided for @custom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get custom;

  /// No description provided for @widthLabel.
  ///
  /// In en, this message translates to:
  /// **'Width'**
  String get widthLabel;

  /// No description provided for @heightLabel.
  ///
  /// In en, this message translates to:
  /// **'Height'**
  String get heightLabel;

  /// No description provided for @edgeRange.
  ///
  /// In en, this message translates to:
  /// **'Each side from {min} to {max} px.'**
  String edgeRange(int min, int max);

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @untitled.
  ///
  /// In en, this message translates to:
  /// **'Untitled'**
  String get untitled;

  /// No description provided for @artworkNumber.
  ///
  /// In en, this message translates to:
  /// **'Artwork {n}'**
  String artworkNumber(int n);

  /// No description provided for @copyOf.
  ///
  /// In en, this message translates to:
  /// **'{name} (copy)'**
  String copyOf(String name);

  /// No description provided for @artworkNameHint.
  ///
  /// In en, this message translates to:
  /// **'Artwork name'**
  String get artworkNameHint;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @saveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the artwork: {error}'**
  String saveFailed(String error);

  /// No description provided for @notSavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Not saved yet'**
  String get notSavedTitle;

  /// No description provided for @notSavedBody.
  ///
  /// In en, this message translates to:
  /// **'The latest changes aren\'t saved. Go back to the gallery anyway?'**
  String get notSavedBody;

  /// No description provided for @stay.
  ///
  /// In en, this message translates to:
  /// **'Stay'**
  String get stay;

  /// No description provided for @discardChanges.
  ///
  /// In en, this message translates to:
  /// **'Discard changes'**
  String get discardChanges;

  /// No description provided for @renameFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t rename: {error}'**
  String renameFailed(String error);

  /// No description provided for @exportImageFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t export the image: {error}'**
  String exportImageFailed(String error);

  /// No description provided for @readImageFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read the image: {error}'**
  String readImageFailed(String error);

  /// No description provided for @clipboardWebHint.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read the clipboard. On the web, press ⌘V / Ctrl+V while on the canvas.'**
  String get clipboardWebHint;

  /// No description provided for @openImageFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the image: {error}'**
  String openImageFailed(String error);

  /// No description provided for @oraOpensInGallery.
  ///
  /// In en, this message translates to:
  /// **'.ora files open as their own artwork: Gallery → Import.'**
  String get oraOpensInGallery;

  /// No description provided for @openFileFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the file: {error}'**
  String openFileFailed(String error);

  /// No description provided for @saveOraFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the .ora file: {error}'**
  String saveOraFailed(String error);

  /// No description provided for @renderFailed.
  ///
  /// In en, this message translates to:
  /// **'couldn\'t render the picture'**
  String get renderFailed;

  /// No description provided for @menuImportPhoto.
  ///
  /// In en, this message translates to:
  /// **'Import image from Photos'**
  String get menuImportPhoto;

  /// No description provided for @menuImportFile.
  ///
  /// In en, this message translates to:
  /// **'Import image from Files'**
  String get menuImportFile;

  /// No description provided for @menuShareOra.
  ///
  /// In en, this message translates to:
  /// **'Share layered file (.ora)'**
  String get menuShareOra;

  /// No description provided for @exportPng.
  ///
  /// In en, this message translates to:
  /// **'Export PNG'**
  String get exportPng;

  /// No description provided for @exportPngTransparent.
  ///
  /// In en, this message translates to:
  /// **'Export PNG (transparent)'**
  String get exportPngTransparent;

  /// No description provided for @menuTimelapse.
  ///
  /// In en, this message translates to:
  /// **'Time-lapse (watch / export video)'**
  String get menuTimelapse;

  /// No description provided for @fitScreen.
  ///
  /// In en, this message translates to:
  /// **'Fit to screen'**
  String get fitScreen;

  /// No description provided for @lastSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'The last save failed; it will try again'**
  String get lastSaveFailed;

  /// No description provided for @toolBrushHint.
  ///
  /// In en, this message translates to:
  /// **'Brush (tap again to pick a brush)'**
  String get toolBrushHint;

  /// No description provided for @toolEraser.
  ///
  /// In en, this message translates to:
  /// **'Eraser'**
  String get toolEraser;

  /// No description provided for @toolFill.
  ///
  /// In en, this message translates to:
  /// **'Fill'**
  String get toolFill;

  /// No description provided for @layers.
  ///
  /// In en, this message translates to:
  /// **'Layers'**
  String get layers;

  /// No description provided for @undoDone.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undoDone;

  /// No description provided for @redoDone.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get redoDone;

  /// No description provided for @layerHiddenDraw.
  ///
  /// In en, this message translates to:
  /// **'This layer is hidden — show it to draw'**
  String get layerHiddenDraw;

  /// No description provided for @layerHiddenFill.
  ///
  /// In en, this message translates to:
  /// **'This layer is hidden — show it to fill'**
  String get layerHiddenFill;

  /// No description provided for @imageAddedAsLayer.
  ///
  /// In en, this message translates to:
  /// **'Image added as a new layer'**
  String get imageAddedAsLayer;

  /// No description provided for @pencilDetected.
  ///
  /// In en, this message translates to:
  /// **'Apple Pencil detected — fingers are now for gestures only'**
  String get pencilDetected;

  /// No description provided for @layerNumber.
  ///
  /// In en, this message translates to:
  /// **'Layer {n}'**
  String layerNumber(int n);

  /// No description provided for @oraInvalid.
  ///
  /// In en, this message translates to:
  /// **'Not a valid OpenRaster (.ora) file'**
  String get oraInvalid;

  /// No description provided for @oraNoStack.
  ///
  /// In en, this message translates to:
  /// **'stack.xml is missing from the .ora file'**
  String get oraNoStack;

  /// No description provided for @oraNoSize.
  ///
  /// In en, this message translates to:
  /// **'stack.xml has no canvas size'**
  String get oraNoSize;

  /// No description provided for @oraNoLayers.
  ///
  /// In en, this message translates to:
  /// **'The .ora file has no layers'**
  String get oraNoLayers;

  /// No description provided for @timelapseBroken.
  ///
  /// In en, this message translates to:
  /// **'Damaged time-lapse: {reason}'**
  String timelapseBroken(String reason);

  /// No description provided for @tlBadFormat.
  ///
  /// In en, this message translates to:
  /// **'wrong format'**
  String get tlBadFormat;

  /// No description provided for @tlNewerVersion.
  ///
  /// In en, this message translates to:
  /// **'made by a newer version of the app'**
  String get tlNewerVersion;

  /// No description provided for @tlUnknownOp.
  ///
  /// In en, this message translates to:
  /// **'unknown operation'**
  String get tlUnknownOp;

  /// No description provided for @tlLayerNoImage.
  ///
  /// In en, this message translates to:
  /// **'layer without image'**
  String get tlLayerNoImage;

  /// No description provided for @tlUnknownEvent.
  ///
  /// In en, this message translates to:
  /// **'unknown event {tag}'**
  String tlUnknownEvent(int tag);

  /// No description provided for @tlTruncated.
  ///
  /// In en, this message translates to:
  /// **'the file is cut off'**
  String get tlTruncated;

  /// No description provided for @tlSlow.
  ///
  /// In en, this message translates to:
  /// **'The device couldn\'t keep up, so the video may be a little longer than planned.'**
  String get tlSlow;

  /// No description provided for @videoExported.
  ///
  /// In en, this message translates to:
  /// **'Exported {format} video ({size} MB)'**
  String videoExported(String format, String size);

  /// No description provided for @timelapseFailed.
  ///
  /// In en, this message translates to:
  /// **'Time-lapse failed: {error}'**
  String timelapseFailed(String error);

  /// No description provided for @noStrokesYet.
  ///
  /// In en, this message translates to:
  /// **'No strokes yet to build a time-lapse from.'**
  String get noStrokesYet;

  /// No description provided for @mode30s.
  ///
  /// In en, this message translates to:
  /// **'30 seconds ({duration})'**
  String mode30s(String duration);

  /// No description provided for @modeFull.
  ///
  /// In en, this message translates to:
  /// **'Full ({duration})'**
  String modeFull(String duration);

  /// No description provided for @timelapseInfo.
  ///
  /// In en, this message translates to:
  /// **'{strokes, plural, =1{1 stroke} other{{strokes} strokes}} · video {width}×{height}, 30 fps, {duration} long'**
  String timelapseInfo(int strokes, int width, int height, String duration);

  /// No description provided for @hiddenLayersInfo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 layer} other{{count} layers}} hidden from the time-lapse'**
  String hiddenLayersInfo(int count);

  /// No description provided for @cancelExport.
  ///
  /// In en, this message translates to:
  /// **'Cancel export'**
  String get cancelExport;

  /// No description provided for @stop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stop;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @exportRealtimeHint.
  ///
  /// In en, this message translates to:
  /// **'Records in real time, takes about as long as the video'**
  String get exportRealtimeHint;

  /// No description provided for @exportNativeHint.
  ///
  /// In en, this message translates to:
  /// **'Encodes H.264 MP4 on the iPad, faster than the video length'**
  String get exportNativeHint;

  /// No description provided for @packaging.
  ///
  /// In en, this message translates to:
  /// **'Packaging…'**
  String get packaging;

  /// No description provided for @exportVideo.
  ///
  /// In en, this message translates to:
  /// **'Export video'**
  String get exportVideo;

  /// No description provided for @videoUnsupportedNative.
  ///
  /// In en, this message translates to:
  /// **'Video export is available on iPad and on the web.'**
  String get videoUnsupportedNative;

  /// No description provided for @videoUnsupportedDevice.
  ///
  /// In en, this message translates to:
  /// **'This device can\'t export video yet.'**
  String get videoUnsupportedDevice;

  /// No description provided for @videoUnsupportedBrowser.
  ///
  /// In en, this message translates to:
  /// **'This browser can\'t record video (MediaRecorder).'**
  String get videoUnsupportedBrowser;

  /// No description provided for @videoCreateFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the video'**
  String get videoCreateFailed;

  /// No description provided for @eraserTitle.
  ///
  /// In en, this message translates to:
  /// **'Eraser — tip shape'**
  String get eraserTitle;

  /// No description provided for @brushLibrary.
  ///
  /// In en, this message translates to:
  /// **'Brush library'**
  String get brushLibrary;

  /// No description provided for @fingerDrawing.
  ///
  /// In en, this message translates to:
  /// **'Draw with finger'**
  String get fingerDrawing;

  /// No description provided for @fingerDrawingHint.
  ///
  /// In en, this message translates to:
  /// **'Turn off when using Apple Pencil, for palm rejection'**
  String get fingerDrawingHint;

  /// No description provided for @fillHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a closed area to fill it on the selected layer. The area is found from all visible layers.'**
  String get fillHint;

  /// No description provided for @fillTolerance.
  ///
  /// In en, this message translates to:
  /// **'Colour threshold: {percent}%'**
  String fillTolerance(int percent);

  /// No description provided for @smoothingTitle.
  ///
  /// In en, this message translates to:
  /// **'Stroke smoothing'**
  String get smoothingTitle;

  /// No description provided for @presetOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get presetOff;

  /// No description provided for @presetLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get presetLight;

  /// No description provided for @presetLineArt.
  ///
  /// In en, this message translates to:
  /// **'Line art'**
  String get presetLineArt;

  /// No description provided for @presetVerySmooth.
  ///
  /// In en, this message translates to:
  /// **'Very smooth'**
  String get presetVerySmooth;

  /// No description provided for @streamLine.
  ///
  /// In en, this message translates to:
  /// **'StreamLine'**
  String get streamLine;

  /// No description provided for @streamLineHint.
  ///
  /// In en, this message translates to:
  /// **'The line trails the pencil on a string. Removes small wobbles.'**
  String get streamLineHint;

  /// No description provided for @stabilization.
  ///
  /// In en, this message translates to:
  /// **'Stabilization'**
  String get stabilization;

  /// No description provided for @stabilizationHint.
  ///
  /// In en, this message translates to:
  /// **'Averages the stroke, more the faster you draw: fast strokes come out straight and evenly curved.'**
  String get stabilizationHint;

  /// No description provided for @motionFiltering.
  ///
  /// In en, this message translates to:
  /// **'Motion filter'**
  String get motionFiltering;

  /// No description provided for @motionFilteringHint.
  ///
  /// In en, this message translates to:
  /// **'Removes hand tremor at any speed without making fast strokes lag.'**
  String get motionFilteringHint;

  /// No description provided for @expression.
  ///
  /// In en, this message translates to:
  /// **'Expression'**
  String get expression;

  /// No description provided for @expressionHint.
  ///
  /// In en, this message translates to:
  /// **'With motion filter: lets quick flicks through for a livelier line.'**
  String get expressionHint;

  /// No description provided for @brushPen.
  ///
  /// In en, this message translates to:
  /// **'Ink pen'**
  String get brushPen;

  /// No description provided for @brushPencil.
  ///
  /// In en, this message translates to:
  /// **'Pencil'**
  String get brushPencil;

  /// No description provided for @brushMarker.
  ///
  /// In en, this message translates to:
  /// **'Marker'**
  String get brushMarker;

  /// No description provided for @brushAirbrush.
  ///
  /// In en, this message translates to:
  /// **'Airbrush'**
  String get brushAirbrush;

  /// No description provided for @brushCalligraphy.
  ///
  /// In en, this message translates to:
  /// **'Calligraphy'**
  String get brushCalligraphy;

  /// No description provided for @blendNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get blendNormal;

  /// No description provided for @blendMultiply.
  ///
  /// In en, this message translates to:
  /// **'Multiply'**
  String get blendMultiply;

  /// No description provided for @blendDarken.
  ///
  /// In en, this message translates to:
  /// **'Darken'**
  String get blendDarken;

  /// No description provided for @blendColorBurn.
  ///
  /// In en, this message translates to:
  /// **'Color Burn'**
  String get blendColorBurn;

  /// No description provided for @blendScreen.
  ///
  /// In en, this message translates to:
  /// **'Screen'**
  String get blendScreen;

  /// No description provided for @blendLighten.
  ///
  /// In en, this message translates to:
  /// **'Lighten'**
  String get blendLighten;

  /// No description provided for @blendColorDodge.
  ///
  /// In en, this message translates to:
  /// **'Color Dodge'**
  String get blendColorDodge;

  /// No description provided for @blendAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get blendAdd;

  /// No description provided for @blendOverlay.
  ///
  /// In en, this message translates to:
  /// **'Overlay'**
  String get blendOverlay;

  /// No description provided for @blendSoftLight.
  ///
  /// In en, this message translates to:
  /// **'Soft Light'**
  String get blendSoftLight;

  /// No description provided for @blendHardLight.
  ///
  /// In en, this message translates to:
  /// **'Hard Light'**
  String get blendHardLight;

  /// No description provided for @blendDifference.
  ///
  /// In en, this message translates to:
  /// **'Difference'**
  String get blendDifference;

  /// No description provided for @blendExclusion.
  ///
  /// In en, this message translates to:
  /// **'Exclusion'**
  String get blendExclusion;

  /// No description provided for @blendHue.
  ///
  /// In en, this message translates to:
  /// **'Hue'**
  String get blendHue;

  /// No description provided for @blendSaturation.
  ///
  /// In en, this message translates to:
  /// **'Saturation'**
  String get blendSaturation;

  /// No description provided for @blendColor.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get blendColor;

  /// No description provided for @blendLuminosity.
  ///
  /// In en, this message translates to:
  /// **'Luminosity'**
  String get blendLuminosity;

  /// No description provided for @colorTitle.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get colorTitle;

  /// No description provided for @recentColors.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get recentColors;

  /// No description provided for @palette.
  ///
  /// In en, this message translates to:
  /// **'Palette'**
  String get palette;

  /// No description provided for @addLayer.
  ///
  /// In en, this message translates to:
  /// **'Add layer'**
  String get addLayer;

  /// No description provided for @layerOpacity.
  ///
  /// In en, this message translates to:
  /// **'Opacity \"{name}\": {percent}%'**
  String layerOpacity(String name, int percent);

  /// No description provided for @blend.
  ///
  /// In en, this message translates to:
  /// **'Blend'**
  String get blend;

  /// No description provided for @hideFromTimelapse.
  ///
  /// In en, this message translates to:
  /// **'Hide from time-lapse'**
  String get hideFromTimelapse;

  /// No description provided for @hideFromTimelapseHint.
  ///
  /// In en, this message translates to:
  /// **'Still visible while drawing, but left out of the video (e.g. a sketch layer)'**
  String get hideFromTimelapseHint;

  /// No description provided for @mergeDown.
  ///
  /// In en, this message translates to:
  /// **'Merge down'**
  String get mergeDown;

  /// No description provided for @clearLayer.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearLayer;

  /// No description provided for @deleteLayer.
  ///
  /// In en, this message translates to:
  /// **'Delete layer'**
  String get deleteLayer;

  /// No description provided for @eyedropperHint.
  ///
  /// In en, this message translates to:
  /// **'Eyedropper (or hold one finger on the canvas)'**
  String get eyedropperHint;

  /// No description provided for @undoHint.
  ///
  /// In en, this message translates to:
  /// **'Undo (two-finger tap)'**
  String get undoHint;

  /// No description provided for @redoHint.
  ///
  /// In en, this message translates to:
  /// **'Redo (three-finger tap)'**
  String get redoHint;

  /// No description provided for @historyMenu.
  ///
  /// In en, this message translates to:
  /// **'History (rewind, restore, branch)'**
  String get historyMenu;

  /// No description provided for @historyTitle.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get historyTitle;

  /// No description provided for @historySteps.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 step} other{{count} steps}}'**
  String historySteps(int count);

  /// No description provided for @historySince.
  ///
  /// In en, this message translates to:
  /// **'since {date}'**
  String historySince(String date);

  /// No description provided for @historyStepOf.
  ///
  /// In en, this message translates to:
  /// **'Step {step} / {total}'**
  String historyStepOf(int step, int total);

  /// No description provided for @histStart.
  ///
  /// In en, this message translates to:
  /// **'Blank canvas'**
  String get histStart;

  /// No description provided for @histStroke.
  ///
  /// In en, this message translates to:
  /// **'Stroke · {brush}'**
  String histStroke(String brush);

  /// No description provided for @histErase.
  ///
  /// In en, this message translates to:
  /// **'Eraser · {brush}'**
  String histErase(String brush);

  /// No description provided for @histSelect.
  ///
  /// In en, this message translates to:
  /// **'Select layer'**
  String get histSelect;

  /// No description provided for @histDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate layer'**
  String get histDuplicate;

  /// No description provided for @histClear.
  ///
  /// In en, this message translates to:
  /// **'Clear layer'**
  String get histClear;

  /// No description provided for @histMove.
  ///
  /// In en, this message translates to:
  /// **'Reorder layers'**
  String get histMove;

  /// No description provided for @histVisibility.
  ///
  /// In en, this message translates to:
  /// **'Show / hide layer'**
  String get histVisibility;

  /// No description provided for @histOpacityStart.
  ///
  /// In en, this message translates to:
  /// **'Start opacity change'**
  String get histOpacityStart;

  /// No description provided for @histOpacity.
  ///
  /// In en, this message translates to:
  /// **'Layer opacity'**
  String get histOpacity;

  /// No description provided for @histBlend.
  ///
  /// In en, this message translates to:
  /// **'Blend mode'**
  String get histBlend;

  /// No description provided for @histAddImage.
  ///
  /// In en, this message translates to:
  /// **'Image \"{name}\"'**
  String histAddImage(String name);

  /// No description provided for @histLoad.
  ///
  /// In en, this message translates to:
  /// **'Opened file'**
  String get histLoad;

  /// No description provided for @histRestore.
  ///
  /// In en, this message translates to:
  /// **'Restored from history'**
  String get histRestore;

  /// No description provided for @historyRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore to here'**
  String get historyRestore;

  /// No description provided for @historyBranch.
  ///
  /// In en, this message translates to:
  /// **'New artwork from here'**
  String get historyBranch;

  /// No description provided for @historyRecoverLayer.
  ///
  /// In en, this message translates to:
  /// **'Recover a layer'**
  String get historyRecoverLayer;

  /// No description provided for @historyRestored.
  ///
  /// In en, this message translates to:
  /// **'Restored. Undo brings the newer version back.'**
  String get historyRestored;

  /// No description provided for @historyBranched.
  ///
  /// In en, this message translates to:
  /// **'Created \"{name}\" in the gallery'**
  String historyBranched(String name);

  /// No description provided for @branchName.
  ///
  /// In en, this message translates to:
  /// **'{name} (branch)'**
  String branchName(String name);

  /// No description provided for @restoredLayerName.
  ///
  /// In en, this message translates to:
  /// **'{name} (recovered)'**
  String restoredLayerName(String name);

  /// No description provided for @layerRecovered.
  ///
  /// In en, this message translates to:
  /// **'Recovered layer \"{name}\"'**
  String layerRecovered(String name);

  /// No description provided for @historySizeChanged.
  ///
  /// In en, this message translates to:
  /// **'The canvas had a different size then; use \"New artwork from here\".'**
  String get historySizeChanged;

  /// No description provided for @historyRebuilding.
  ///
  /// In en, this message translates to:
  /// **'Rebuilding… {done}/{total}'**
  String historyRebuilding(int done, int total);

  /// No description provided for @historyNow.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get historyNow;

  /// No description provided for @historyPickLayer.
  ///
  /// In en, this message translates to:
  /// **'Pick a layer from that moment'**
  String get historyPickLayer;

  /// No description provided for @historyEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing in the history yet.'**
  String get historyEmpty;

  /// No description provided for @historyTimeUnknown.
  ///
  /// In en, this message translates to:
  /// **'time unknown'**
  String get historyTimeUnknown;

  /// No description provided for @historyBranchFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the artwork: {error}'**
  String historyBranchFailed(String error);

  /// No description provided for @tlLength.
  ///
  /// In en, this message translates to:
  /// **'Length'**
  String get tlLength;

  /// No description provided for @tlFormat.
  ///
  /// In en, this message translates to:
  /// **'Frame'**
  String get tlFormat;

  /// No description provided for @fmtOriginal.
  ///
  /// In en, this message translates to:
  /// **'Canvas'**
  String get fmtOriginal;

  /// No description provided for @fmtPortrait.
  ///
  /// In en, this message translates to:
  /// **'9:16'**
  String get fmtPortrait;

  /// No description provided for @fmtSquare.
  ///
  /// In en, this message translates to:
  /// **'1:1'**
  String get fmtSquare;

  /// No description provided for @fmtPortraitHint.
  ///
  /// In en, this message translates to:
  /// **'Portrait for TikTok, Reels and Shorts'**
  String get fmtPortraitHint;

  /// No description provided for @followCam.
  ///
  /// In en, this message translates to:
  /// **'Follow-cam'**
  String get followCam;

  /// No description provided for @followCamHint.
  ///
  /// In en, this message translates to:
  /// **'Zooms in where you draw and pulls back to the whole picture at the end.'**
  String get followCamHint;

  /// No description provided for @trimAndSpeed.
  ///
  /// In en, this message translates to:
  /// **'Trim & speed'**
  String get trimAndSpeed;

  /// No description provided for @trimHint.
  ///
  /// In en, this message translates to:
  /// **'Drag the two handles to cut the start and end. Tap the bar to place the marker and pick a segment.'**
  String get trimHint;

  /// No description provided for @segmentInfo.
  ///
  /// In en, this message translates to:
  /// **'Segment {n} of {count}'**
  String segmentInfo(int n, int count);

  /// No description provided for @splitHere.
  ///
  /// In en, this message translates to:
  /// **'Split at marker'**
  String get splitHere;

  /// No description provided for @mergeNext.
  ///
  /// In en, this message translates to:
  /// **'Join with next'**
  String get mergeNext;

  /// No description provided for @resetEdit.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get resetEdit;

  /// No description provided for @watermarkSection.
  ///
  /// In en, this message translates to:
  /// **'Watermark & signature'**
  String get watermarkSection;

  /// No description provided for @watermarkTextLabel.
  ///
  /// In en, this message translates to:
  /// **'Text, e.g. @yourname'**
  String get watermarkTextLabel;

  /// No description provided for @signatureLayer.
  ///
  /// In en, this message translates to:
  /// **'Signature from a layer'**
  String get signatureLayer;

  /// No description provided for @signatureNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get signatureNone;

  /// No description provided for @signatureHint.
  ///
  /// In en, this message translates to:
  /// **'Tip: sign on its own layer and hide it from the time-lapse, so it is stamped on the video but not drawn in it.'**
  String get signatureHint;

  /// No description provided for @signatureEmpty.
  ///
  /// In en, this message translates to:
  /// **'That layer is empty'**
  String get signatureEmpty;

  /// No description provided for @watermarkCorner.
  ///
  /// In en, this message translates to:
  /// **'Corner'**
  String get watermarkCorner;

  /// No description provided for @watermarkOpacity.
  ///
  /// In en, this message translates to:
  /// **'Opacity {percent}%'**
  String watermarkOpacity(int percent);

  /// No description provided for @videoLength.
  ///
  /// In en, this message translates to:
  /// **'Video {length}'**
  String videoLength(String length);

  /// No description provided for @assistMenu.
  ///
  /// In en, this message translates to:
  /// **'Assistant (AI)'**
  String get assistMenu;

  /// No description provided for @assistTitle.
  ///
  /// In en, this message translates to:
  /// **'Assistant'**
  String get assistTitle;

  /// No description provided for @assistIntro.
  ///
  /// In en, this message translates to:
  /// **'Smart helpers for flatting, cleaning lines and choosing colours. They run entirely on this device: your artwork is never uploaded.'**
  String get assistIntro;

  /// No description provided for @assistEnable.
  ///
  /// In en, this message translates to:
  /// **'Turn on the assistant'**
  String get assistEnable;

  /// No description provided for @assistOn.
  ///
  /// In en, this message translates to:
  /// **'Assistant on'**
  String get assistOn;

  /// No description provided for @assistFlatsTitle.
  ///
  /// In en, this message translates to:
  /// **'Auto flat colours'**
  String get assistFlatsTitle;

  /// No description provided for @assistFlatsHint.
  ///
  /// In en, this message translates to:
  /// **'Uses the selected layer as line art and puts a flat colour in every closed area, on a new layer underneath. Pick each area later with the fill tool or the eyedropper to recolour.'**
  String get assistFlatsHint;

  /// No description provided for @assistGap.
  ///
  /// In en, this message translates to:
  /// **'Close gaps up to {px} px'**
  String assistGap(int px);

  /// No description provided for @assistFillBackground.
  ///
  /// In en, this message translates to:
  /// **'Colour the background too'**
  String get assistFillBackground;

  /// No description provided for @assistUsePalette.
  ///
  /// In en, this message translates to:
  /// **'Use the suggested palette'**
  String get assistUsePalette;

  /// No description provided for @assistMakeFlats.
  ///
  /// In en, this message translates to:
  /// **'Make flats'**
  String get assistMakeFlats;

  /// No description provided for @assistFlatsDone.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 area coloured} other{{count} areas coloured}} on \"{name}\"'**
  String assistFlatsDone(int count, String name);

  /// No description provided for @assistFlatsNone.
  ///
  /// In en, this message translates to:
  /// **'No closed areas found on this layer. Try closing bigger gaps.'**
  String get assistFlatsNone;

  /// No description provided for @assistFlatsLayer.
  ///
  /// In en, this message translates to:
  /// **'Flats'**
  String get assistFlatsLayer;

  /// No description provided for @assistCleanTitle.
  ///
  /// In en, this message translates to:
  /// **'Clean up lines'**
  String get assistCleanTitle;

  /// No description provided for @assistCleanHint.
  ///
  /// In en, this message translates to:
  /// **'Removes stray dots and faint smudges from the selected layer. The lines themselves are not redrawn. Undo brings everything back.'**
  String get assistCleanHint;

  /// No description provided for @assistSpeck.
  ///
  /// In en, this message translates to:
  /// **'Dots smaller than {px} px'**
  String assistSpeck(int px);

  /// No description provided for @assistFaint.
  ///
  /// In en, this message translates to:
  /// **'Remove faint smudges'**
  String get assistFaint;

  /// No description provided for @assistClean.
  ///
  /// In en, this message translates to:
  /// **'Clean selected layer'**
  String get assistClean;

  /// No description provided for @assistCleanDone.
  ///
  /// In en, this message translates to:
  /// **'Removed {count, plural, =1{1 dot} other{{count} dots}} ({pixels} px)'**
  String assistCleanDone(int count, int pixels);

  /// No description provided for @assistCleanNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing to clean on this layer'**
  String get assistCleanNothing;

  /// No description provided for @assistPaletteTitle.
  ///
  /// In en, this message translates to:
  /// **'Palette ideas'**
  String get assistPaletteTitle;

  /// No description provided for @assistPaletteHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a colour to paint with it.'**
  String get assistPaletteHint;

  /// No description provided for @assistFromPicture.
  ///
  /// In en, this message translates to:
  /// **'From your picture'**
  String get assistFromPicture;

  /// No description provided for @assistComplementary.
  ///
  /// In en, this message translates to:
  /// **'Complementary'**
  String get assistComplementary;

  /// No description provided for @assistAnalogous.
  ///
  /// In en, this message translates to:
  /// **'Analogous'**
  String get assistAnalogous;

  /// No description provided for @assistTriadic.
  ///
  /// In en, this message translates to:
  /// **'Triadic'**
  String get assistTriadic;

  /// No description provided for @assistSplit.
  ///
  /// In en, this message translates to:
  /// **'Split complementary'**
  String get assistSplit;

  /// No description provided for @assistShades.
  ///
  /// In en, this message translates to:
  /// **'Light to dark'**
  String get assistShades;

  /// No description provided for @assistColorPicked.
  ///
  /// In en, this message translates to:
  /// **'Colour selected'**
  String get assistColorPicked;

  /// No description provided for @assistWorking.
  ///
  /// In en, this message translates to:
  /// **'Working…'**
  String get assistWorking;

  /// No description provided for @assistFailed.
  ///
  /// In en, this message translates to:
  /// **'The assistant couldn\'t finish: {error}'**
  String assistFailed(String error);

  /// No description provided for @histAssistFlats.
  ///
  /// In en, this message translates to:
  /// **'Assistant: {name}'**
  String histAssistFlats(String name);

  /// No description provided for @histAssistClean.
  ///
  /// In en, this message translates to:
  /// **'Assistant: clean up'**
  String get histAssistClean;

  /// No description provided for @finishToPen.
  ///
  /// In en, this message translates to:
  /// **'Finish line to the pencil'**
  String get finishToPen;

  /// No description provided for @finishToPenOff.
  ///
  /// In en, this message translates to:
  /// **'Off: the line ends where it is, like Procreate'**
  String get finishToPenOff;

  /// No description provided for @finishToPenOn.
  ///
  /// In en, this message translates to:
  /// **'On: on lift the line runs on to the lift point'**
  String get finishToPenOn;

  /// No description provided for @finishToPenHint.
  ///
  /// In en, this message translates to:
  /// **'With StreamLine the line trails the pencil. Off, lifting stops the line where you see it, so the end is easy to place. On, it catches up to the lift point, which can flick.'**
  String get finishToPenHint;

  /// No description provided for @aiButton.
  ///
  /// In en, this message translates to:
  /// **'AI character'**
  String get aiButton;

  /// No description provided for @aiTitle.
  ///
  /// In en, this message translates to:
  /// **'AI character rig'**
  String get aiTitle;

  /// No description provided for @aiIntro.
  ///
  /// In en, this message translates to:
  /// **'Pick a picture of a character. The AI draws it as cut-out parts (hidden areas filled in) in your chosen view, already placed on a skeleton, ready to animate.'**
  String get aiIntro;

  /// No description provided for @aiSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in with Apple to use AI characters. Your credits stay with your Apple ID.'**
  String get aiSignIn;

  /// No description provided for @aiOnlyIos.
  ///
  /// In en, this message translates to:
  /// **'AI characters are available in the iPad app.'**
  String get aiOnlyIos;

  /// No description provided for @aiCredits.
  ///
  /// In en, this message translates to:
  /// **'{count} credits'**
  String aiCredits(int count);

  /// No description provided for @aiBuy.
  ///
  /// In en, this message translates to:
  /// **'Buy credits'**
  String get aiBuy;

  /// No description provided for @aiBuyTitle.
  ///
  /// In en, this message translates to:
  /// **'Buy credits'**
  String get aiBuyTitle;

  /// No description provided for @aiProductCredits.
  ///
  /// In en, this message translates to:
  /// **'{count} AI characters'**
  String aiProductCredits(int count);

  /// No description provided for @aiNoProducts.
  ///
  /// In en, this message translates to:
  /// **'No credit packs are available right now.'**
  String get aiNoProducts;

  /// No description provided for @aiBought.
  ///
  /// In en, this message translates to:
  /// **'{count} credits added'**
  String aiBought(int count);

  /// No description provided for @aiPurchaseFailed.
  ///
  /// In en, this message translates to:
  /// **'Purchase failed: {error}'**
  String aiPurchaseFailed(String error);

  /// No description provided for @aiPickImage.
  ///
  /// In en, this message translates to:
  /// **'Pick a character picture'**
  String get aiPickImage;

  /// No description provided for @aiChangeImage.
  ///
  /// In en, this message translates to:
  /// **'Change picture'**
  String get aiChangeImage;

  /// No description provided for @aiViews.
  ///
  /// In en, this message translates to:
  /// **'Views'**
  String get aiViews;

  /// No description provided for @aiViewSide.
  ///
  /// In en, this message translates to:
  /// **'Side (facing right)'**
  String get aiViewSide;

  /// No description provided for @aiViewFront.
  ///
  /// In en, this message translates to:
  /// **'Front'**
  String get aiViewFront;

  /// No description provided for @aiGenerate.
  ///
  /// In en, this message translates to:
  /// **'Generate · {cost} credit'**
  String aiGenerate(int cost);

  /// No description provided for @aiNeedCredits.
  ///
  /// In en, this message translates to:
  /// **'Not enough credits'**
  String get aiNeedCredits;

  /// No description provided for @aiWorking.
  ///
  /// In en, this message translates to:
  /// **'Drawing the parts… about 2 minutes. You can leave this screen; the result will be in the list.'**
  String get aiWorking;

  /// No description provided for @aiFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed: {reason}. Your credit was given back.'**
  String aiFailed(String reason);

  /// No description provided for @aiModeration.
  ///
  /// In en, this message translates to:
  /// **'this picture is not allowed'**
  String get aiModeration;

  /// No description provided for @aiRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get aiRecent;

  /// No description provided for @aiNoJobs.
  ///
  /// In en, this message translates to:
  /// **'Nothing yet'**
  String get aiNoJobs;

  /// No description provided for @aiOpen.
  ///
  /// In en, this message translates to:
  /// **'Open as artwork'**
  String get aiOpen;

  /// No description provided for @aiShareOra.
  ///
  /// In en, this message translates to:
  /// **'Share .ora'**
  String get aiShareOra;

  /// No description provided for @aiExpired.
  ///
  /// In en, this message translates to:
  /// **'This result has expired'**
  String get aiExpired;

  /// No description provided for @aiSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get aiSignOut;

  /// No description provided for @aiDeleteAccount.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get aiDeleteAccount;

  /// No description provided for @aiDeleteAccountBody.
  ///
  /// In en, this message translates to:
  /// **'Deletes your AI account, its credits and results. This cannot be undone.'**
  String get aiDeleteAccountBody;

  /// No description provided for @aiError.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong: {error}'**
  String aiError(String error);

  /// No description provided for @aiStatusQueued.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get aiStatusQueued;

  /// No description provided for @aiStatusRunning.
  ///
  /// In en, this message translates to:
  /// **'Drawing'**
  String get aiStatusRunning;

  /// No description provided for @aiStatusDone.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get aiStatusDone;

  /// No description provided for @aiStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get aiStatusFailed;

  /// No description provided for @toolMoveHint.
  ///
  /// In en, this message translates to:
  /// **'Move layer (V): drag to move the art on the active layer'**
  String get toolMoveHint;

  /// No description provided for @layerHiddenMove.
  ///
  /// In en, this message translates to:
  /// **'The layer is hidden: show it to move it'**
  String get layerHiddenMove;

  /// No description provided for @histTranslate.
  ///
  /// In en, this message translates to:
  /// **'Move layer content'**
  String get histTranslate;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'vi'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'vi':
      return AppLocalizationsVi();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
