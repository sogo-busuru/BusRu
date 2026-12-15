//
//  Shared.swift
//  2つのアプリ（BUSーる・まちのバス案内）で共通して使う仕組み
//

import SwiftUI
import Combine
import CoreLocation
import UIKit

// MARK: - 📅 今日は「平日」「土曜」「日曜・祝日」のどれ？（自動判定）

enum ServiceDay: Equatable {
    case weekday        // 平日
    case saturday       // 土曜
    case sundayHoliday  // 日曜・祝日

    var label: String {
        switch self {
        case .weekday: return "平日"
        case .saturday: return "土曜"
        case .sundayHoliday: return "日曜・祝日"
        }
    }

    /// 平日以外（土・日・祝）のダイヤを使う日か
    var usesHolidaySchedule: Bool { self != .weekday }

    /// BUSーるの曜日ボタン（0:平日 1:土曜 2:日祝）の番号
    var busRuIndex: Int {
        switch self {
        case .weekday: return 0
        case .saturday: return 1
        case .sundayHoliday: return 2
        }
    }
}

enum ServiceCalendar {
    /// 国民の祝日・振替休日・国民の休日（内閣府の発表をもとに入力）
    /// ※ 年末年始などバス会社が独自に決める特別ダイヤは入っていません。
    /// ※ 2028年以降は、毎年ここに追加が必要です。
    static let nationalHolidays: Set<String> = [
        // 2026年
        "2026-01-01", "2026-01-12", "2026-02-11", "2026-02-23", "2026-03-20",
        "2026-04-29", "2026-05-03", "2026-05-04", "2026-05-05", "2026-05-06",
        "2026-07-20", "2026-08-11", "2026-09-21", "2026-09-22", "2026-09-23",
        "2026-10-12", "2026-11-03", "2026-11-23",
        // 2027年
        "2027-01-01", "2027-01-11", "2027-02-11", "2027-02-23", "2027-03-21",
        "2027-03-22", "2027-04-29", "2027-05-03", "2027-05-04", "2027-05-05",
        "2027-07-19", "2027-08-11", "2027-09-20", "2027-09-23", "2027-10-11",
        "2027-11-03", "2027-11-23",
    ]

    static var japanCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo") ?? .current
        return calendar
    }

    static func dateKey(_ date: Date, calendar: Calendar = japanCalendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func isNationalHoliday(_ date: Date, calendar: Calendar = japanCalendar) -> Bool {
        nationalHolidays.contains(dateKey(date, calendar: calendar))
    }

    /// その日がどのダイヤの日かを返す
    static func serviceDay(for date: Date = Date(), calendar: Calendar = japanCalendar) -> ServiceDay {
        if isNationalHoliday(date, calendar: calendar) { return .sundayHoliday }
        switch calendar.component(.weekday, from: date) {
        case 1: return .sundayHoliday   // 日曜
        case 7: return .saturday        // 土曜
        default: return .weekday
        }
    }

    /// 画面に出す「今日は〇〇なので…」の説明
    static func todayExplanation(for date: Date = Date()) -> String {
        let day = serviceDay(for: date)
        if isNationalHoliday(date) {
            return "今日は祝日なので「\(day.label)」のダイヤを自動で選んでいます"
        }
        return "今日は\(day.label)なので、自動で選んでいます"
    }
}

// MARK: - 🪙 運賃を「硬貨の枚数」にする（現金で払う人向け）

struct CoinCount: Identifiable, Equatable {
    let value: Int   // 硬貨の金額（500, 100, 50, 10）
    let count: Int   // 枚数
    var id: Int { value }
}

enum CoinCalculator {
    static let coinValues = [500, 100, 50, 10]

    /// 枚数が一番少なくなる硬貨の組み合わせ（10円未満は切り上げ）
    static func coins(for yen: Int) -> [CoinCount] {
        guard yen > 0 else { return [] }
        var rest = ((yen + 9) / 10) * 10
        var result: [CoinCount] = []
        for value in coinValues {
            let n = rest / value
            if n > 0 {
                result.append(CoinCount(value: value, count: n))
                rest -= n * value
            }
        }
        return result
    }

    /// 読み上げ用の文（例：「100円玉を2枚、50円玉を1枚」）
    static func spokenText(for yen: Int) -> String {
        coins(for: yen).map { "\($0.value)円玉を\($0.count)枚" }.joined(separator: "、")
    }
}

/// 硬貨の絵で運賃を見せる部品
struct CoinBreakdownView: View {
    let yen: Int
    var scale: CGFloat = 1.0

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("用意するお金（\(yen)円）")
                .font(.system(size: 16 * scale, weight: .bold))
            HStack(spacing: 10) {
                ForEach(CoinCalculator.coins(for: yen)) { coin in
                    HStack(spacing: 4) {
                        Text("\(coin.value)")
                            .font(.system(size: 13 * scale, weight: .black))
                            .foregroundColor(.black.opacity(0.75))
                            .frame(width: 44 * scale, height: 44 * scale)
                            .background(Circle().fill(coinColor(coin.value)))
                            .overlay(Circle().stroke(Color.black.opacity(0.25), lineWidth: 1.5))
                        Text("×\(coin.count)")
                            .font(.system(size: 20 * scale, weight: .bold))
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("用意するお金は\(yen)円。\(CoinCalculator.spokenText(for: yen))")
    }

    private func coinColor(_ value: Int) -> Color {
        switch value {
        case 500: return Color(red: 0.85, green: 0.75, blue: 0.45)
        case 100, 50: return Color(red: 0.85, green: 0.85, blue: 0.85)
        default: return Color(red: 0.80, green: 0.55, blue: 0.35)
        }
    }
}

// MARK: - 🔔 降りるバス停が近づいたらお知らせ

/// 現在地と降りるバス停の距離を見て、近づいたら知らせる（画面を消していても通知で届く）。
/// 位置情報はこの端末の中だけで使い、どこにも送りません。
final class AlightingAlertManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    /// この距離（メートル）より近づいたら知らせる
    static let alertDistance: CLLocationDistance = 500

    @Published var isWatching = false
    @Published var hasAlerted = false
    @Published var distanceMeters: Int?

    private let manager = CLLocationManager()
    private var backgroundSession: CLBackgroundActivitySession?
    private var target: CLLocation?
    private var stopName = ""

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }

    func start(stopName: String, latitude: Double, longitude: Double) {
        self.stopName = stopName
        target = CLLocation(latitude: latitude, longitude: longitude)
        hasAlerted = false
        distanceMeters = nil
        isWatching = true
        RideNotifier.requestPermission()
        manager.requestWhenInUseAuthorization()
        // 画面を消しても、現在地を受け取りつづける
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.pausesLocationUpdatesAutomatically = false
        backgroundSession = CLBackgroundActivitySession()
        manager.startUpdatingLocation()
        SpeechHelper.shared.speak("\(stopName)が近づいたら、お知らせします。画面を消しても大丈夫です。")
    }

    func stop() {
        isWatching = false
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        backgroundSession?.invalidate()
        backgroundSession = nil
    }

    /// 距離を見て、知らせるかどうかを決める（テストしやすいよう分けてあります）
    static func shouldAlert(distance: CLLocationDistance, alreadyAlerted: Bool) -> Bool {
        !alreadyAlerted && distance <= alertDistance
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let current = locations.last else { return }
        DispatchQueue.main.async {
            self.handle(current)
        }
    }

    private func handle(_ current: CLLocation) {
        guard isWatching, let target else { return }
        let distance = current.distance(from: target)
        distanceMeters = Int(distance)
        if Self.shouldAlert(distance: distance, alreadyAlerted: hasAlerted) {
            hasAlerted = true
            RideNotifier.alert(title: "まもなく\(stopName)です",
                               body: "降車ボタンを押してください。",
                               spoken: "まもなく\(stopName)です。降車ボタンを押してください。")
        }
    }
}

// MARK: - 👪 家族に知らせる文

enum FamilyMessage {
    static func departing(from departure: String, to destination: String, fare: Int?, departureTime: String? = nil, arrivalTime: String? = nil) -> String {
        var lines = ["【バスで出かけます】"]
        if let departureTime {
            lines.append("\(departureTime)に\(departure)を出るバスに乗ります。")
        } else {
            lines.append("\(departure)からバスに乗ります。")
        }
        if let arrivalTime {
            lines.append("\(destination)に\(arrivalTime)ごろ着く予定です。")
        } else {
            lines.append("行き先は\(destination)です。")
        }
        if let fare {
            lines.append("運賃は\(fare)円です。")
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - ℹ️ このアプリについて（データの出典・注意）

enum AppInfo {
    /// この公開版の時刻表は、すべて架空のダミーデータです
    static let timetableAsOf = "ダミーデータ（実在しない時刻表）"
    static let busNaviURL = URL(string: "https://example.com/")!
}

struct AboutAppView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("データの出典") {
                    Text("時刻表・運賃・のりば・バス停の位置：すべて架空のダミーデータです。実在のバス会社・バス停とは関係ありません。")
                    Text("時刻表の時点：\(AppInfo.timetableAsOf)")
                    Text("地図：Apple マップ")
                    Text("祝日：内閣府「国民の祝日」")
                }
                Section("ご注意") {
                    Text("このアプリは学校の授業で作ったもので、どのバス会社の公式アプリでもありません。")
                    Text("ダイヤ改正や道路の混雑などで、実際の時刻と違うことがあります。乗る前に、バス会社の案内も確かめてください。")
                    Text("年末年始などの特別ダイヤには対応していません。")
                    Link(destination: AppInfo.busNaviURL) {
                        Label("運行情報を見る（ダミーのリンク）", systemImage: "safari")
                    }
                }
                Section("位置情報とプライバシー") {
                    Text("現在地は「近くのバス停さがし」と「降りるバス停のお知らせ」にだけ使います。")
                    Text("現在地や検索した内容は、この端末の外に送りません。アプリはインターネットにつながなくても動きます。")
                }
            }
            .font(.system(size: 17))
            .navigationTitle("このアプリについて")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
    }
}

// MARK: - 🔠 文字の大きさ（2つのアプリで共通）

enum SharedSettings {
    static let textSizeKey = "textSizeLevel"
}
