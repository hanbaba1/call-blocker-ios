import AppKit

let size = NSSize(width: 1024, height: 1024)
let image = NSImage(size: size)
image.lockFocus()

let gradient = NSGradient(colors: [
    NSColor(red: 0.07, green: 0.33, blue: 0.63, alpha: 1),
    NSColor(red: 0.05, green: 0.55, blue: 0.35, alpha: 1),
])!
gradient.draw(in: NSRect(origin: .zero, size: size), angle: -45)

// Shield (AppKit origin is bottom-left)
let shield = NSBezierPath()
shield.move(to: NSPoint(x: 512, y: 874))
shield.line(to: NSPoint(x: 812, y: 764))
shield.line(to: NSPoint(x: 812, y: 504))
shield.curve(to: NSPoint(x: 512, y: 144),
             controlPoint1: NSPoint(x: 812, y: 320),
             controlPoint2: NSPoint(x: 700, y: 210))
shield.curve(to: NSPoint(x: 212, y: 504),
             controlPoint1: NSPoint(x: 324, y: 210),
             controlPoint2: NSPoint(x: 212, y: 320))
shield.line(to: NSPoint(x: 212, y: 764))
shield.close()
NSColor.white.setFill()
shield.fill()

let inner = NSBezierPath()
inner.move(to: NSPoint(x: 512, y: 809))
inner.line(to: NSPoint(x: 747, y: 719))
inner.line(to: NSPoint(x: 747, y: 509))
inner.curve(to: NSPoint(x: 512, y: 219),
            controlPoint1: NSPoint(x: 747, y: 350),
            controlPoint2: NSPoint(x: 660, y: 260))
inner.curve(to: NSPoint(x: 277, y: 509),
            controlPoint1: NSPoint(x: 364, y: 260),
            controlPoint2: NSPoint(x: 277, y: 350))
inner.line(to: NSPoint(x: 277, y: 719))
inner.close()
NSColor(red: 0.09, green: 0.55, blue: 0.35, alpha: 1).setFill()
inner.fill()

// Phone glyph
let phone = "📞" as NSString
let attrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 330),
]
let phoneSize = phone.size(withAttributes: attrs)
phone.draw(at: NSPoint(x: (1024 - phoneSize.width) / 2,
                       y: (1024 - phoneSize.height) / 2 + 10),
           withAttributes: attrs)

// Prohibition slash
let slash = NSBezierPath()
slash.move(to: NSPoint(x: 292, y: 292))
slash.line(to: NSPoint(x: 732, y: 732))
slash.lineWidth = 62
slash.lineCapStyle = .round
NSColor(red: 0.90, green: 0.22, blue: 0.27, alpha: 1).setStroke()
slash.stroke()

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else {
    fatalError("icon render failed")
}
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon-1024.png"
try png.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
