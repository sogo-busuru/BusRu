//
//  Ride.swift
//  BusRu4
//
//  「乗りかえ検索」と「降りるバス停のお知らせ（画面を消しても動く）」のしくみ。
//  ・乗りかえ検索：ダイクストラ法（いちばん早く着く行き方をさがす方法）
//  ・降車のお知らせ：バス停の順番を見て「1つ手前のバス停を過ぎたら」知らせる
//  位置情報はこの端末の中だけで使い、どこにも送りません。
//

import SwiftUI
import Combine
import CoreLocation
import UIKit
import UserNotifications
import ActivityKit

// MARK: - 🕒 時刻の計算

enum BusClock {
    /// "6:47" → 407（0時からの分）
    nonisolated static func minutes(_ text: String) -> Int {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return 0 }
        return parts[0] * 60 + parts[1]
    }

    /// 407 → "6:47"
    nonisolated static func text(_ minutes: Int) -> String {
        String(format: "%d:%02d", minutes / 60, minutes % 60)
    }

    /// いまの時刻（0時からの分）
    static func nowMinutes(_ date: Date = Date()) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}

// MARK: - 📍 バス停の位置（BUSーるの地図と、降車のお知らせで共通）

enum BusStopLocations {
    /// ※架空の町のダミーの位置です（実在のバス停ではありません）。
    static let coordinates: [String: CLLocationCoordinate2D] = [
        "西のはら": CLLocationCoordinate2D(latitude: 35.0027, longitude: 134.934),
        "川べり": CLLocationCoordinate2D(latitude: 35.0036, longitude: 134.945),
        "みなと公園": CLLocationCoordinate2D(latitude: 35.0045, longitude: 134.956),
        "市民ホール前": CLLocationCoordinate2D(latitude: 35.0045, longitude: 134.9648),
        "さくら通り": CLLocationCoordinate2D(latitude: 35.0027, longitude: 134.9824),
        "サンプル駅": CLLocationCoordinate2D(latitude: 35.0, longitude: 135.0),
        "中央バスターミナル": CLLocationCoordinate2D(latitude: 35.0027, longitude: 135.0033),
        "本町": CLLocationCoordinate2D(latitude: 35.0081, longitude: 135.0044),
        "ひかり通り": CLLocationCoordinate2D(latitude: 35.0144, longitude: 135.0066),
        "北の森": CLLocationCoordinate2D(latitude: 35.0342, longitude: 135.0088),
        "若葉台": CLLocationCoordinate2D(latitude: 35.0432, longitude: 135.0088),
        "丘の上": CLLocationCoordinate2D(latitude: 35.0576, longitude: 135.011),
        "山の手病院前": CLLocationCoordinate2D(latitude: 35.063, longitude: 135.0132),
        "花畑": CLLocationCoordinate2D(latitude: 35.0657, longitude: 135.0143),
        "テスト町役場": CLLocationCoordinate2D(latitude: 35.0738, longitude: 135.0187),
        "テスト町バスターミナル": CLLocationCoordinate2D(latitude: 35.0801, longitude: 135.0242),
        "南営業所": CLLocationCoordinate2D(latitude: 34.9676, longitude: 135.0066),
        "東みなみ": CLLocationCoordinate2D(latitude: 34.9739, longitude: 135.0099),
        "南川": CLLocationCoordinate2D(latitude: 34.9793, longitude: 134.9978),
        "みどり駅前": CLLocationCoordinate2D(latitude: 34.9856, longitude: 134.9989),
        "みどり小学校前": CLLocationCoordinate2D(latitude: 34.9892, longitude: 135.0),
        "さくら坂": CLLocationCoordinate2D(latitude: 34.9937, longitude: 135.0011),
        "商店街": CLLocationCoordinate2D(latitude: 35.0108, longitude: 135.0033),
        "市役所前": CLLocationCoordinate2D(latitude: 35.018, longitude: 135.0055),
        "お城公園": CLLocationCoordinate2D(latitude: 35.0243, longitude: 135.0154),
        "北高校前": CLLocationCoordinate2D(latitude: 35.0387, longitude: 135.0077),
        "みどり団地": CLLocationCoordinate2D(latitude: 35.0468, longitude: 135.0066)
    ]

    static func location(of stopName: String) -> CLLocation? {
        guard let c = coordinates[stopName] else { return nil }
        return CLLocation(latitude: c.latitude, longitude: c.longitude)
    }
}

// MARK: - 🚌 行き方（区間と乗りかえ）

/// 1つのバス停と、そこを通る時刻
struct RideStop: Hashable {
    let name: String
    let minutes: Int
    var time: String { BusClock.text(minutes) }
}

/// 1本のバスに乗る区間（乗るバス停〜降りるバス停）
struct RideLeg: Identifiable {
    let id = UUID()
    let lineName: String
    let direction: String
    let routeCode: String
    let platform: String?
    let stops: [RideStop]

    var board: RideStop { stops[0] }
    var alight: RideStop { stops[stops.count - 1] }
    /// 降りるまでのバス停の数（乗るバス停は数えない）
    var stopCount: Int { stops.count - 1 }
}

/// 出発地から目的地までの行き方（乗りかえがあれば区間が2つ以上）
struct RidePlan: Identifiable {
    let id = UUID()
    let legs: [RideLeg]

    var origin: String { legs[0].board.name }
    var destination: String { legs[legs.count - 1].alight.name }
    var departureMinutes: Int { legs[0].board.minutes }
    var arrivalMinutes: Int { legs[legs.count - 1].alight.minutes }
    var transferCount: Int { legs.count - 1 }
    var totalMinutes: Int { arrivalMinutes - departureMinutes }

    /// 家族に送る文
    var familyMessage: String {
        var lines = ["【バスで出かけます】",
                     "\(legs[0].board.time)に\(origin)を出るバスに乗ります。"]
        for (i, leg) in legs.enumerated() where i > 0 {
            lines.append("\(leg.board.name)で\(leg.lineName)（\(leg.board.time)発）に乗りかえます。")
        }
        lines.append("\(destination)に\(BusClock.text(arrivalMinutes))ごろ着く予定です。")
        return lines.joined(separator: "\n")
    }
}

extension BusTrip {
    /// 止まる順に並べたバス停と時刻
    var orderedStops: [RideStop] {
        stopOrder.compactMap { name in
            stopTimes[name].map { RideStop(name: name, minutes: BusClock.minutes($0)) }
        }
    }

    /// この便の from〜to の区間（通らない・順番が逆なら nil）
    func leg(from: String, to: String) -> RideLeg? {
        let seq = orderedStops
        guard let i = seq.firstIndex(where: { $0.name == from }),
              let j = seq.firstIndex(where: { $0.name == to }),
              i < j else { return nil }
        return RideLeg(lineName: lineName, direction: direction, routeCode: routeCode,
                       platform: platforms[from], stops: Array(seq[i...j]))
    }
}

// MARK: - 🔀 乗りかえ検索（ダイクストラ法）

enum TripPlanner {
    /// 乗りかえに必要な時間（分）
    static let transferMinutes = 3

    /// departAfter（分）以降に出発して、いちばん早く着く行き方をさがす。
    /// 同じ時刻に着くなら、乗りかえが少ない方を選ぶ。
    ///
    /// しくみ（ダイクストラ法）：
    /// 1. 出発地の「着ける時刻」を出発時刻にする
    /// 2. まだ決まっていないバス停のうち、いちばん早く着けるバス停を「決定」する
    /// 3. そのバス停から乗れるバスで行けるバス停の「着ける時刻」を、早くなるなら書きかえる
    /// 4. 目的地が決定するまで 2〜3 をくり返す
    static func earliest(from origin: String, to destination: String,
                         departAfter: Int, trips: [BusTrip]) -> RidePlan? {
        guard origin != destination else { return nil }
        let sequences = trips.map(\.orderedStops)

        // バス停ごとの「いちばん早く着ける時刻」と「乗りかえ回数」
        var best: [String: (arrival: Int, transfers: Int)] = [origin: (departAfter, -1)]
        // どの便に、どこから乗って着いたか（あとで行き方を組み立てるため）
        var cameFrom: [String: (trip: Int, boardAt: String)] = [:]
        var decided = Set<String>()

        while let (stop, label) = best
            .filter({ !decided.contains($0.key) })
            .min(by: { ($0.value.arrival, $0.value.transfers) < ($1.value.arrival, $1.value.transfers) }) {

            if stop == destination { break }
            decided.insert(stop)

            // 出発地ではすぐ乗れる。途中のバス停では乗りかえの時間がいる
            let readyAt = stop == origin ? label.arrival : label.arrival + transferMinutes

            for (t, seq) in sequences.enumerated() {
                // 着いたときと同じバスは、すでに先まで調べてある
                if cameFrom[stop]?.trip == t { continue }
                guard let i = seq.firstIndex(where: { $0.name == stop }),
                      seq[i].minutes >= readyAt else { continue }

                for next in seq[(i + 1)...] where !decided.contains(next.name) {
                    let candidate = (arrival: next.minutes, transfers: label.transfers + 1)
                    if let current = best[next.name],
                       (current.arrival, current.transfers) <= (candidate.arrival, candidate.transfers) {
                        continue
                    }
                    best[next.name] = candidate
                    cameFrom[next.name] = (t, stop)
                }
            }
        }

        // 目的地から出発地へさかのぼって、行き方を組み立てる
        guard cameFrom[destination] != nil else { return nil }
        var legs: [RideLeg] = []
        var current = destination
        while current != origin {
            guard let step = cameFrom[current],
                  let leg = trips[step.trip].leg(from: step.boardAt, to: current) else { return nil }
            legs.insert(leg, at: 0)
            current = step.boardAt
        }
        return RidePlan(legs: legs)
    }

    /// departAfter 以降の行き方を、早く着く順に最大 count 件
    static func plans(from origin: String, to destination: String,
                      departAfter: Int, trips: [BusTrip], count: Int = 3) -> [RidePlan] {
        var result: [RidePlan] = []
        var after = departAfter
        while result.count < count,
              let plan = earliest(from: origin, to: destination, departAfter: after, trips: trips) {
            // 同じ時刻に着くなら、あとから出る方（待ち時間が短い方）に入れかえる
            if let last = result.last, last.arrivalMinutes == plan.arrivalMinutes {
                result[result.count - 1] = plan
            } else {
                result.append(plan)
            }
            after = plan.departureMinutes + 1
        }
        return result
    }
}

extension BusTimetableRepository {
    func trips(for category: DayCategory) -> [BusTrip] {
        trips.filter { $0.dayCategory == category }
    }

    /// 選んだ便の行き方（乗りかえなし）
    func directPlan(tripID: UUID, from: String, to: String) -> RidePlan? {
        guard let trip = trips.first(where: { $0.id == tripID }),
              let leg = trip.leg(from: from, to: to) else { return nil }
        return RidePlan(legs: [leg])
    }
}

// MARK: - 📏 いまどこを走っているか（バス停の順番で判断）

struct RideProgress {
    enum Event: Equatable {
        case passed(String)          // バス停を通った
        case approaching             // 次で降りる（1つ手前を過ぎた・または近づいた）
        case arrived                 // 降りるバス停に着いた
        case maybeWrongDirection     // 降りるバス停から離れていっている
    }

    /// バス停の近くに来たとみなす距離
    static let reachRadius: CLLocationDistance = 250
    /// 1つ手前が分からなくても、この距離まで近づいたら知らせる
    static let approachDistance: CLLocationDistance = 400
    /// 着いたとみなす距離
    static let arrivedDistance: CLLocationDistance = 80
    /// いちばん近づいた時より、これだけ離れたら「反対方向かも」
    static let wrongWayMargin: CLLocationDistance = 400

    let stops: [RideStop]
    let locations: [CLLocation?]
    private(set) var currentIndex = 0
    private(set) var hasAnnouncedApproach = false
    private(set) var hasArrived = false
    private(set) var hasWarnedWrongWay = false
    private(set) var closestToAlight: CLLocationDistance = .greatestFiniteMagnitude
    private(set) var lastDistanceToAlight: CLLocationDistance?

    init(stops: [RideStop], locations: [CLLocation?]) {
        self.stops = stops
        self.locations = locations
    }

    init(leg: RideLeg) {
        self.init(stops: leg.stops, locations: leg.stops.map { BusStopLocations.location(of: $0.name) })
    }

    var alightIndex: Int { stops.count - 1 }
    var stopsRemaining: Int { max(alightIndex - currentIndex, 0) }
    var nextStop: RideStop? { currentIndex < alightIndex ? stops[currentIndex + 1] : nil }

    /// 新しい現在地を受け取って、起きたことを返す
    mutating func update(_ here: CLLocation) -> [Event] {
        guard !hasArrived else { return [] }
        var events: [Event] = []

        // 1) 先のバス停（3つ先まで）のうち、近くに来たものがあれば進める（後ろには戻らない）
        let window = (currentIndex + 1)...min(currentIndex + 3, alightIndex)
        let reached = window
            .compactMap { i -> (Int, CLLocationDistance)? in
                guard let loc = locations[i] else { return nil }
                let d = here.distance(from: loc)
                return d <= Self.reachRadius ? (i, d) : nil
            }
            .min { $0.1 < $1.1 }
        if let (i, _) = reached, i > currentIndex {
            for passed in (currentIndex + 1)...i where passed < alightIndex {
                events.append(.passed(stops[passed].name))
            }
            currentIndex = i
        }

        // 2) 降りるバス停までの距離
        let toAlight = locations[alightIndex].map { here.distance(from: $0) }
        lastDistanceToAlight = toAlight
        if let d = toAlight { closestToAlight = min(closestToAlight, d) }

        // 3) 着いた
        if let d = toAlight, d <= Self.arrivedDistance {
            if !hasAnnouncedApproach { hasAnnouncedApproach = true; events.append(.approaching) }
            hasArrived = true
            currentIndex = alightIndex
            events.append(.arrived)
            return events
        }

        // 4) 次で降りる：1つ手前を過ぎた（乗ってから1つ以上進んだとき）か、十分近づいた
        let passedOneBefore = currentIndex >= alightIndex - 1 && currentIndex > 0
        let closeEnough = (toAlight ?? .greatestFiniteMagnitude) <= Self.approachDistance
        if !hasAnnouncedApproach && (passedOneBefore || closeEnough) {
            hasAnnouncedApproach = true
            events.append(.approaching)
        }

        // 5) 反対方向かも：いちばん近づいた時より大きく離れた
        if let d = toAlight, !hasWarnedWrongWay, !hasAnnouncedApproach,
           d - closestToAlight >= Self.wrongWayMargin {
            hasWarnedWrongWay = true
            events.append(.maybeWrongDirection)
        }
        return events
    }
}

// MARK: - 🔔 通知（画面が消えていても届く）

enum RideNotifier {
    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func notify(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    /// アプリを見ているときは声と振動、見ていないときは通知で知らせる
    static func alert(title: String, body: String, spoken: String) {
        if UIApplication.shared.applicationState == .active {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            SpeechHelper.shared.speak(spoken)
        } else {
            notify(title: title, body: body)
        }
    }
}

// MARK: - 🧭 乗っている間の見守り（画面を消しても動く）

final class RideSessionManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var plan: RidePlan?
    @Published private(set) var legIndex = 0
    @Published private(set) var progress: RideProgress?
    @Published private(set) var isActive = false
    @Published private(set) var statusText = ""
    @Published private(set) var showWrongWayWarning = false

    private let manager = CLLocationManager()
    private var backgroundSession: CLBackgroundActivitySession?
    private var liveActivity: Activity<BusRideAttributes>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.activityType = .otherNavigation
        manager.pausesLocationUpdatesAutomatically = false
    }

    var currentLeg: RideLeg? {
        guard let plan, legIndex < plan.legs.count else { return nil }
        return plan.legs[legIndex]
    }

    func start(_ plan: RidePlan) {
        self.plan = plan
        legIndex = 0
        progress = RideProgress(leg: plan.legs[0])
        isActive = true
        showWrongWayWarning = false
        statusText = "見守り中：\(plan.legs[0].alight.name)が近づいたらお知らせします"

        RideNotifier.requestPermission()
        manager.requestWhenInUseAuthorization()
        // 画面を消しても、ほかのアプリを使っていても、現在地を受け取りつづける
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        backgroundSession = CLBackgroundActivitySession()
        manager.startUpdatingLocation()

        startLiveActivity()
        SpeechHelper.shared.speak("\(plan.legs[0].alight.name)が近づいたら、お知らせします。画面を消しても大丈夫です。")
    }

    func stop() {
        isActive = false
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        backgroundSession?.invalidate()
        backgroundSession = nil
        endLiveActivity()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let here = locations.last else { return }
        DispatchQueue.main.async { self.handle(here) }
    }

    func handle(_ here: CLLocation) {
        guard isActive, var p = progress, let leg = currentLeg, let plan else { return }
        let events = p.update(here)
        progress = p
        let isLastLeg = legIndex == plan.legs.count - 1

        for event in events {
            switch event {
            case .passed(let name):
                statusText = "\(name)を通りました。あと\(p.stopsRemaining)駅"
            case .approaching:
                if isLastLeg {
                    statusText = "次は\(leg.alight.name)。降車ボタンを押してください"
                    RideNotifier.alert(title: "次は\(leg.alight.name)です",
                                       body: "降車ボタンを押してください。",
                                       spoken: "まもなく\(leg.alight.name)です。降車ボタンを押してください。")
                } else {
                    let nextLeg = plan.legs[legIndex + 1]
                    statusText = "次は\(leg.alight.name)。降りて乗りかえます"
                    RideNotifier.alert(title: "次は\(leg.alight.name)です（乗りかえ）",
                                       body: "降車ボタンを押してください。\(nextLeg.board.time)発の\(nextLeg.lineName)に乗りかえます。",
                                       spoken: "まもなく\(leg.alight.name)です。降りて、\(nextLeg.board.time)発の\(nextLeg.lineName)に乗りかえます。")
                }
            case .arrived:
                if isLastLeg {
                    statusText = "\(leg.alight.name)に着きました"
                    stop()
                    return
                } else {
                    legIndex += 1
                    let nextLeg = plan.legs[legIndex]
                    progress = RideProgress(leg: nextLeg)
                    statusText = "\(nextLeg.board.time)発の\(nextLeg.lineName)（\(nextLeg.direction)）に乗りかえてください"
                }
            case .maybeWrongDirection:
                showWrongWayWarning = true
                RideNotifier.alert(title: "反対方向かもしれません",
                                   body: "\(leg.alight.name)から離れています。バスの行き先を確かめてください。",
                                   spoken: "\(leg.alight.name)から離れています。バスの行き先を確かめてください。")
            }
        }
        updateLiveActivity()
    }

    // MARK: ロック画面・ダイナミックアイランドの表示

    private var liveState: BusRideAttributes.ContentState? {
        guard let leg = currentLeg, let p = progress else { return nil }
        return .init(stopsRemaining: p.stopsRemaining,
                     nextStopName: p.nextStop?.name ?? leg.alight.name,
                     alightStopName: leg.alight.name,
                     alightTime: leg.alight.time,
                     statusText: statusText,
                     lineName: leg.lineName)
    }

    private func startLiveActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled,
              let plan, let state = liveState else { return }
        let attributes = BusRideAttributes(lineName: plan.legs[0].lineName, destinationName: plan.destination)
        liveActivity = try? Activity.request(attributes: attributes, content: .init(state: state, staleDate: nil))
    }

    private func updateLiveActivity() {
        guard let activity = liveActivity, let state = liveState else { return }
        Task { await activity.update(ActivityContent(state: state, staleDate: nil)) }
    }

    private func endLiveActivity() {
        guard let activity = liveActivity else { return }
        let state = liveState
        liveActivity = nil
        Task {
            await activity.end(state.map { ActivityContent(state: $0, staleDate: nil) }, dismissalPolicy: .after(.now + 60))
        }
    }
}
