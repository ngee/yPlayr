import AppKit
// Usage: swift dmg-background.swift out.png  -> 792x528 neutral background with an arrow and a hint
let w = 792, h = 528
let img = NSImage(size: NSSize(width: w, height: h))
img.lockFocus()
NSColor.white.setFill()
NSRect(x: 0, y: 0, width: w, height: h).fill()
let grey = NSColor(calibratedWhite: 0.55, alpha: 1)
grey.setStroke(); grey.setFill()
let y: CGFloat = 277   // icon row, measured from the bottom
let p = NSBezierPath(); p.lineWidth = 6; p.lineCapStyle = .round
p.move(to: NSPoint(x: 323, y: y)); p.line(to: NSPoint(x: 443, y: y)); p.stroke()
let a = NSBezierPath()
a.move(to: NSPoint(x: 432, y: y + 25)); a.line(to: NSPoint(x: 470, y: y)); a.line(to: NSPoint(x: 432, y: y - 25)); a.close(); a.fill()
let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 17, weight: .medium), .foregroundColor: grey]
let t = "Drag yPlayr onto Applications" as NSString
let sz = t.size(withAttributes: attrs)
t.draw(at: NSPoint(x: (CGFloat(w) - sz.width) / 2, y: 396), withAttributes: attrs)
img.unlockFocus()
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
