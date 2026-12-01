import AppKit
// Usage: swift dmg-background.swift out.png  -> 600x400 background with an arrow and a hint
let w = 600, h = 400
let img = NSImage(size: NSSize(width: w, height: h))
img.lockFocus()
NSColor(calibratedRed: 1.0, green: 0.94, blue: 0.96, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: w, height: h).fill()
let pink = NSColor(calibratedRed: 0.86, green: 0.25, blue: 0.5, alpha: 1)
pink.setStroke(); pink.setFill()
let p = NSBezierPath(); p.lineWidth = 6; p.lineCapStyle = .round
p.move(to: NSPoint(x: 240, y: 190)); p.line(to: NSPoint(x: 350, y: 190)); p.stroke()
let a = NSBezierPath()
a.move(to: NSPoint(x: 340, y: 215)); a.line(to: NSPoint(x: 375, y: 190)); a.line(to: NSPoint(x: 340, y: 165)); a.close(); a.fill()
let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 16, weight: .medium), .foregroundColor: pink]
let t = "Drag yPlayr onto Applications" as NSString
let sz = t.size(withAttributes: attrs)
t.draw(at: NSPoint(x: (CGFloat(w) - sz.width) / 2, y: 300), withAttributes: attrs)
img.unlockFocus()
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
