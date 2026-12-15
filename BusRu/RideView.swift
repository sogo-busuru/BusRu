//
//  RideView.swift
//  BusRu4
//
//  「この便に乗る」画面：止まるバス停の一覧、あと何駅、降車のお知らせ、乗りかえの案内。
//

import SwiftUI

extension RideSessionManager {
    /// アプリ全体で1つ（画面を閉じても見守りを続けるため）
    static let shared = RideSessionManager()
}

struct RideView: View {
    let plan: RidePlan
    /// 今日のダイヤのときだけ、お知らせを始められる
    let canWatch: Bool

    @Environment(BusAppThemeManager.self) private var theme
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var session = RideSessionManager.shared

    private var isWatchingThisPlan: Bool {
        session.isActive && session.plan?.id == plan.id
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    summaryCard
                    if isWatchingThisPlan { statusCard }
                    ForEach(Array(plan.legs.enumerated()), id: \.element.id) { index, leg in
                        legCard(leg, index: index)
                        if index < plan.legs.count - 1 {
                            transferCard(from: leg, to: plan.legs[index + 1])
                        }
                    }
                    actionButtons
                }
                .padding(16)
            }
            .background(theme.bgColor)
            .navigationTitle("この行き方で乗る")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
    }

    // MARK: 行き方のまとめ

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("出発 \(plan.legs[0].board.time)")
                        .font(.system(size: 14 * theme.level.scale, weight: .bold))
                        .foregroundColor(theme.departureColor)
                    Text(plan.origin)
                        .font(.system(size: 20 * theme.level.scale, weight: .black))
                        .foregroundColor(theme.textColor)
                }
                Spacer()
                Image(systemName: "arrow.right")
                    .foregroundColor(theme.subTextColor)
                    .accessibilityHidden(true)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("到着 \(BusClock.text(plan.arrivalMinutes))")
                        .font(.system(size: 14 * theme.level.scale, weight: .bold))
                        .foregroundColor(theme.arrivalColor)
                    Text(plan.destination)
                        .font(.system(size: 20 * theme.level.scale, weight: .black))
                        .foregroundColor(theme.textColor)
                        .multilineTextAlignment(.trailing)
                }
            }
            Text("\(plan.totalMinutes)分・" + (plan.transferCount == 0 ? "乗りかえなし" : "乗りかえ\(plan.transferCount)回"))
                .font(.system(size: 15 * theme.level.scale, weight: .bold))
                .foregroundColor(theme.navyColor)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardColor)
        .cornerRadius(14)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(plan.legs[0].board.time)に\(plan.origin)を出発、\(BusClock.text(plan.arrivalMinutes))に\(plan.destination)に到着。\(plan.totalMinutes)分。" + (plan.transferCount == 0 ? "乗りかえなし" : "乗りかえ\(plan.transferCount)回"))
    }

    // MARK: あと何駅

    private var statusCard: some View {
        VStack(spacing: 8) {
            if let p = session.progress {
                Text("あと \(p.stopsRemaining) 駅")
                    .font(.system(size: 34 * theme.level.scale, weight: .black, design: .rounded))
                    .foregroundColor(p.stopsRemaining <= 1 ? .white : theme.textColor)
                if let next = p.nextStop {
                    Text("次は \(next.name)")
                        .font(.system(size: 18 * theme.level.scale, weight: .bold))
                        .foregroundColor(p.stopsRemaining <= 1 ? .white : theme.textColor)
                }
            }
            Text(session.statusText)
                .font(.system(size: 14 * theme.level.scale, weight: .bold))
                .foregroundColor((session.progress?.stopsRemaining ?? 9) <= 1 ? .white : theme.subTextColor)
                .multilineTextAlignment(.center)
            if session.showWrongWayWarning {
                Label("降りるバス停から離れています。バスの行き先を確かめてください", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 14 * theme.level.scale, weight: .bold))
                    .foregroundColor(.white)
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(Color.orange)
                    .cornerRadius(10)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background((session.progress?.stopsRemaining ?? 9) <= 1 ? Color.red : theme.accentYellow.opacity(0.2))
        .cornerRadius(14)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }

    // MARK: 1本のバスの区間

    private func legCard(_ leg: RideLeg, index: Int) -> some View {
        let isCurrentLeg = isWatchingThisPlan && session.legIndex == index
        let currentStop = isCurrentLeg ? (session.progress?.currentIndex ?? 0) : -1
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(leg.lineName)
                    .font(.system(size: 16 * theme.level.scale, weight: .black))
                    .foregroundColor(theme.primaryColor)
                Text(leg.routeCode)
                    .font(.system(size: 13 * theme.level.scale, weight: .bold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(theme.navyColor).foregroundColor(.white).cornerRadius(5)
                if let platform = leg.platform {
                    Text(platform)
                        .font(.system(size: 13 * theme.level.scale, weight: .bold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(theme.departureColor).foregroundColor(.white).cornerRadius(5)
                }
            }
            Text("\(leg.direction)ゆき・\(leg.stopCount)駅")
                .font(.system(size: 13 * theme.level.scale, weight: .medium))
                .foregroundColor(theme.subTextColor)

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(leg.stops.enumerated()), id: \.offset) { i, stop in
                    stopRow(stop, isBoard: i == 0, isAlight: i == leg.stops.count - 1,
                            isHere: i == currentStop, isPassed: i < currentStop)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardColor)
        .cornerRadius(14)
    }

    private func stopRow(_ stop: RideStop, isBoard: Bool, isAlight: Bool, isHere: Bool, isPassed: Bool) -> some View {
        let role = isBoard ? "乗る" : (isAlight ? "降りる" : nil)
        return HStack(spacing: 10) {
            Text(stop.time)
                .font(.system(size: 14 * theme.level.scale, weight: .bold, design: .rounded))
                .foregroundColor(isPassed ? theme.subTextColor : theme.textColor)
                .frame(width: 52 * theme.level.scale, alignment: .leading)
            ZStack {
                Circle()
                    .fill(isHere ? theme.accentYellow : (role != nil ? theme.navyColor : Color.gray.opacity(0.4)))
                    .frame(width: role != nil || isHere ? 14 : 8, height: role != nil || isHere ? 14 : 8)
                if isHere {
                    Image(systemName: "bus.fill").font(.system(size: 8)).foregroundColor(.white)
                }
            }
            .frame(width: 18)
            .accessibilityHidden(true)
            Text(stop.name)
                .font(.system(size: (role != nil ? 16 : 14) * theme.level.scale, weight: role != nil ? .black : .medium))
                .foregroundColor(isPassed ? theme.subTextColor : theme.textColor)
            if let role {
                Text(role)
                    .font(.system(size: 11 * theme.level.scale, weight: .black))
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(isBoard ? theme.departureColor : theme.arrivalColor)
                    .foregroundColor(.white).cornerRadius(4)
            }
            if isHere {
                Text("いまここ")
                    .font(.system(size: 11 * theme.level.scale, weight: .black))
                    .foregroundColor(theme.accentYellow)
            }
            Spacer()
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stop.time)、\(stop.name)" + (role.map { "、\($0)バス停" } ?? "") + (isHere ? "、いまここ" : "") + (isPassed ? "、通過済み" : ""))
    }

    private func transferCard(from leg: RideLeg, to next: RideLeg) -> some View {
        let wait = next.board.minutes - leg.alight.minutes
        return Label {
            Text("\(leg.alight.name)で乗りかえ（\(wait)分待ち）")
                .font(.system(size: 15 * theme.level.scale, weight: .bold))
        } icon: {
            Image(systemName: "arrow.triangle.swap")
        }
        .foregroundColor(theme.navyColor)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.navyColor.opacity(0.1))
        .cornerRadius(10)
    }

    // MARK: ボタン

    private var actionButtons: some View {
        VStack(spacing: 10) {
            if canWatch {
                Button {
                    if isWatchingThisPlan {
                        session.stop()
                    } else {
                        session.start(plan)
                    }
                } label: {
                    Label(isWatchingThisPlan ? "お知らせをやめる" : "降りるバス停のお知らせをはじめる",
                          systemImage: isWatchingThisPlan ? "bell.slash.fill" : "bell.badge.fill")
                        .font(.system(size: 17 * theme.level.scale, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundColor(.white)
                        .background(isWatchingThisPlan ? Color.gray : theme.accentYellow)
                        .cornerRadius(12)
                }
                .accessibilityHint("バスに乗ったら押してください。1つ手前のバス停を過ぎると知らせます")
                if !isWatchingThisPlan {
                    Text("バスに乗ったら押してください。1つ手前のバス停を過ぎたら、振動・声・通知で知らせます。画面を消しても、ポケットに入れたままでも大丈夫です。")
                        .font(.system(size: 13 * theme.level.scale))
                        .foregroundColor(theme.subTextColor)
                }
            } else {
                Text("降りるバス停のお知らせは、今日のダイヤを選んだときに使えます。")
                    .font(.system(size: 13 * theme.level.scale))
                    .foregroundColor(theme.subTextColor)
            }

            ShareLink(item: plan.familyMessage) {
                Label("この行き方を家族に知らせる", systemImage: "paperplane.fill")
                    .font(.system(size: 16 * theme.level.scale, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .foregroundColor(.white)
                    .background(theme.departureColor)
                    .cornerRadius(12)
            }
        }
    }
}

// MARK: - 乗りかえの行き方カード（時刻表画面で使う）

struct RidePlanRow: View {
    let plan: RidePlan
    @Environment(BusAppThemeManager.self) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(plan.legs[0].board.time) → \(BusClock.text(plan.arrivalMinutes))")
                    .font(.system(size: 20 * theme.level.scale, weight: .black, design: .rounded))
                    .foregroundColor(theme.textColor)
                Spacer()
                Text(plan.transferCount == 0 ? "乗りかえなし" : "乗りかえ\(plan.transferCount)回")
                    .font(.system(size: 12 * theme.level.scale, weight: .bold))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(theme.navyColor).foregroundColor(.white).cornerRadius(6)
            }
            Text(plan.legs.map { "\($0.lineName)（\($0.board.name) \($0.board.time)発）" }.joined(separator: " → "))
                .font(.system(size: 13 * theme.level.scale, weight: .medium))
                .foregroundColor(theme.subTextColor)
                .multilineTextAlignment(.leading)
            Text("\(plan.totalMinutes)分")
                .font(.system(size: 13 * theme.level.scale, weight: .bold))
                .foregroundColor(theme.primaryColor)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.cardColor)
        .cornerRadius(12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(plan.legs[0].board.time)発、\(BusClock.text(plan.arrivalMinutes))着、\(plan.totalMinutes)分、" +
                            (plan.transferCount == 0 ? "乗りかえなし" : "\(plan.legs[0].alight.name)で乗りかえ"))
        .accessibilityHint("くわしい行き方を開きます")
        .accessibilityAddTraits(.isButton)
    }
}
