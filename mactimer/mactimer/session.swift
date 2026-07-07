//
//  session.swift
//  mactimer
//
//  Created by Student on 25/11/25.
//

import Foundation
struct SolveSession {
    var initialTimestamp: UInt32?   // cube timestamp at start
    var whiteCrossTime: Double?
    var whiteLayerTime: Double?
    var secondLayerTime: Double?
    var ollCrossTime: Double?
    var solvedTime: Double?

    mutating func start(withCubeTimestamp ts: UInt32) {
        initialTimestamp = ts
        whiteCrossTime = nil
        whiteLayerTime = nil
        secondLayerTime = nil
        ollCrossTime = nil
        solvedTime = nil
    }

    mutating func record(_ event: SolveEvent, currentTs: UInt32) {
        guard let start = initialTimestamp else { return }

        let elapsed = Double(currentTs - start) / 1.6 / 1000.0   // → seconds

        switch event {
        case .whiteCross:
            if whiteCrossTime == nil { whiteCrossTime = elapsed }
        case .whiteLayer:
            if whiteLayerTime == nil { whiteLayerTime = elapsed }
        case .secondLayer:
            if secondLayerTime == nil { secondLayerTime = elapsed }
        case .ollCross:
            if ollCrossTime == nil { ollCrossTime = elapsed }
        case .solved:
            if solvedTime == nil { solvedTime = elapsed }
        }
    }
}

enum SolveEvent {
    case whiteCross
    case whiteLayer
    case secondLayer
    case ollCross
    case solved
}

struct CubeSession {
    let startTimestamp: Double
    var whiteCross: Double?
    var whiteLayer: Double?
    var secondLayer: Double?
    var ollCross: Double?
    var solved: Double?
}
