//
//  BusRuTests.swift
//  アプリの「計算する部分」が正しく動くかを自動で確かめるテスト
//

import Foundation
import Testing
import CoreLocation
@testable import BusRu

/// "2026-12-12" のような文字から、日本時間のその日の正午を作る
private func day(_ text: String) -> Date {
    let parts = text.split(separator: "-").compactMap { Int($0) }
    var c = DateComponents()
    c.year = parts[0]; c.month = parts[1]; c.day = parts[2]; c.hour = 12
    return ServiceCalendar.japanCalendar.date(from: c)!
}

@MainActor
struct ServiceCalendarTests {
    @Test func 平日() {
        #expect(ServiceCalendar.serviceDay(for: day("2026-12-10")) == .weekday)   // 木曜
    }

    @Test func 土曜() {
        #expect(ServiceCalendar.serviceDay(for: day("2026-12-12")) == .saturday)
    }

    @Test func 日曜() {
        #expect(ServiceCalendar.serviceDay(for: day("2026-12-13")) == .sundayHoliday)
    }

    @Test func 平日の祝日は日祝ダイヤ() {
        #expect(ServiceCalendar.serviceDay(for: day("2026-11-23")) == .sundayHoliday) // 勤労感謝の日（月）
        #expect(ServiceCalendar.serviceDay(for: day("2027-01-11")) == .sundayHoliday) // 成人の日（月）
    }

    @Test func 振替休日と国民の休日() {
        #expect(ServiceCalendar.serviceDay(for: day("2026-05-06")) == .sundayHoliday) // 振替休日
        #expect(ServiceCalendar.serviceDay(for: day("2026-09-22")) == .sundayHoliday) // 国民の休日
        #expect(ServiceCalendar.serviceDay(for: day("2027-03-22")) == .sundayHoliday) // 振替休日
    }

    @Test func BUSーるの曜日ボタン番号() {
        #expect(ServiceDay.weekday.busRuIndex == 0)
        #expect(ServiceDay.saturday.busRuIndex == 1)
        #expect(ServiceDay.sundayHoliday.busRuIndex == 2)
    }
}

@MainActor
struct CoinCalculatorTests {
    @Test func 運賃250円() {
        #expect(CoinCalculator.coins(for: 250) == [
            CoinCount(value: 100, count: 2),
            CoinCount(value: 50, count: 1),
        ])
    }

    @Test func 運賃680円() {
        #expect(CoinCalculator.coins(for: 680) == [
            CoinCount(value: 500, count: 1),
            CoinCount(value: 100, count: 1),
            CoinCount(value: 50, count: 1),
            CoinCount(value: 10, count: 3),
        ])
    }

    @Test func 硬貨の合計は運賃と同じ() {
        for fare in stride(from: 10, through: 1500, by: 10) {
            let total = CoinCalculator.coins(for: fare).reduce(0) { $0 + $1.value * $1.count }
            #expect(total == fare)
        }
    }

    @Test func 読み上げの文() {
        #expect(CoinCalculator.spokenText(for: 250) == "100円玉を2枚、50円玉を1枚")
    }
}

@MainActor
struct AlightingAlertTests {
    @Test func 近づいたら1回だけ知らせる() {
        #expect(AlightingAlertManager.shouldAlert(distance: 400, alreadyAlerted: false))
        #expect(!AlightingAlertManager.shouldAlert(distance: 400, alreadyAlerted: true))
        #expect(!AlightingAlertManager.shouldAlert(distance: 1200, alreadyAlerted: false))
    }
}

@MainActor
struct TimetableTests {
    let repo = BusTimetableRepository.shared

    @Test func さくら線は平日も土日祝も見つかる() {
        let weekday = repo.searchTimetable(departure: "中央バスターミナル", destination: "テスト町バスターミナル", dayTypeIndex: 0)
        let holiday = repo.searchTimetable(departure: "中央バスターミナル", destination: "テスト町バスターミナル", dayTypeIndex: 2)
        #expect(!weekday.isEmpty)
        #expect(!holiday.isEmpty)
    }

    @Test func 出発は到着より前の時刻() {
        let slots = repo.searchTimetable(departure: "中央バスターミナル", destination: "テスト町バスターミナル", dayTypeIndex: 0)
        for dep in slots.flatMap(\.departures) {
            #expect(repo.toMinutes(dep.fullTime) < repo.toMinutes(dep.arrivalTime))
        }
    }

    @Test func みどり線の土日祝は入力待ちと表示する() {
        #expect(repo.isDataMissing(departure: "北の森", destination: "みどり団地", dayTypeIndex: 2))
        #expect(!repo.isDataMissing(departure: "北の森", destination: "みどり団地", dayTypeIndex: 0))
    }

    @Test func データがある区間は入力待ちにしない() {
        #expect(!repo.isDataMissing(departure: "中央バスターミナル", destination: "テスト町バスターミナル", dayTypeIndex: 2))
    }
}

@MainActor
struct FamilyMessageTests {
    @Test func 時刻つきの文() {
        let text = FamilyMessage.departing(from: "中央バスターミナル", to: "テスト町", fare: nil, departureTime: "10:05", arrivalTime: "10:40")
        #expect(text.contains("10:05に中央バスターミナルを出るバス"))
        #expect(text.contains("テスト町に10:40ごろ着く予定"))
    }
}

// MARK: - BusRu4：乗りかえ検索（ダイクストラ法）

@MainActor
struct TripPlannerTests {
    let repo = BusTimetableRepository.shared
    var weekday: [BusTrip] { repo.trips(for: .weekday) }

    @Test func 便ごとの停車順が時刻の順になっている() {
        for trip in repo.trips {
            let minutes = trip.orderedStops.map(\.minutes)
            #expect(minutes == minutes.sorted(), "\(trip.lineName) \(trip.direction)")
        }
    }

    @Test func すべてのバス停に位置がある() {
        for stop in repo.allStops {
            #expect(BusStopLocations.location(of: stop) != nil, "\(stop) の位置がない")
        }
    }

    @Test func 直通で行けるときは乗りかえなし() {
        let plan = TripPlanner.earliest(from: "中央バスターミナル", to: "テスト町バスターミナル", departAfter: 8 * 60, trips: weekday)
        #expect(plan != nil)
        #expect(plan?.transferCount == 0)
        #expect((plan?.departureMinutes ?? 0) >= 8 * 60)
    }

    @Test func 路線をまたぐときは乗りかえで行ける() {
        // 西のはら（さくら線だけ）→ みどり団地（みどり線だけ）
        let plan = TripPlanner.earliest(from: "西のはら", to: "みどり団地", departAfter: 8 * 60, trips: weekday)
        #expect(plan != nil)
        #expect(plan?.transferCount == 1)
        #expect(plan?.origin == "西のはら")
        #expect(plan?.destination == "みどり団地")
    }

    @Test func 乗りかえには3分以上の余裕がある() {
        let plan = TripPlanner.earliest(from: "西のはら", to: "みどり団地", departAfter: 8 * 60, trips: weekday)!
        for i in 1..<plan.legs.count {
            let wait = plan.legs[i].board.minutes - plan.legs[i - 1].alight.minutes
            #expect(wait >= TripPlanner.transferMinutes)
            #expect(plan.legs[i].board.name == plan.legs[i - 1].alight.name)
        }
    }

    @Test func 見つけた行き方がいちばん早く着く() {
        // 直通の便だけを全部しらべた結果より、遅く着くことはない
        let plan = TripPlanner.earliest(from: "中央バスターミナル", to: "テスト町バスターミナル", departAfter: 8 * 60, trips: weekday)!
        let bestDirect = weekday.compactMap { $0.leg(from: "中央バスターミナル", to: "テスト町バスターミナル") }
            .filter { $0.board.minutes >= 8 * 60 }
            .map(\.alight.minutes).min()!
        #expect(plan.arrivalMinutes <= bestDirect)
    }

    @Test func 複数の行き方は着く時刻の順() {
        let plans = TripPlanner.plans(from: "西のはら", to: "みどり団地", departAfter: 7 * 60, trips: weekday, count: 3)
        #expect(plans.count == 3)
        #expect(plans.map(\.arrivalMinutes) == plans.map(\.arrivalMinutes).sorted())
        #expect(Set(plans.map(\.arrivalMinutes)).count == plans.count)
    }

    @Test func 終バスのあとは見つからない() {
        #expect(TripPlanner.earliest(from: "中央バスターミナル", to: "テスト町バスターミナル", departAfter: 23 * 60 + 59, trips: weekday) == nil)
    }
}

// MARK: - BusRu4：いまどこを走っているか

@MainActor
struct RideProgressTests {
    // 北へまっすぐ 約1km おきに並んだ 4つのバス停（A→B→C→D、D で降りる）
    let stops = ["A", "B", "C", "D"].enumerated().map { RideStop(name: $1, minutes: 600 + $0 * 3) }
    func loc(_ km: Double) -> CLLocation { CLLocation(latitude: 35.0 + km * 0.009, longitude: 135.0) }
    var progress: RideProgress { RideProgress(stops: stops, locations: [loc(0), loc(1), loc(2), loc(3)]) }

    @Test func 乗った直後はまだ知らせない() {
        var p = progress
        #expect(p.update(loc(0)).isEmpty)
        #expect(p.stopsRemaining == 3)
    }

    @Test func 一つ手前を過ぎたら次で降りると知らせる() {
        var p = progress
        #expect(p.update(loc(1)) == [.passed("B")])
        #expect(p.stopsRemaining == 2)
        let events = p.update(loc(2))
        #expect(events.contains(.passed("C")))
        #expect(events.contains(.approaching))
        #expect(p.stopsRemaining == 1)
    }

    @Test func 知らせるのは1回だけ() {
        var p = progress
        _ = p.update(loc(1))
        _ = p.update(loc(2))
        #expect(!p.update(loc(2.3)).contains(.approaching))
    }

    @Test func 着いたら到着() {
        var p = progress
        _ = p.update(loc(2))
        #expect(p.update(loc(3)).contains(.arrived))
        #expect(p.stopsRemaining == 0)
    }

    @Test func 後ろのバス停には戻らない() {
        var p = progress
        _ = p.update(loc(2))
        _ = p.update(loc(1))
        #expect(p.currentIndex == 2)
    }

    @Test func 降りるバス停から離れたら反対方向かもと知らせる() {
        var p = progress
        _ = p.update(loc(0))
        #expect(p.update(loc(-0.5)).contains(.maybeWrongDirection))
    }

    @Test func 実際の路線データで次の駅と残りの駅数が分かる() {
        let leg = BusTimetableRepository.shared.trips(for: .weekday)
            .compactMap { $0.leg(from: "中央バスターミナル", to: "北の森") }.first!
        let p = RideProgress(leg: leg)
        #expect(p.nextStop?.name == leg.stops[1].name)
        #expect(p.stopsRemaining == leg.stopCount)
    }
}

@MainActor
struct RidePlanMessageTests {
    @Test func 乗りかえを含む家族への文() {
        let plan = TripPlanner.earliest(from: "西のはら", to: "みどり団地", departAfter: 8 * 60,
                                        trips: BusTimetableRepository.shared.trips(for: .weekday))!
        let text = plan.familyMessage
        #expect(text.contains("西のはらを出るバス"))
        #expect(text.contains("乗りかえます"))
        #expect(text.contains("みどり団地に"))
    }
}
