import AVFoundation
import Accelerate
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var native: BrushloomNative?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BrushloomNative") {
      native = BrushloomNative(messenger: registrar.messenger())
    }
  }
}

/// Platform channel "brushloom/native":
/// * videoStart / videoFrame / videoFinish / videoCancel: H.264 MP4 via AVAssetWriter.
///   Frames are timestamped by index, so encoding runs as fast as the device can.
/// * pasteImage: PNG bytes of the image on the clipboard, or nil.
final class BrushloomNative {
  private let channel: FlutterMethodChannel
  private let queue = DispatchQueue(label: "brushloom.video")
  private var encoder: VideoEncoder?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "brushloom/native", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "videoStart":
      guard let w = args["width"] as? Int, let h = args["height"] as? Int, let fps = args["fps"] as? Int else {
        result(FlutterError(code: "args", message: "width/height/fps required", details: nil))
        return
      }
      queue.async {
        self.encoder?.cancel()
        do {
          self.encoder = try VideoEncoder(width: w, height: h, fps: fps)
          DispatchQueue.main.async { result(nil) }
        } catch {
          self.encoder = nil
          DispatchQueue.main.async {
            result(FlutterError(code: "start", message: error.localizedDescription, details: nil))
          }
        }
      }
    case "videoFrame":
      guard let data = args["rgba"] as? FlutterStandardTypedData else {
        result(FlutterError(code: "args", message: "rgba required", details: nil))
        return
      }
      queue.async {
        do {
          try self.encoder?.append(rgba: data.data)
          DispatchQueue.main.async { result(nil) }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "frame", message: error.localizedDescription, details: nil))
          }
        }
      }
    case "videoFinish":
      queue.async {
        guard let enc = self.encoder else {
          DispatchQueue.main.async { result(FlutterError(code: "state", message: "not started", details: nil)) }
          return
        }
        self.encoder = nil
        enc.finish { url, error in
          DispatchQueue.main.async {
            if let url = url {
              result(url.path)
            } else {
              result(FlutterError(code: "finish", message: error?.localizedDescription ?? "failed", details: nil))
            }
          }
        }
      }
    case "videoCancel":
      queue.async {
        self.encoder?.cancel()
        self.encoder = nil
      }
      result(nil)
    case "pasteImage":
      let pb = UIPasteboard.general
      if let png = pb.data(forPasteboardType: "public.png") {
        result(FlutterStandardTypedData(bytes: png))
      } else if let image = pb.image, let png = image.pngData() {
        result(FlutterStandardTypedData(bytes: png))
      } else {
        result(nil)
      }
    case "hasPasteImage":
      result(UIPasteboard.general.hasImages)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

enum VideoEncoderError: LocalizedError {
  case setup(String)
  case frame(String)
  var errorDescription: String? {
    switch self {
    case .setup(let m), .frame(let m): return m
    }
  }
}

final class VideoEncoder {
  private let writer: AVAssetWriter
  private let input: AVAssetWriterInput
  private let adaptor: AVAssetWriterInputPixelBufferAdaptor
  private let width: Int
  private let height: Int
  private let fps: Int32
  private var frameIndex: Int64 = 0
  let url: URL

  init(width: Int, height: Int, fps: Int) throws {
    self.width = width
    self.height = height
    self.fps = Int32(fps)
    url = FileManager.default.temporaryDirectory
      .appendingPathComponent("brushloom_timelapse_\(Int(Date().timeIntervalSince1970)).mp4")
    try? FileManager.default.removeItem(at: url)
    writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let bitrate = max(2_000_000, width * height * 6)
    input = AVAssetWriterInput(mediaType: .video, outputSettings: [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: width,
      AVVideoHeightKey: height,
      AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: bitrate,
        AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
        AVVideoMaxKeyFrameIntervalKey: fps * 2,
      ],
    ])
    input.expectsMediaDataInRealTime = false
    adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey as String: width,
      kCVPixelBufferHeightKey as String: height,
    ])
    guard writer.canAdd(input) else { throw VideoEncoderError.setup("Không thêm được luồng video") }
    writer.add(input)
    guard writer.startWriting() else {
      throw VideoEncoderError.setup(writer.error?.localizedDescription ?? "Không bắt đầu ghi được")
    }
    writer.startSession(atSourceTime: .zero)
  }

  func append(rgba: Data) throws {
    guard rgba.count >= width * height * 4 else { throw VideoEncoderError.frame("Khung hình sai kích thước") }
    while !input.isReadyForMoreMediaData {
      if writer.status == .failed { break }
      usleep(2000)
    }
    if writer.status == .failed {
      throw VideoEncoderError.frame(writer.error?.localizedDescription ?? "Ghi video lỗi")
    }
    guard let pool = adaptor.pixelBufferPool else { throw VideoEncoderError.frame("Không có pixel buffer pool") }
    var pb: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
    guard let buffer = pb else { throw VideoEncoderError.frame("Không tạo được pixel buffer") }

    CVPixelBufferLockBaseAddress(buffer, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
    let dstRowBytes = CVPixelBufferGetBytesPerRow(buffer)
    guard let dstBase = CVPixelBufferGetBaseAddress(buffer) else { throw VideoEncoderError.frame("Buffer rỗng") }
    rgba.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
      var src = vImage_Buffer(
        data: UnsafeMutableRawPointer(mutating: raw.baseAddress!),
        height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: width * 4)
      var dst = vImage_Buffer(
        data: dstBase, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: dstRowBytes)
      let map: [UInt8] = [2, 1, 0, 3]  // RGBA -> BGRA
      vImagePermuteChannels_ARGB8888(&src, &dst, map, vImage_Flags(kvImageNoFlags))
    }
    let time = CMTime(value: frameIndex, timescale: fps)
    if !adaptor.append(buffer, withPresentationTime: time) {
      throw VideoEncoderError.frame(writer.error?.localizedDescription ?? "Không ghi được khung hình")
    }
    frameIndex += 1
  }

  func finish(_ done: @escaping (URL?, Error?) -> Void) {
    input.markAsFinished()
    writer.endSession(atSourceTime: CMTime(value: max(frameIndex, 1), timescale: fps))
    writer.finishWriting { [writer, url] in
      if writer.status == .completed {
        done(url, nil)
      } else {
        done(nil, writer.error ?? VideoEncoderError.frame("Không hoàn tất được video"))
      }
    }
  }

  func cancel() {
    writer.cancelWriting()
    try? FileManager.default.removeItem(at: url)
  }
}
