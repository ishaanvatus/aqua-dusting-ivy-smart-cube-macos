//
//  ViewController.swift
//  CubeTimerMac
//

import Cocoa
import CoreBluetooth

class ViewController: NSViewController {

    @IBOutlet weak var cubeContainer: NSView!
    @IBOutlet weak var timerLabel: NSTextField!
    @IBOutlet weak var movesLabel: NSTextField!
    @IBOutlet weak var connectButton: NSButton!

    var presentCubeView: CubeView!

    var timer: Timer?
    var timeElapsed: TimeInterval = 0
    var bluetoothManager: BluetoothManager!
    var movesList: [String] = []
    
    var session = SolveSession()
    var pendingStart = false

    let solvedCubeState: [UInt8] = [
        3,3,3,3,3,3,3,3,3,
        1,1,1,1,1,1,1,1,1,
        4,4,4,4,4,4,4,4,4,
        2,2,2,2,2,2,2,2,2,
        0,0,0,0,0,0,0,0,0,
        
        
        5,5,5,5,5,5,5,5,5
        
    ]

    override func viewDidLoad() {
        super.viewDidLoad()

        timerLabel.isEditable = false
        timerLabel.isSelectable = false
        timerLabel.isEnabled = true
        cubeContainer.frame = NSRect(x: 0, y: 0, width: 360, height: 270)

        timerLabel.stringValue = "00:00.00"
        movesLabel.stringValue =
        """
        Timings:
        White Cross: N/A
        White Layer: N/A
        Second Layer: N/A
        OLL Cross: N/A
        Solved: N/A
        Latest move: N/A
        """

        bluetoothManager = BluetoothManager()
        
        presentCubeView = CubeView(frame: cubeContainer.bounds)
        cubeContainer.addSubview(presentCubeView)
        presentCubeView.updateCubeState(solvedCubeState)

        // BLE notification
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(onCubeStateUpdate(_:)),
            name: .didUpdateCubeState,
            object: nil
        )

        // Gesture recognizers
        let click = NSClickGestureRecognizer(target: self, action: #selector(timerClicked))
        timerLabel.addGestureRecognizer(click)

        let press = NSPressGestureRecognizer(target: self, action: #selector(timerLongPressed(_:)))
        press.minimumPressDuration = 0.5
        timerLabel.addGestureRecognizer(press)
        if presentCubeView == nil {
                presentCubeView = CubeView(frame: cubeContainer.bounds)
                presentCubeView.autoresizingMask = [.width, .height]
                cubeContainer.addSubview(presentCubeView)
            }
    }

    @objc func timerClicked() {
        timer?.invalidate()
        timeElapsed = 0
        timerLabel.stringValue = "00:00.00"
        session = SolveSession()
        print("Session reset")
    }

    @objc func timerLongPressed(_ gesture: NSPressGestureRecognizer) {
        if gesture.state == .began {
            pendingStart = true
            timerLabel.textColor = .green
            timeElapsed = 0
            print("Waiting for first cube packet to set session start…")
        }
    }

    @objc func updateTimer() {
        
        timeElapsed += 0.01
        let minutes = Int(timeElapsed) / 60
        let seconds = Int(timeElapsed) % 60
        let fraction = Int((timeElapsed * 100).truncatingRemainder(dividingBy: 100))
        timerLabel.stringValue = String(format: "%02d:%02d.%02d", minutes, seconds, fraction)
    }

    @objc func onCubeStateUpdate(_ notification: Notification) {
        guard let dict = notification.object as? [String: Any],
              let state = dict["cubeState"] as? [UInt8],
              let move = dict["move"] as? UInt8,
              let battery = dict["battery"] as? UInt8,
              let ts = dict["timestamp"] as? UInt32 else { return }

        presentCubeView.updateCubeState(state)

        if pendingStart {
            pendingStart = false
            session.start(withCubeTimestamp: ts)

            timer = Timer.scheduledTimer(timeInterval: 0.01,
                                         target: self,
                                         selector: #selector(updateTimer),
                                         userInfo: nil,
                                         repeats: true)
            print("Session STARTED")
            timerLabel.textColor = .black
        }

        // Stage detection
        if let event = detectCubeStage(from: state) {
            session.record(event, currentTs: ts)
            if event == .solved {
                timer?.invalidate()
                if let t = session.solvedTime {
                    print("SOLVED in \(t)")
                    saveSessionToCSV(session)
                }
            }
        }

        updateLabels(moveCode: move, battery : battery)
    }

    func updateLabels(moveCode: UInt8 , battery : UInt8) {
        let wc  = session.whiteCrossTime   != nil ? String(format: "%.3f", session.whiteCrossTime!)   : "N/A"
        let wl  = session.whiteLayerTime   != nil ? String(format: "%.3f", session.whiteLayerTime!)   : "N/A"
        let sl  = session.secondLayerTime  != nil ? String(format: "%.3f", session.secondLayerTime!)  : "N/A"
        let oll = session.ollCrossTime     != nil ? String(format: "%.3f", session.ollCrossTime!)     : "N/A"
        let sv  = session.solvedTime       != nil ? String(format: "%.3f", session.solvedTime!)       : "N/A"

        movesLabel.stringValue =
        """
        Timings:
        White Cross: \(wc)
        White Layer: \(wl)
        Second Layer: \(sl)
        OLL Cross: \(oll)
        Solved: \(sv)
        Latest move: \(moveNames[moveCode] ?? "")
        Battery: \(battery)
        """
    }

    @IBAction func connectButtonClicked(_ sender: NSButton) {
        bluetoothManager.startConnection()
    }

    let moveNames: [UInt8: String] = [
        0x01: "L'", 0x02: "L", 0x03: "R'", 0x04: "R",
        0x05: "D'", 0x06: "D", 0x07: "U'", 0x08: "U",
        0x09: "F'", 0x0A: "F", 0x0B: "B'", 0x0C: "B"
    ]

    // MARK: - Stage Detection
    func detectCubeStage(from s: [UInt8]) -> SolveEvent? {
        if isSolved(s) { return .solved }
        if isOLLCross(s) { return .ollCross }
        if isSecondLayerSolved(s) { return .secondLayer }
        if isWhiteLayerSolved(s) { return .whiteLayer }
        if isWhiteCross(s) { return .whiteCross }
        return nil
    }


    func isWhiteCross(_ s: [UInt8]) -> Bool {
        let W: UInt8 = 3
        // White cross positions on White face (edges)
        let whitesOK = (s[1] == W && s[3] == W && s[5] == W && s[7] == W)
        if !whitesOK { return false }

        
        return
            s[19] == 4 &&   // Green face, top middle (W-G edge)
            s[10] == 1 &&   // Red face, top middle (W-R edge)
            s[46] == 5 &&   // Blue face, top middle (W-B edge)
            s[37] == 0      // Orange face, top middle (W-O edge)
    }

    func isWhiteLayerSolved(_ s: [UInt8]) -> Bool {
        let W: UInt8 = 3

        // Entire white face
        for i in 0..<9 { if s[i] != W { return false } }

        // Bottom row of side faces must match their center colors
        return
            s[36] == 0 && s[37] == 0 && s[38] == 0 &&  // Orange
            s[9]  == 1 && s[10] == 1 && s[11] == 1 &&  // Red
            s[18] == 4 && s[19] == 4 && s[20] == 4 &&  // Green
            s[45] == 5 && s[46] == 5 && s[47] == 5     // Blue
    }

    func isSecondLayerSolved(_ s: [UInt8]) -> Bool {
        // Middle row of side faces matches center colors
        return
        s[39] == 0 && s[40] == 0 && s[41] == 0 &&  // Orange middle row
            s[12] == 1 && s[13] == 1 && s[14] == 1 &&  // Red middle row
            s[21] == 4 && s[22] == 4 && s[23] == 4 &&  // Green middle row
            s[48] == 5 && s[49] == 5 && s[50] == 5     // Blue middle row
    }

    func isOLLCross(_ s: [UInt8]) -> Bool {
        let Y: UInt8 = 2
        // Yellow face edges (27–35)
        return
            s[28] == Y && s[30] == Y && s[32] == Y && s[34] == Y
    }

    func isSolved(_ s: [UInt8]) -> Bool {
        return s == solvedCubeState
    }

    func getCSVFileURL() -> URL? {
        let fileManager = FileManager.default
        do {
            let docsURL = try fileManager.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            let fileURL = docsURL.appendingPathComponent("cube_timings.csv")
            return fileURL
        } catch {
            print("Error getting documents directory: \(error)")
            return nil
        }
    }

    func saveSessionToCSV(_ session: SolveSession) {
        guard let fileURL = getCSVFileURL() else {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "cube_timings.csv"
            panel.allowedFileTypes = ["csv"]
            panel.begin { response in
                if response == .OK, let url = panel.url {
                    self.writeCSV(session: session, to: url)
                }
            }
            return
        }
        writeCSV(session: session, to: fileURL)
    }

    private func writeCSV(session: SolveSession, to fileURL: URL) {
        print("Saving CSV to: \(fileURL.path)")
        let fileManager = FileManager.default
        let columns = ["DateTime", "White Cross", "White Layer", "Second Layer", "OLL Cross", "Solved"]

        // Write header if file doesn't exist
        if !fileManager.fileExists(atPath: fileURL.path) {
            let header = columns.joined(separator: ",") + "\n"
            try? header.write(to: fileURL, atomically: true, encoding: .utf8)
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let nowString = formatter.string(from: Date())

        let values: [Any?] = [
            nowString,
            session.whiteCrossTime,
            session.whiteLayerTime,
            session.secondLayerTime,
            session.ollCrossTime,
            session.solvedTime
        ]

        let row = values.map { value -> String in
            if let t = value as? Double {
                return String(format: "%.3f", t)
            } else if let s = value as? String {
                return s
            } else {
                return ""
            }
        }.joined(separator: ",") + "\n"

        if let handle = try? FileHandle(forWritingTo: fileURL) {
            handle.seekToEndOfFile()
            if let data = row.data(using: .utf8) {
                handle.write(data)
            }
            handle.closeFile()
        } else {
            try? row.write(to: fileURL, atomically: true, encoding: .utf8)
        }
    }


}
extension Notification.Name {
    static let didUpdateCubeState = Notification.Name("didUpdateCubeState")
}
