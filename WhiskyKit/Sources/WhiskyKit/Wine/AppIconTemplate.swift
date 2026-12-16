//
//  AppIconTemplate.swift
//  WhiskyKit
//
//  This file is part of Whisky.
//
//  Whisky is free software: you can redistribute it and/or modify it under the terms
//  of the GNU General Public License as published by the Free Software Foundation,
//  either version 3 of the License, or (at your option) any later version.
//
//  Whisky is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
//  without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
//  See the GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License along with Whisky.
//  If not, see https://www.gnu.org/licenses/.
//

import AppKit
import CoreGraphics
import Foundation

/// Renders a Windows program icon with the same outer geometry as a native
/// macOS application icon.
///
/// macOS application icons use a 1024 point canvas with an 824 point rounded
/// square in the centre. Icons that fill their canvas (opaque artwork or
/// rounded-square app icons with transparent corners) are masked directly,
/// while glyphs with transparent margins get a light plate derived from their
/// own colour. This mirrors the adaptive icon treatment used by CrossOver and
/// keeps Wine's Dock tiles visually aligned with native apps.
public enum AppIconTemplate {
    /// Increment when the rendered template changes so cached icons (launch
    /// beacons and Game Mode bundles) are rebuilt with the new artwork.
    public static let revision = 2
    public static let canvasSize: CGFloat = 1024

    // Native macOS icons use an 824pt tile. The extra margin makes full-bleed
    // Windows icons look a size class smaller than their neighbours, so use a
    // slightly wider 896pt tile and keep only a small optical margin.
    private static let contentInset: CGFloat = 64
    private static let squircleExponent: CGFloat = 4.5
    private static let squircleSegments = 2048
    private static let innerFraction: CGFloat = 0.80
    private static let tintAmount: CGFloat = 0.07
    private static let analysisPixels = 256

    private struct Analysis {
        let cornersOpaque: Bool
        let bounds: CGRect
        let averageRed: CGFloat
        let averageGreen: CGFloat
        let averageBlue: CGFloat
    }

    /// Return a 1024 point template for a source image.
    public static func templated(_ image: NSImage) -> NSImage? {
        guard let source = cgImage(from: image),
              let output = templated(source) else {
            return nil
        }
        return NSImage(
            cgImage: output,
            size: NSSize(width: canvasSize, height: canvasSize)
        )
    }

    /// Return a 1024 pixel template for a source image.
    public static func templated(_ source: CGImage) -> CGImage? {
        guard source.width > 0, source.height > 0,
              let analysis = analyze(source) else {
            return nil
        }

        let pixels = Int(canvasSize)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: pixels,
            height: pixels,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        context.interpolationQuality = .high
        context.setShouldAntialias(true)
        context.clear(CGRect(x: 0, y: 0, width: canvasSize, height: canvasSize))

        let content = CGRect(
            x: contentInset,
            y: contentInset,
            width: canvasSize - contentInset * 2,
            height: canvasSize - contentInset * 2
        )
        let path = squirclePath(in: content)

        // Opaque corner-to-corner artwork and rounded-square app icons whose
        // transparent corners come from their own mask both fill the canvas.
        // Masking those directly keeps them full size. Only glyphs with real
        // transparent margins need a generated plate behind them.
        let fillsCanvas = analysis.bounds.width > 0.9 && analysis.bounds.height > 0.9
        if analysis.cornersOpaque || fillsCanvas {
            drawFullBleed(
                source,
                in: context,
                content: content,
                path: path
            )
        } else {
            drawPlated(
                source,
                analysis: analysis,
                in: context,
                content: content,
                path: path,
                colorSpace: colorSpace
            )
        }

        return context.makeImage()
    }

    /// Apple's macOS icon shape is a continuous-curvature squircle rather than
    /// a plain rounded rectangle. A superellipse with this exponent matches the
    /// mask used by CrossOver's adaptive icon treatment closely.
    private static func squirclePath(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let horizontal = rect.width / 2
        let vertical = rect.height / 2
        let exponent = 2 / squircleExponent
        for index in 0...squircleSegments {
            let angle = CGFloat(index) / CGFloat(squircleSegments) * 2 * .pi
            let cosine = cos(angle)
            let sine = sin(angle)
            let x = horizontal * (cosine < 0 ? -1 : 1) * pow(abs(cosine), exponent)
            let y = vertical * (sine < 0 ? -1 : 1) * pow(abs(sine), exponent)
            let point = CGPoint(x: rect.midX + x, y: rect.midY + y)
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        path.closeSubpath()
        return path
    }

    private static func drawFullBleed(
        _ source: CGImage,
        in context: CGContext,
        content: CGRect,
        path: CGPath
    ) {
        drawWithShadow(in: context, path: path) {
            let scale = max(
                content.width / CGFloat(source.width),
                content.height / CGFloat(source.height)
            )
            let width = CGFloat(source.width) * scale
            let height = CGFloat(source.height) * scale
            context.draw(
                source,
                in: CGRect(
                    x: content.midX - width / 2,
                    y: content.midY - height / 2,
                    width: width,
                    height: height
                )
            )
        }
    }

    private static func drawPlated(
        _ source: CGImage,
        analysis: Analysis,
        in context: CGContext,
        content: CGRect,
        path: CGPath,
        colorSpace: CGColorSpace
    ) {
        let baseRed = 1 - (1 - analysis.averageRed) * tintAmount
        let baseGreen = 1 - (1 - analysis.averageGreen) * tintAmount
        let baseBlue = 1 - (1 - analysis.averageBlue) * tintAmount
        let base = CGColor(red: baseRed, green: baseGreen, blue: baseBlue, alpha: 1)
        let bottom = CGColor(
            red: baseRed * 0.94,
            green: baseGreen * 0.94,
            blue: baseBlue * 0.94,
            alpha: 1
        )

        guard let gradient = CGGradient(
            colorsSpace: colorSpace,
            colors: [base, bottom] as CFArray,
            locations: [0, 1]
        ) else {
            return
        }

        drawWithShadow(in: context, path: path) {
            context.drawLinearGradient(
                gradient,
                start: CGPoint(x: content.midX, y: content.maxY),
                end: CGPoint(x: content.midX, y: content.minY),
                options: []
            )
        }

        let innerSize = content.width * innerFraction
        let inner = CGRect(
            x: content.midX - innerSize / 2,
            y: content.midY - innerSize / 2,
            width: innerSize,
            height: innerSize
        )
        let sourceWidth = CGFloat(source.width)
        let sourceHeight = CGFloat(source.height)
        let bounds = analysis.bounds
        let scale = min(
            inner.width / (bounds.width * sourceWidth),
            inner.height / (bounds.height * sourceHeight)
        )
        let drawWidth = sourceWidth * scale
        let drawHeight = sourceHeight * scale
        let boundsCenterX = (bounds.minX + bounds.width / 2) * drawWidth
        let boundsCenterY = (bounds.minY + bounds.height / 2) * drawHeight

        context.draw(
            source,
            in: CGRect(
                x: inner.midX - boundsCenterX,
                y: inner.midY - boundsCenterY,
                width: drawWidth,
                height: drawHeight
            )
        )
    }

    private static func drawWithShadow(
        in context: CGContext,
        path: CGPath,
        draw: () -> Void
    ) {
        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -10),
            blur: 24,
            color: NSColor.black.withAlphaComponent(0.20).cgColor
        )
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.addPath(path)
        context.clip()
        draw()
        context.endTransparencyLayer()
        context.restoreGState()
    }

    private static func analyze(_ source: CGImage) -> Analysis? {
        let size = analysisPixels
        let bytes = size * size * 4
        let data = UnsafeMutablePointer<UInt8>.allocate(capacity: bytes)
        data.initialize(repeating: 0, count: bytes)
        defer {
            data.deinitialize(count: bytes)
            data.deallocate()
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: data,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        context.interpolationQuality = .high
        context.draw(
            source,
            in: CGRect(x: 0, y: 0, width: size, height: size)
        )

        func alpha(_ x: Int, _ y: Int) -> UInt8 {
            data[(y * size + x) * 4 + 3]
        }

        let cornersOpaque = alpha(0, 0) >= 250
            && alpha(size - 1, 0) >= 250
            && alpha(0, size - 1) >= 250
            && alpha(size - 1, size - 1) >= 250

        var minX = size
        var minY = size
        var maxX = -1
        var maxY = -1
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var count = 0

        for y in 0..<size {
            for x in 0..<size {
                let a = alpha(x, y)
                if a > 8 {
                    minX = min(minX, x)
                    minY = min(minY, y)
                    maxX = max(maxX, x)
                    maxY = max(maxY, y)
                }
                if a > 128 {
                    let index = (y * size + x) * 4
                    red += CGFloat(data[index])
                    green += CGFloat(data[index + 1])
                    blue += CGFloat(data[index + 2])
                    count += 1
                }
            }
        }

        let bounds: CGRect
        if maxX >= minX, maxY >= minY {
            bounds = CGRect(
                x: CGFloat(minX) / CGFloat(size),
                y: CGFloat(minY) / CGFloat(size),
                width: CGFloat(maxX - minX + 1) / CGFloat(size),
                height: CGFloat(maxY - minY + 1) / CGFloat(size)
            )
        } else {
            bounds = CGRect(x: 0, y: 0, width: 1, height: 1)
        }

        let divisor = CGFloat(max(count, 1))
        return Analysis(
            cornersOpaque: cornersOpaque,
            bounds: bounds,
            averageRed: red / divisor / 255,
            averageGreen: green / divisor / 255,
            averageBlue: blue / divisor / 255
        )
    }

    private static func cgImage(from image: NSImage) -> CGImage? {
        var rect = CGRect(origin: .zero, size: image.size)
        return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
    }
}
