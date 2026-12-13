// rec <windowID> <seconds> <out.mov>: records one window at 60 fps, 2x, without the cursor.
import ScreenCaptureKit
import AVFoundation
import AppKit

final class Rec: NSObject, SCStreamOutput, SCStreamDelegate {
  let input: AVAssetWriterInput, writer: AVAssetWriter
  var started = false, n = 0
  init(url: URL, w: Int, h: Int) throws {
    writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    input = AVAssetWriterInput(mediaType: .video, outputSettings: [
      AVVideoCodecKey: AVVideoCodecType.proRes422HQ, AVVideoWidthKey: w, AVVideoHeightKey: h])
    input.expectsMediaDataInRealTime = true
    writer.add(input)
  }
  func stream(_ s: SCStream, didOutputSampleBuffer b: CMSampleBuffer, of t: SCStreamOutputType) {
    guard t == .screen, CMSampleBufferGetImageBuffer(b) != nil,
      let a = CMSampleBufferGetSampleAttachmentsArray(b, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
      let raw = a.first?[.status] as? Int, raw == SCFrameStatus.complete.rawValue else { return }
    if !started {
      started = true
      writer.startWriting(); writer.startSession(atSourceTime: b.presentationTimeStamp)
      print("START \(Date().timeIntervalSince1970)"); fflush(stdout)
    }
    if input.isReadyForMoreMediaData, input.append(b) { n += 1 }
  }
  func stream(_ s: SCStream, didStopWithError e: Error) { print("stopped: \(e)") }
}

_ = NSApplication.shared  // ScreenCaptureKit needs a window server connection
let a = CommandLine.arguments
let id = CGWindowID(a[1])!, secs = Double(a[2])!, url = URL(fileURLWithPath: a[3])
try? FileManager.default.removeItem(at: url)
let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
guard let win = content.windows.first(where: { $0.windowID == id }) else { print("no window"); exit(1) }
let c = SCStreamConfiguration()
c.width = Int(win.frame.width * 2); c.height = Int(win.frame.height * 2)
c.minimumFrameInterval = CMTime(value: 1, timescale: 60)
c.showsCursor = false; c.ignoreShadowsSingleWindow = true; c.queueDepth = 8
c.captureResolution = .best; c.pixelFormat = kCVPixelFormatType_32BGRA; c.colorSpaceName = CGColorSpace.sRGB
let rec = try Rec(url: url, w: c.width, h: c.height)
// Capture the display with every app except IINA left out: capturing "the IINA window" or "the
// IINA app" makes macOS draw its sharing badge over the traffic lights.
guard let disp = content.displays.first(where: { $0.frame.intersects(win.frame) }), let app = win.owningApplication
else { print("no display"); exit(1) }
let others = content.applications.filter { $0.processID != app.processID }
c.sourceRect = win.frame.offsetBy(dx: -disp.frame.minX, dy: -disp.frame.minY)
let stream = SCStream(filter: SCContentFilter(display: disp, excludingApplications: others, exceptingWindows: []), configuration: c, delegate: rec)
try stream.addStreamOutput(rec, type: .screen, sampleHandlerQueue: DispatchQueue(label: "rec"))
try await stream.startCapture()
try await Task.sleep(for: .seconds(secs))
try await stream.stopCapture()
rec.input.markAsFinished(); await rec.writer.finishWriting()
print("frames \(rec.n) size \(c.width)x\(c.height) status \(rec.writer.status.rawValue)")
