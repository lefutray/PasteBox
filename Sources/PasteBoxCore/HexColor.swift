import Foundation

public enum HexColor {
    /// sRGB components in 0...1.
    public struct RGB: Equatable {
        public let r: Double
        public let g: Double
        public let b: Double

        public init(r: Double, g: Double, b: Double) {
            self.r = r
            self.g = g
            self.b = b
        }
    }

    /// Parses `#RGB`, `#RRGGBB`, or bare `RRGGBB` with at least one digit.
    public static func parse(_ s: String) -> RGB? {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasHash = trimmed.hasPrefix("#")
        let hex = hasHash ? String(trimmed.dropFirst()) : trimmed
        guard hex.count == 6 || (hasHash && hex.count == 3),
              hasHash || hex.contains(where: \.isNumber),  // so words like "facade" are not colors
              hex.allSatisfy(\.isHexDigit),
              let v = UInt32(hex, radix: 16) else { return nil }
        if hex.count == 3 {
            return RGB(r: Double(v >> 8 & 0xF) / 15, g: Double(v >> 4 & 0xF) / 15, b: Double(v & 0xF) / 15)
        }
        return RGB(r: Double(v >> 16 & 0xFF) / 255, g: Double(v >> 8 & 0xFF) / 255, b: Double(v & 0xFF) / 255)
    }
}
