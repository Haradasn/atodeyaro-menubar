import Foundation

public enum Today {
    /// 「12/28(月)」 in Tokyo time, like the web app's header.
    public static func label(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "Asia/Tokyo")
        formatter.dateFormat = "M/d(E)"
        return formatter.string(from: date)
    }
}
