import AppKit

let canvas: CGFloat = 1024
let image = NSImage(size: NSSize(width: canvas, height: canvas))
image.lockFocus()

let inset: CGFloat = 72
let rect = NSRect(x: inset, y: inset, width: canvas - inset * 2, height: canvas - inset * 2)
let rounded = NSBezierPath(roundedRect: rect, xRadius: 200, yRadius: 200)
rounded.addClip()

let gradient = NSGradient(colors: [
    NSColor(calibratedRed: 0.29, green: 0.55, blue: 1.00, alpha: 1),
    NSColor(calibratedRed: 0.55, green: 0.33, blue: 1.00, alpha: 1)
])!
gradient.draw(in: rect, angle: -65)

// Soft top highlight
let highlight = NSBezierPath(ovalIn: NSRect(x: inset + 40, y: canvas * 0.55, width: canvas - inset * 2 - 80, height: canvas * 0.55))
NSColor.white.withAlphaComponent(0.10).setFill()
highlight.fill()

// White "A"
let paragraph = NSMutableParagraphStyle()
paragraph.alignment = .center
let attributes: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 520, weight: .bold),
    .foregroundColor: NSColor.white,
    .paragraphStyle: paragraph
]
let letter = NSAttributedString(string: "A", attributes: attributes)
let letterSize = letter.size()
letter.draw(in: NSRect(x: 0,
                       y: (canvas - letterSize.height) / 2 + 20,
                       width: canvas,
                       height: letterSize.height))

// Small magnifier accent
let circleRect = NSRect(x: 700, y: 150, width: 150, height: 150)
let circle = NSBezierPath(ovalIn: circleRect)
NSColor.white.withAlphaComponent(0.92).setStroke()
circle.lineWidth = 28
circle.stroke()

let handle = NSBezierPath()
handle.move(to: NSPoint(x: circleRect.maxX - 18, y: circleRect.minY + 22))
handle.line(to: NSPoint(x: circleRect.maxX + 58, y: circleRect.minY - 48))
handle.lineWidth = 30
handle.lineCapStyle = .round
handle.stroke()

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else {
    FileHandle.standardError.write("Failed to render icon\n".data(using: .utf8)!)
    exit(1)
}

let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon-1024.png"
try png.write(to: URL(fileURLWithPath: output))
print("wrote \(output)")
