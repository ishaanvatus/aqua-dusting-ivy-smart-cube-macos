//
//  CubeView.swift (macOS)
//

import Cocoa

class CubeView: NSView {
    private var faceletViews: [NSView] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupCubeLayout()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupCubeLayout()
    }

    func setupCubeLayout() {
        let size: CGFloat = 30  // make facelets larger for Mac
        let faceOffsets = [
            (3, 0), // White (top)
            (6, 3), // Orange (left)
            (3, 3), // Green (front)
            (3, 6), // Red (right)
            (0, 3), // Blue (back)
            (9, 3)  // Yellow (bottom)
        ]

        let totalRows = 9
        let totalHeight = CGFloat(totalRows) * size

        for (faceIndex, (fx, fy)) in faceOffsets.enumerated() {
            for row in 0..<3 {
                for col in 0..<3 {
                    let x = CGFloat(fx + col) * size
                    let y = totalHeight - CGFloat(fy + row + 1) * size

                    let rect = NSRect(x: x, y: y, width: size, height: size)
                    let facelet = NSView(frame: rect)
                    facelet.wantsLayer = true
                    facelet.layer?.backgroundColor = NSColor.gray.cgColor // use neutral color initially
                    facelet.layer?.borderWidth = 1
                    facelet.layer?.borderColor = NSColor.black.cgColor

                    addSubview(facelet)
                    faceletViews.append(facelet)
                }
            }
        }
    }


    func updateCubeState(_ state: [UInt8]) {
        guard state.count == 54 else { return }
        for (i, v) in faceletViews.enumerated() {
            faceletViews[i].layer?.backgroundColor = colorForCode(Int(state[i])).cgColor
        }
    }

    func colorForCode(_ code: Int) -> NSColor {
        switch code {
        case 0: return .orange
        case 1: return .red
        case 2: return .yellow
        case 3: return .white
        case 4: return .green
        case 5: return .blue
        default: return .gray
        }
    }
}

