//
//  MyWindowController.swift
//  mactimer
//
//  Created by Student on 25/11/25.
//

import Cocoa

class MyWindowController: NSWindowController {

    override func windowDidLoad() {
        super.windowDidLoad()
    
        window?.setContentSize(NSSize(width: 800, height: 720))
        window?.minSize = NSSize(width: 800, height: 720)
    }

}
