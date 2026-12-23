import CoreGraphics
import Foundation
// winfo <owner-substring> [window-title-substring]
// Prints "<id>\t<x>,<y>,<w>,<h>\t<title>" for each matching on-screen window (macOS).
// Uses CoreGraphics window bounds; System Events bounds can be wrong on scaled displays.
let args = CommandLine.arguments
guard args.count > 1 else {
  FileHandle.standardError.write("usage: winfo <owner-substring> [window-title-substring]\n".data(using: .utf8)!)
  exit(2)
}
let owner = args[1]
let title = args.count > 2 ? args[2] : ""
guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
  exit(1)
}
for w in list {
  let o = w[kCGWindowOwnerName as String] as? String ?? ""
  let layer = w[kCGWindowLayer as String] as? Int ?? 0
  let name = w[kCGWindowName as String] as? String ?? ""
  guard o.contains(owner), layer == 0, title.isEmpty || name.contains(title) else { continue }
  guard let b = w[kCGWindowBounds as String] as? [String: CGFloat],
        let x = b["X"], let y = b["Y"], let width = b["Width"], let height = b["Height"],
        let id = w[kCGWindowNumber as String] as? Int,
        width > 200, height > 200 else { continue }
  print("\(id)\t\(Int(x)),\(Int(y)),\(Int(width)),\(Int(height))\t\(name)")
}
