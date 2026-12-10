// Draws the Voiceover art: a low sun over the lagoon at dusk that is also the head of a studio
// microphone, with a mockingbird that sings on top of it. `just art` runs this file. The art is
// drawn, never edited by hand, so a change to the art is a change to this file.
//
//     scene icon <file.png>                   the 1024 x 1024 layer of App/AppIcon.icon
//     scene tile <file.png> <pixels>          the icon on the macOS tile, for the website
//     scene wide <file.png> <width> <height>  the same scene for the website
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum Palette {
    static let ink: UInt32 = 0x26223F
    static let plum: UInt32 = 0x5B3A6E
    static let flamingo: UInt32 = 0xEC7F9B
    static let grille: UInt32 = 0xC9577A
    static let gold: UInt32 = 0xF4B544
    static let ember: UInt32 = 0xEF8A3C
    static let cream: UInt32 = 0xFFF3DC
    static let lagoon: UInt32 = 0x2F7F8A
    static let dusk: UInt32 = 0x283A5C
    static let deep: UInt32 = 0x1E1B36
    static let rec: UInt32 = 0xE5484D
    static let bird: UInt32 = 0x77728A
    static let birdDark: UInt32 = 0x3A3550
    static let birdLight: UInt32 = 0xE4DEEC
}

let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        colorSpace: space,
        components: [
            CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255,
            CGFloat(hex & 0xFF) / 255, alpha,
        ]) ?? CGColor(gray: 0, alpha: 1)
}

func gradient(_ stops: [(UInt32, CGFloat, CGFloat)]) -> CGGradient? {
    CGGradient(
        colorsSpace: space, colors: stops.map { color($0.0, $0.1) } as CFArray,
        locations: stops.map(\.2))
}

/// Where the parts of the scene go. The bird and the microphone are drawn for a sun with a
/// radius of 200 and scaled by `unit`, so they keep their proportions at every size.
struct Layout {
    let width: CGFloat
    let height: CGFloat
    let horizon: CGFloat
    let sun: CGPoint
    let radius: CGFloat
    let palms: [(x: CGFloat, height: CGFloat, lean: CGFloat)]
    let stars: [CGPoint]

    var unit: CGFloat { radius / 200 }

    static let icon = Layout(
        width: 1024, height: 1024, horizon: 640, sun: CGPoint(x: 512, y: 408), radius: 196,
        palms: [(150, 96, -0.12), (214, 70, 0.1)],
        stars: [CGPoint(x: 190, y: 150), CGPoint(x: 262, y: 236), CGPoint(x: 840, y: 196)])

    static func wide(width: CGFloat, height: CGFloat) -> Layout {
        let horizon = height * 0.74
        let radius = height * 0.2
        return Layout(
            width: width, height: height, horizon: horizon,
            sun: CGPoint(x: width * 0.74, y: horizon - radius * 1.18), radius: radius,
            palms: [
                (width * 0.05, radius * 0.62, -0.1), (width * 0.09, radius * 0.44, 0.12),
                (width * 0.95, radius * 0.5, 0.08),
            ],
            stars: [
                CGPoint(x: width * 0.52, y: height * 0.08),
                CGPoint(x: width * 0.6, y: height * 0.2),
                CGPoint(x: width * 0.9, y: height * 0.1), CGPoint(x: width * 0.97, y: height * 0.3),
            ])
    }
}

func drawScene(in context: CGContext, _ layout: Layout) {
    drawSky(in: context, layout)
    drawWater(in: context, layout)
    drawShore(in: context, layout)
    drawSoundArcs(in: context, layout)
    drawMicrophone(in: context, layout)
    drawBird(
        in: context,
        perch: CGPoint(
            x: layout.sun.x + layout.radius * 0.1, y: layout.sun.y - layout.radius * 0.99),
        unit: layout.unit * 1.3)
}

func drawSky(in context: CGContext, _ layout: Layout) {
    let sky = gradient([
        (Palette.ink, 1, 0), (Palette.plum, 1, 0.42), (Palette.flamingo, 1, 0.78),
        (Palette.gold, 1, 1),
    ])
    if let sky {
        context.drawLinearGradient(
            sky, start: .zero, end: CGPoint(x: 0, y: layout.horizon),
            options: [.drawsAfterEndLocation])
    }
    context.setFillColor(color(Palette.cream, 0.8))
    for star in layout.stars {
        let size = layout.unit * 5
        context.fillEllipse(
            in: CGRect(x: star.x - size, y: star.y - size, width: size * 2, height: size * 2))
    }
    let glow = gradient([
        (Palette.cream, 0.55, 0), (Palette.flamingo, 0.18, 0.5), (Palette.flamingo, 0, 1),
    ])
    if let glow {
        context.drawRadialGradient(
            glow, startCenter: layout.sun, startRadius: 0, endCenter: layout.sun,
            endRadius: layout.radius * 2.3, options: [])
    }
}

func drawWater(in context: CGContext, _ layout: Layout) {
    let r = layout.radius
    context.saveGState()
    context.clip(
        to: CGRect(
            x: 0, y: layout.horizon, width: layout.width, height: layout.height - layout.horizon))
    let water = gradient([(Palette.lagoon, 1, 0), (Palette.dusk, 1, 0.55), (Palette.deep, 1, 1)])
    if let water {
        context.drawLinearGradient(
            water, start: CGPoint(x: 0, y: layout.horizon), end: CGPoint(x: 0, y: layout.height),
            options: [])
    }
    // The sun's reflection: short gold bars that get narrower and fainter toward the viewer.
    for index in 0..<9 {
        let step = CGFloat(index)
        let y = layout.horizon + r * (0.07 + step * 0.13)
        let halfWidth = r * (0.78 - step * 0.075)
        let shift = (index % 2 == 0 ? 1 : -1) * r * 0.05
        context.setFillColor(color(Palette.gold, 0.8 - step * 0.075))
        context.addPath(
            CGPath(
                roundedRect: CGRect(
                    x: layout.sun.x - halfWidth + shift, y: y, width: halfWidth * 2,
                    height: r * 0.045),
                cornerWidth: r * 0.02, cornerHeight: r * 0.02, transform: nil))
        context.fillPath()
    }
    // Waves: a few gentle lines across the lagoon.
    context.setStrokeColor(color(Palette.cream, 0.2))
    context.setLineWidth(r * 0.035)
    context.setLineCap(.round)
    for depth in [0.55, 1.05, 1.6] as [CGFloat] {
        let y = layout.horizon + r * depth
        let path = CGMutablePath()
        var x: CGFloat = -r
        path.move(to: CGPoint(x: x, y: y))
        while x < layout.width + r {
            x += r * 0.05
            path.addLine(to: CGPoint(x: x, y: y + sin(x / (r * 0.16)) * r * 0.04))
        }
        context.addPath(path)
        context.strokePath()
    }
    context.restoreGState()
}

/// A low, dark shore on the horizon with a few palms, as on the zag and zlist art.
func drawShore(in context: CGContext, _ layout: Layout) {
    let r = layout.radius
    context.setFillColor(color(Palette.ink, 0.92))
    context.fill(CGRect(x: 0, y: layout.horizon - r * 0.03, width: layout.width, height: r * 0.05))
    for palm in layout.palms {
        let base = CGPoint(x: palm.x, y: layout.horizon - r * 0.02)
        let top = CGPoint(x: palm.x + palm.height * palm.lean * 2, y: base.y - palm.height)
        let trunk = CGMutablePath()
        trunk.move(to: base)
        trunk.addQuadCurve(
            to: top,
            control: CGPoint(x: palm.x - palm.height * palm.lean, y: base.y - palm.height * 0.5))
        context.setStrokeColor(color(Palette.ink))
        context.setLineWidth(r * 0.035)
        context.setLineCap(.round)
        context.addPath(trunk)
        context.strokePath()
        context.setFillColor(color(Palette.ink))
        for angle in [-172.0, -138.0, -104.0, -72.0, -38.0, -6.0] as [CGFloat] {
            let radians = angle * .pi / 180
            let length = palm.height * 0.6
            let tip = CGPoint(
                x: top.x + cos(radians) * length,
                y: top.y + sin(radians) * length * 0.45 + length * 0.4)
            let frond = CGMutablePath()
            frond.move(to: top)
            frond.addQuadCurve(
                to: tip,
                control: CGPoint(x: top.x + cos(radians) * length * 0.55, y: top.y - length * 0.3))
            frond.addQuadCurve(
                to: top,
                control: CGPoint(x: top.x + cos(radians) * length * 0.45, y: top.y - length * 0.06))
            context.addPath(frond)
            context.fillPath()
        }
    }
}

func drawSoundArcs(in context: CGContext, _ layout: Layout) {
    let r = layout.radius
    context.setLineCap(.round)
    context.setLineWidth(r * 0.085)
    for (radius, alpha) in [(1.42, 0.9), (1.74, 0.55)] as [(CGFloat, CGFloat)] {
        context.setStrokeColor(color(Palette.cream, alpha))
        for center in [CGFloat.pi, 0] {
            context.addArc(
                center: layout.sun, radius: r * radius, startAngle: center - 0.36,
                endAngle: center + 0.36, clockwise: false)
            context.strokePath()
        }
    }
}

/// The sun is the head of the microphone: grille slits across its lower part, a yoke around it,
/// and a stand with a red light that shows that it records.
func drawMicrophone(in context: CGContext, _ layout: Layout) {
    let r = layout.radius
    let sun = layout.sun
    let disc = CGRect(x: sun.x - r, y: sun.y - r, width: r * 2, height: r * 2)

    context.saveGState()
    context.addEllipse(in: disc)
    context.clip()
    if let face = gradient([(Palette.cream, 1, 0), (Palette.gold, 1, 0.55), (Palette.ember, 1, 1)])
    {
        context.drawLinearGradient(
            face, start: CGPoint(x: sun.x, y: disc.minY), end: CGPoint(x: sun.x, y: disc.maxY),
            options: [])
    }
    context.setFillColor(color(Palette.grille, 0.9))
    for index in 0..<6 {
        let step = CGFloat(index)
        let thickness = r * (0.04 + step * 0.014)
        let y = sun.y - r * 0.08 + step * r * 0.19
        context.fill(CGRect(x: disc.minX, y: y, width: disc.width, height: thickness))
    }
    context.restoreGState()

    // Stand and collar, behind the yoke.
    context.setFillColor(color(Palette.ink))
    let stemTop = sun.y + r * 1.14
    context.fill(CGRect(x: sun.x - r * 0.085, y: stemTop, width: r * 0.17, height: layout.height))
    let collar = CGRect(
        x: sun.x - r * 0.19, y: stemTop - r * 0.02, width: r * 0.38, height: r * 0.17)
    context.addPath(
        CGPath(roundedRect: collar, cornerWidth: r * 0.05, cornerHeight: r * 0.05, transform: nil))
    context.fillPath()

    // Yoke: a U around the lower part of the head, with a knob at each pivot.
    context.setStrokeColor(color(Palette.ink))
    context.setLineWidth(r * 0.13)
    context.setLineCap(.butt)
    context.addArc(
        center: sun, radius: r * 1.1, startAngle: 0.26, endAngle: .pi - 0.26, clockwise: false)
    context.strokePath()
    for angle in [0.26, CGFloat.pi - 0.26] {
        let knob = CGPoint(x: sun.x + cos(angle) * r * 1.1, y: sun.y + sin(angle) * r * 1.1)
        context.setFillColor(color(Palette.ink))
        context.fillEllipse(
            in: CGRect(
                x: knob.x - r * 0.12, y: knob.y - r * 0.12, width: r * 0.24, height: r * 0.24))
        context.setFillColor(color(Palette.plum))
        context.fillEllipse(
            in: CGRect(
                x: knob.x - r * 0.045, y: knob.y - r * 0.045, width: r * 0.09, height: r * 0.09))
    }

    // The red light on the collar.
    let light = CGPoint(x: sun.x, y: collar.midY)
    if let glow = gradient([(Palette.rec, 0.7, 0), (Palette.rec, 0, 1)]) {
        context.drawRadialGradient(
            glow, startCenter: light, startRadius: 0, endCenter: light, endRadius: r * 0.22,
            options: [])
    }
    context.setFillColor(color(Palette.rec))
    context.fillEllipse(
        in: CGRect(x: light.x - r * 0.05, y: light.y - r * 0.05, width: r * 0.1, height: r * 0.1))
}

/// A northern mockingbird that faces left and sings with its beak open. `perch` is where its
/// feet hold the top of the microphone.
func drawBird(in context: CGContext, perch: CGPoint, unit: CGFloat) {
    context.saveGState()
    context.translateBy(x: perch.x, y: perch.y)
    context.scaleBy(x: unit, y: unit)

    context.setStrokeColor(color(Palette.birdDark))
    context.setLineCap(.round)
    context.setLineWidth(4)
    for (top, foot) in [((-8.0, -30.0), (-10.0, 0.0)), ((7.0, -30.0), (7.0, 0.0))] {
        context.move(to: CGPoint(x: top.0, y: top.1))
        context.addLine(to: CGPoint(x: foot.0, y: foot.1))
        context.move(to: CGPoint(x: foot.0 - 7, y: 0))
        context.addLine(to: CGPoint(x: foot.0 + 7, y: 0))
    }
    context.strokePath()

    // The long tail, cocked up behind the bird, with the pale outer feathers on its lower edge.
    fill(context, [(30, -54), (106, -106), (126, -82), (42, -36)], Palette.birdDark)
    fill(context, [(40, -39), (123, -85), (126, -82), (42, -36)], Palette.birdLight)

    ellipse(context, center: (4, -56), radii: (55, 31), degrees: 20, Palette.bird)
    context.saveGState()
    context.addPath(ellipsePath(center: (4, -56), radii: (55, 31), degrees: 20))
    context.clip()
    ellipse(context, center: (-8, -36), radii: (46, 20), degrees: 20, Palette.birdLight)
    context.restoreGState()

    ellipse(context, center: (20, -62), radii: (36, 15), degrees: 24, Palette.birdDark)
    ellipse(context, center: (16, -63), radii: (9, 5), degrees: 24, Palette.cream)

    ellipse(context, center: (-44, -86), radii: (23, 22), degrees: 0, Palette.bird)
    fill(context, [(-60, -95), (-100, -110), (-64, -86)], Palette.birdDark)
    fill(context, [(-64, -83), (-98, -88), (-58, -76)], Palette.birdDark)
    context.setStrokeColor(color(Palette.birdDark))
    context.setLineWidth(3.5)
    context.move(to: CGPoint(x: -60, y: -90))
    context.addLine(to: CGPoint(x: -36, y: -88))
    context.strokePath()
    ellipse(context, center: (-49, -90), radii: (5, 5), degrees: 0, Palette.ink)
    ellipse(context, center: (-50.5, -91.5), radii: (1.6, 1.6), degrees: 0, Palette.cream)
    context.restoreGState()
}

func fill(_ context: CGContext, _ points: [(CGFloat, CGFloat)], _ hex: UInt32) {
    context.setFillColor(color(hex))
    context.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
    context.closePath()
    context.fillPath()
}

func ellipsePath(
    center: (CGFloat, CGFloat), radii: (CGFloat, CGFloat), degrees: CGFloat
) -> CGPath {
    var transform = CGAffineTransform(translationX: center.0, y: center.1)
        .rotated(by: degrees * .pi / 180)
    return CGPath(
        ellipseIn: CGRect(x: -radii.0, y: -radii.1, width: radii.0 * 2, height: radii.1 * 2),
        transform: &transform)
}

func ellipse(
    _ context: CGContext, center: (CGFloat, CGFloat), radii: (CGFloat, CGFloat), degrees: CGFloat,
    _ hex: UInt32
) {
    context.setFillColor(color(hex))
    context.addPath(ellipsePath(center: center, radii: radii, degrees: degrees))
    context.fillPath()
}

enum SceneError: Error, CustomStringConvertible {
    case usage
    case cannotDraw(String)

    var description: String {
        switch self {
        case .usage:
            "Usage: scene icon <file.png> | tile <file.png> <pixels> | wide <file.png> <w> <h>"
        case .cannotDraw(let reason):
            "Cannot draw the scene: \(reason)"
        }
    }
}

/// Draws into a new bitmap with a top-left origin, and writes it as a PNG file.
func write(
    width: Int, height: Int, opaque: Bool, to url: URL, draw: (CGContext) -> Void
) throws {
    let alpha = opaque ? CGImageAlphaInfo.noneSkipLast : CGImageAlphaInfo.premultipliedLast
    guard
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: alpha.rawValue)
    else {
        throw SceneError.cannotDraw("no bitmap context for \(width) x \(height)")
    }
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    draw(context)
    guard
        let image = context.makeImage(),
        let destination = CGImageDestinationCreateWithURL(
            url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else {
        throw SceneError.cannotDraw("cannot write \(url.path)")
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw SceneError.cannotDraw("cannot write \(url.path)")
    }
}

func render(_ layout: Layout, to url: URL) throws {
    try write(width: Int(layout.width), height: Int(layout.height), opaque: true, to: url) {
        drawScene(in: $0, layout)
    }
}

/// The icon as macOS shows it before version 26: the scene on a rounded 824-point tile in the
/// 1024-point canvas, with a soft shadow.
func renderTile(pixels: Int, to url: URL) throws {
    try write(width: pixels, height: pixels, opaque: false, to: url) { context in
        let side: CGFloat = 1024
        let inset: CGFloat = 100
        context.scaleBy(x: CGFloat(pixels) / side, y: CGFloat(pixels) / side)
        let plate = CGRect(x: inset, y: inset, width: side - inset * 2, height: side - inset * 2)
        let shape = CGPath(roundedRect: plate, cornerWidth: 185, cornerHeight: 185, transform: nil)
        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: 12), blur: 28, color: color(0x000000, 0.35))
        context.addPath(shape)
        context.setFillColor(color(Palette.ink))
        context.fillPath()
        context.restoreGState()
        context.addPath(shape)
        context.clip()
        context.translateBy(x: inset, y: inset)
        context.scaleBy(x: plate.width / side, y: plate.height / side)
        drawScene(in: context, .icon)
    }
}

func main() throws {
    let arguments = Array(CommandLine.arguments.dropFirst())
    switch arguments.first {
    case "icon" where arguments.count == 2:
        try render(.icon, to: URL(fileURLWithPath: arguments[1]))
    case "tile" where arguments.count == 3:
        guard let pixels = Int(arguments[2]) else {
            throw SceneError.usage
        }
        try renderTile(pixels: pixels, to: URL(fileURLWithPath: arguments[1]))
    case "wide" where arguments.count == 4:
        guard let width = Double(arguments[2]), let height = Double(arguments[3]) else {
            throw SceneError.usage
        }
        try render(.wide(width: width, height: height), to: URL(fileURLWithPath: arguments[1]))
    default:
        throw SceneError.usage
    }
}

do {
    try main()
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(1)
}
