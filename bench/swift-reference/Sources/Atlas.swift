import CoreText

/// CoreText draws each printable ASCII letter once into a sheet. Text is laid out from the sheet.
struct Atlas {
    /// In the order of the faces.
    enum Style: Int { case title, strong, body }

    /// A letter's box on the sheet and how far it moves the pen, all in pixels.
    private struct Letter {
        let box: SIMD4<Float>
        let advance: Float
    }

    private struct Face {
        let ascent: Float
        let letters: [Letter]
    }

    static let sheetSize = 1024
    private static let characters: ClosedRange<UInt8> = 32...126
    /// Pixels left empty around each letter. The tail of a large `j` reaches a few pixels out of its own box.
    private static let margin: CGFloat = 6

    let scale: Float
    private let faces: [Face]

    /// Draws every face at `scale` pixels to the point and hands over the sheet's pixels.
    init(scale: CGFloat, upload: (UnsafeRawPointer) -> Void) throws {
        let side = Self.sheetSize
        guard let sheet = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
            let pixels = sheet.data
        else { throw DemoError("no sheet to draw letters on") }
        sheet.setFillColor(gray: 1, alpha: 1)
        var top: CGFloat = 0
        let fonts: [(type: CTFontUIFontType, size: CGFloat)] = [
            (.emphasizedSystem, 25), (.emphasizedSystem, 13), (.system, 12),
        ]
        faces = try fonts.map { font in
            try Self.draw(CTFont(font.type, size: font.size * scale), on: sheet, top: &top)
        }
        self.scale = Float(scale)
        upload(pixels)
    }

    /// Draws one face from the row `top` down, and moves `top` to the next free row.
    private static func draw(_ font: CTFont, on sheet: CGContext, top: inout CGFloat) throws -> Face {
        let codes = characters.map { UniChar($0) }
        var glyphs = [CGGlyph](repeating: 0, count: codes.count)
        var advances = [CGSize](repeating: .zero, count: codes.count)
        CTFontGetGlyphsForCharacters(font, codes, &glyphs, codes.count)
        CTFontGetAdvancesForGlyphs(font, .default, glyphs, &advances, codes.count)
        let ascent = CTFontGetAscent(font).rounded(.up) + margin
        let height = ascent + CTFontGetDescent(font).rounded(.up) + margin
        let side = CGFloat(sheetSize)
        var x: CGFloat = 0
        var letters: [Letter] = []
        var positions: [CGPoint] = []
        for advance in advances {
            let width = advance.width.rounded(.up) + 2 * margin
            if x + width > side {
                x = 0
                top += height
            }
            letters.append(Letter(
                box: SIMD4(Float(x), Float(top), Float(width), Float(height)), advance: Float(advance.width)))
            positions.append(CGPoint(x: x + margin, y: side - top - ascent))
            x += width
        }
        top += height
        guard top <= side else { throw DemoError("the letters do not fit their sheet") }
        CTFontDrawGlyphs(font, glyphs, positions, glyphs.count, sheet)
        return Face(ascent: Float(ascent), letters: letters)
    }

    private func letter(_ character: UInt8, in style: Style) -> Letter {
        let known = Self.characters.contains(character) ? character : UInt8(ascii: "?")
        return faces[style.rawValue].letters[Int(known - Self.characters.lowerBound)]
    }

    /// Pixels from this letter to the next. Every digit is as wide as a zero, so that numbers hold still.
    private func advance(_ character: UInt8, in style: Style) -> Float {
        let isDigit = (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(character)
        return letter(isDigit ? UInt8(ascii: "0") : character, in: style).advance
    }

    /// The width of `text` in points.
    func width(of text: String, in style: Style) -> Float {
        text.utf8.reduce(0) { $0 + advance($1, in: style) } / scale
    }

    /// Sets `text` with its left edge at `x`, on whole pixels.
    func set(_ text: String, in style: Style, x: Float, baseline: Float, ink: Ink, into quads: inout [Quad]) {
        var pen = x * scale
        let top = (baseline * scale + 0.5).rounded(.down) - faces[style.rawValue].ascent
        for character in text.utf8 {
            let letter = letter(character, in: style)
            let step = advance(character, in: style)
            if character != UInt8(ascii: " ") {
                let left = (pen + (step - letter.advance) / 2 + 0.5).rounded(.down) - Float(Self.margin)
                quads.append(Quad(
                    box: SIMD4(left, top, letter.box.z, letter.box.w) / scale,
                    sheet: letter.box, ink: ink, kind: Quad.Kind.letter))
            }
            pen += step
        }
    }
}
