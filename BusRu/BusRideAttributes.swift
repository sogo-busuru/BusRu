//
//  BusRideAttributes.swift
//  BusRu4
//
//  ロック画面とダイナミックアイランドに出す「あと何駅」の中身。
//  ※ウィジェット側（BusRuWidget/BusRideAttributes.swift）と同じ形にしておくこと。
//

import Foundation
import ActivityKit

nonisolated struct BusRideAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable {
        var stopsRemaining: Int
        var nextStopName: String
        var alightStopName: String
        var alightTime: String
        var statusText: String
        var lineName: String   // いま乗っている路線（乗りかえると変わる）
    }

    var lineName: String
    var destinationName: String
}
