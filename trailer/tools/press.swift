// press <x> <y>: accessibility press in the IINA window at window-relative points. Never moves the mouse.
import AppKit
import ApplicationServices
let a = CommandLine.arguments.dropFirst().compactMap(Double.init)
let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.colliderli.iina")[0].processIdentifier
let app = AXUIElementCreateApplication(pid)
func get(_ e: AXUIElement, _ k: String) -> AnyObject? { var v: AnyObject?; AXUIElementCopyAttributeValue(e, k as CFString, &v); return v }
func frame(_ e: AXUIElement) -> CGRect {
  var p = CGPoint.zero, s = CGSize.zero
  if let v = get(e, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
  if let v = get(e, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &s) }
  return CGRect(origin: p, size: s)
}
let win = (get(app, kAXWindowsAttribute) as! [AXUIElement]).max { frame($0).width < frame($1).width }!
let pt = CGPoint(x: frame(win).minX + a[0], y: frame(win).minY + a[1])
// Deepest pressable element under the point.
var best: AXUIElement?
func walk(_ e: AXUIElement) {
  for c in (get(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] {
    if frame(c).insetBy(dx: -2, dy: -6).contains(pt) {
      var names: CFArray?; AXUIElementCopyActionNames(c, &names)
      if (names as? [String] ?? []).contains(kAXPressAction) { best = c }
    }
    walk(c)
  }
}
walk(win)
guard let b = best else { print("nothing there"); exit(1) }
let t = Date().timeIntervalSince1970
let r = AXUIElementPerformAction(b, kAXPressAction as CFString)
print("PRESS \(t) result \(r.rawValue) \(get(b, kAXRoleAttribute) ?? "" as AnyObject) \(frame(b).offsetBy(dx: -frame(win).minX, dy: -frame(win).minY))")
