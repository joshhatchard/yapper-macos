// Renders the Yapper icon PNGs from the SVG sources next to this file.
//
//   swift Design/Icon/generate.swift                      # (from the repo root) rewrite the asset catalog PNGs
//   swift Design/Icon/generate.swift --preview out.png    # also write a 1024 / 128 / 32 preview sheet
//
// Deterministic: fixed geometry, sRGB, no timestamps, so a re-run leaves `git status` clean.
// It reads only the SVG subset the sources use: <svg viewBox>, <g fill transform="translate() scale()">,
// and <rect x y width height rx fill>. Edit the SVGs, not this table of outputs, to change the artwork.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - SVG subset

struct Rect {
    var x, y, width, height, radius: Double
    var fill: CGColor
}

struct Drawing {
    var viewBox: (width: Double, height: Double)
    var rects: [Rect]
}

func attribute(_ name: String, in tag: String) -> String? {
    guard let range = tag.range(of: "\(name)=\"") else { return nil }
    let rest = tag[range.upperBound...]
    guard let end = rest.firstIndex(of: "\"") else { return nil }
    return String(rest[..<end])
}

func color(_ hex: String) -> CGColor {
    let value = UInt32(hex.dropFirst(), radix: 16)!
    return CGColor(
        srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
        blue: CGFloat(value & 0xFF) / 255, alpha: 1)
}

/// "translate(a b) scale(s)" -> (a, b, s); missing parts are the identity.
func transform(_ text: String?) -> (tx: Double, ty: Double, scale: Double) {
    guard let text else { return (0, 0, 1) }
    func numbers(after function: String) -> [Double]? {
        guard let start = text.range(of: "\(function)("), let end = text[start.upperBound...].firstIndex(of: ")")
        else { return nil }
        return text[start.upperBound..<end].split(separator: " ").compactMap { Double($0) }
    }
    let move = numbers(after: "translate") ?? [0, 0]
    return (move[0], move[1], numbers(after: "scale")?.first ?? 1)
}

func parse(svg url: URL) -> Drawing {
    let source = try! String(contentsOf: url, encoding: .utf8)
    var drawing = Drawing(viewBox: (0, 0), rects: [])
    // Each open group contributes a fill and a transform; transforms compose by scaling + translating.
    var groups: [(fill: String?, tx: Double, ty: Double, scale: Double)] = [(nil, 0, 0, 1)]
    for line in source.split(separator: "\n") {
        let tag = line.trimmingCharacters(in: .whitespaces)
        if tag.hasPrefix("<svg") {
            let box = attribute("viewBox", in: tag)!.split(separator: " ").map { Double($0)! }
            drawing.viewBox = (box[2], box[3])
        } else if tag.hasPrefix("<g") {
            let parent = groups.last!
            let local = transform(attribute("transform", in: tag))
            groups.append(
                (
                    attribute("fill", in: tag) ?? parent.fill,
                    parent.tx + parent.scale * local.tx, parent.ty + parent.scale * local.ty,
                    parent.scale * local.scale
                ))
        } else if tag.hasPrefix("</g") {
            groups.removeLast()
        } else if tag.hasPrefix("<rect") {
            let group = groups.last!
            func value(_ name: String) -> Double { Double(attribute(name, in: tag) ?? "0")! }
            drawing.rects.append(
                Rect(
                    x: group.tx + group.scale * value("x"), y: group.ty + group.scale * value("y"),
                    width: group.scale * value("width"), height: group.scale * value("height"),
                    radius: group.scale * value("rx"),
                    fill: color(attribute("fill", in: tag) ?? group.fill!)))
        }
    }
    return drawing
}

// MARK: - Rendering

func render(_ drawing: Drawing, pixels: Int) -> CGImage {
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setAllowsAntialiasing(true)
    context.setShouldAntialias(true)
    context.translateBy(x: 0, y: CGFloat(pixels))
    context.scaleBy(x: CGFloat(pixels) / drawing.viewBox.width, y: -CGFloat(pixels) / drawing.viewBox.height)
    for rect in drawing.rects {
        let radius = min(rect.radius, rect.width / 2, rect.height / 2)
        context.addPath(
            CGPath(
                roundedRect: CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height),
                cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.setFillColor(rect.fill)
        context.fillPath()
    }
    return context.makeImage()!
}

func write(_ image: CGImage, to url: URL) {
    try! FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("could not write \(url.path)") }
}

// MARK: - Outputs

// Run from the repository root.
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let design = root.appendingPathComponent("Design/Icon")
let catalog = root.appendingPathComponent("Yapper/Assets.xcassets")
guard FileManager.default.fileExists(atPath: design.appendingPathComponent("ink-icon.svg").path) else {
    fatalError("Run this from the repository root: swift Design/Icon/generate.swift")
}

let ink = parse(svg: design.appendingPathComponent("ink-icon.svg"))
let simplified = parse(svg: design.appendingPathComponent("simplified-icon.svg"))

// App icon: the simplified mark for the 16 and 32 pt slots (16, 32 and 64 px files).
let appIcon = catalog.appendingPathComponent("AppIcon.appiconset")
for pixels in [16, 32, 64, 128, 256, 512, 1024] {
    let drawing = pixels <= 64 ? simplified : ink
    write(render(drawing, pixels: pixels), to: appIcon.appendingPathComponent("icon_\(pixels).png"))
}

// Menu bar: 18 pt at 1x and 2x. Idle is a template (alpha only); listening has a light and a dark rendering.
let menuBar: [(imageSet: String, svg: String, file: String)] = [
    ("MenuBarIdle", "menubar-idle", "idle"),
    ("MenuBarListening", "menubar-listening-light", "listening"),
    ("MenuBarListening", "menubar-listening-dark", "listening-dark"),
]
for item in menuBar {
    let drawing = parse(svg: design.appendingPathComponent("\(item.svg).svg"))
    for scale in [1, 2] {
        let name = scale == 1 ? "\(item.file).png" : "\(item.file)@2x.png"
        write(
            render(drawing, pixels: 18 * scale),
            to: catalog.appendingPathComponent("\(item.imageSet).imageset/\(name)"))
    }
}

// Optional preview sheet: 1024, 128 and 32 px side by side on a neutral background.
if let flag = CommandLine.arguments.firstIndex(of: "--preview"), flag + 1 < CommandLine.arguments.count {
    let sizes = [1024, 128, 32]
    let margin = 48
    let width = sizes.reduce(margin) { $0 + $1 + margin }
    let height = 1024 + 2 * margin
    let sheet = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    sheet.setFillColor(color("#F4F4F5"))
    sheet.fill(CGRect(x: 0, y: 0, width: width, height: height))
    var x = margin
    for pixels in sizes {
        let drawing = pixels <= 64 ? simplified : ink
        sheet.draw(
            render(drawing, pixels: pixels), in: CGRect(x: x, y: margin, width: pixels, height: pixels))
        x += pixels + margin
    }
    write(sheet.makeImage()!, to: URL(fileURLWithPath: CommandLine.arguments[flag + 1]))
}
