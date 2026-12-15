import ActivityKit
import SwiftUI
import WidgetKit

// ロック画面と Dynamic Island に「あと何駅」を出す（BusRu4 ③）
// アプリ本体の RideSessionManager が、バス停を通るたびに内容を更新する。

@main
struct BusRuWidgetBundle: WidgetBundle {
    var body: some Widget {
        BusRideLiveActivity()
    }
}

private let busRed = Color(red: 0.72, green: 0.20, blue: 0.27)
private let busYellow = Color(red: 0.93, green: 0.58, blue: 0.10)

private func remainingText(_ n: Int) -> String {
    n <= 0 ? "到着" : "あと\(n)駅"
}

private func spokenSummary(_ context: ActivityViewContext<BusRideAttributes>) -> String {
    let s = context.state
    if s.stopsRemaining <= 0 { return "\(s.alightStopName)に着きました" }
    return "\(s.lineName)。\(s.alightStopName)まで\(remainingText(s.stopsRemaining))。次は\(s.nextStopName)。\(s.alightStopName)には\(s.alightTime)に着く予定。"
}

struct BusRideLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BusRideAttributes.self) { context in
            LockScreenRideView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.75))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(remainingText(s.stopsRemaining), systemImage: "bus.fill")
                        .font(.title3.bold())
                        .foregroundStyle(s.stopsRemaining <= 1 ? busYellow : .white)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("\(s.alightTime)着")
                            .font(.headline.monospacedDigit())
                        Text(s.alightStopName)
                            .font(.caption)
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(s.statusText.isEmpty ? "次は \(s.nextStopName)" : s.statusText)
                        .font(.subheadline)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel(spokenSummary(context))
                }
            } compactLeading: {
                Image(systemName: "bus.fill")
                    .foregroundStyle(s.stopsRemaining <= 1 ? busYellow : .white)
                    .accessibilityLabel("バス")
            } compactTrailing: {
                Text(s.stopsRemaining <= 0 ? "着" : "\(s.stopsRemaining)駅")
                    .font(.caption.bold().monospacedDigit())
                    .accessibilityLabel(remainingText(s.stopsRemaining))
            } minimal: {
                Text("\(max(s.stopsRemaining, 0))")
                    .font(.caption.bold().monospacedDigit())
                    .accessibilityLabel(remainingText(s.stopsRemaining))
            }
            .keylineTint(busRed)
        }
    }
}

private struct LockScreenRideView: View {
    let context: ActivityViewContext<BusRideAttributes>

    var body: some View {
        let s = context.state
        let soon = s.stopsRemaining <= 1
        let arrived = s.stopsRemaining <= 0
        HStack(alignment: .center, spacing: 14) {
            VStack(spacing: 2) {
                Image(systemName: arrived ? "checkmark.circle.fill" : (soon ? "bell.and.waves.left.and.right.fill" : "bus.fill"))
                    .font(.title2)
                Text(remainingText(s.stopsRemaining))
                    .font(.title2.bold())
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(soon ? busYellow : .white)
            .frame(width: 96)

            VStack(alignment: .leading, spacing: 4) {
                Text(s.lineName)
                    .font(.caption.bold())
                    .foregroundStyle(.white.opacity(0.8))
                Text(arrived ? "\(s.alightStopName)に着きました" : "次は \(s.nextStopName)")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text("\(s.alightTime)着・\(s.alightStopName)で降りる")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                if soon && !arrived {
                    Text("降車ボタンを押してください")
                        .font(.subheadline.bold())
                        .foregroundStyle(busYellow)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenSummary(context))
    }
}
