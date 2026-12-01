import AppKit
// Usage: swift dmg-background.swift out.png  -> 660x440 neutral background with an arrow and a hint
let w = 660, h = 440
let img = NSImage(size: NSSize(width: w, height: h))
img.lockFocus()
NSColor.white.setFill()
NSRect(x: 0, y: 0, width: w, height: h).fill()
let grey = NSColor(calibratedWhite: 0.55, alpha: 1)
grey.setStroke(); grey.setFill()
let y: CGFloat = 231   // icon row, measured from the bottom
let p = NSBezierPath(); p.lineWidth = 6; p.lineCapStyle = .round
p.move(to: NSPoint(x: 265, y: y)); p.line(to: NSPoint(x: 385, y: y)); p.stroke()
let a = NSBezierPath()
a.move(to: NSPoint(x: 374, y: y + 25)); a.line(to: NSPoint(x: 412, y: y)); a.line(to: NSPoint(x: 374, y: y - 25)); a.close(); a.fill()
let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 17, weight: .medium), .foregroundColor: grey]
let t = "Drag yPlayr onto Applications" as NSString
let sz = t.size(withAttributes: attrs)
t.draw(at: NSPoint(x: (CGFloat(w) - sz.width) / 2, y: 330), withAttributes: attrs)
img.unlockFocus()
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
