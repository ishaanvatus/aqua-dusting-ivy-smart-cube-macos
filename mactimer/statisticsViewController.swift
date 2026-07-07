import Cocoa

class statisticsViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    
    var tableView = NSTableView()
    var scrollView = NSScrollView()
    
    // Replace DateTime with "S.No"
    let columns = ["S.No", "White Cross", "White Layer", "Second Layer", "OLL Cross", "Solved"]
    var records: [[String]] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.white.cgColor
        title = "Statistics"
        
        setupTableView()
        loadCSVData()
    }
    
    func setupTableView() {
        scrollView.frame = view.bounds
        scrollView.autoresizingMask = [.width, .height]
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        
        tableView.frame = scrollView.bounds
        tableView.autoresizingMask = [.width, .height]
        tableView.delegate = self
        tableView.dataSource = self
        tableView.gridStyleMask = [.solidHorizontalGridLineMask, .solidVerticalGridLineMask]
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.headerView = NSTableHeaderView(frame: NSRect(x: 0, y: 0, width: scrollView.frame.width, height: 28))
        
        // Set up columns with proper identifiers
        for title in columns {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(title))
            column.title = title
            column.width = 120
            tableView.addTableColumn(column)
        }
        
        scrollView.documentView = tableView
        view.addSubview(scrollView)
    }
    
    // MARK: - CSV Loading
    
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
    
    func loadCSVData() {
        guard let fileURL = getCSVFileURL() else { return }

        do {
            let content = try String(contentsOf: fileURL, encoding: .utf8)
            var rows = content.components(separatedBy: "\n").filter { !$0.isEmpty }
            rows.removeFirst()
            // Skip DateTime, replace empty cells with "N/A", add serial number
            records = rows.enumerated().map { index, row in
                let columnsData = row.components(separatedBy: ",").map { $0.isEmpty ? "N/A" : $0 }
                // Exclude first column (DateTime) and prepend serial number
                var dataWithoutDate = Array(columnsData.dropFirst())
                dataWithoutDate.insert("\(index + 1)", at: 0)
                return dataWithoutDate
            }
            
            // Remove header row if present
            if !records.isEmpty {
                let header = ["DateTime"] + Array(columns.dropFirst()) // original header
                if rows[0].components(separatedBy: ",") == header {
                    records.removeFirst()
                }
            }
            
            tableView.reloadData()
        } catch {
            print("Failed to load CSV: \(error)")
        }
    }
    
    // MARK: - NSTableView DataSource & Delegate
    
    func numberOfRows(in tableView: NSTableView) -> Int {
        return records.count
    }
    
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let tableColumn = tableColumn else { return nil }
        
        // Get column index by identifier
        let colIndex = columns.firstIndex(of: tableColumn.identifier.rawValue) ?? 0
        
        var cell = tableView.makeView(withIdentifier: tableColumn.identifier, owner: self) as? NSTableCellView
        if cell == nil {
            cell = NSTableCellView()
            let textField = NSTextField()
            textField.isBordered = false
            textField.isEditable = false
            textField.backgroundColor = .clear
            textField.translatesAutoresizingMaskIntoConstraints = false
            cell?.addSubview(textField)
            cell?.textField = textField
            cell?.identifier = tableColumn.identifier
            
            NSLayoutConstraint.activate([
                textField.leadingAnchor.constraint(equalTo: cell!.leadingAnchor, constant: 2),
                textField.trailingAnchor.constraint(equalTo: cell!.trailingAnchor, constant: -2),
                textField.topAnchor.constraint(equalTo: cell!.topAnchor),
                textField.bottomAnchor.constraint(equalTo: cell!.bottomAnchor)
            ])
        }
        
        cell?.textField?.stringValue = records[row][colIndex]
        cell?.textField?.alignment = .center
        
        return cell
    }
}

