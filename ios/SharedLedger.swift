import Foundation

enum SharedLedger {
    static let group = "group.app.wheresmymoney.personal"
    static let widgetKind = "MoneyToday"

    static func fileURL() throws -> URL {
        guard let directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else {
            throw CocoaError(.fileReadNoPermission)
        }
        return directory.appendingPathComponent("ledger-v1.json")
    }

    static func read() throws -> String? {
        do {
            return try String(contentsOf: fileURL(), encoding: .utf8)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
    }
}