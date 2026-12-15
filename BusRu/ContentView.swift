//
//  ContentView.swift
//  最初に表示される「アプリ選択画面」
//  「BUSーる」と「まちのバス案内」のどちらを使うかを選びます。
//

import SwiftUI

// 選べるアプリの種類
enum BusAppChoice: String, CaseIterable, Identifiable {
    // 画面にはこの順番（上から）で表示されます
    case guide
    case busRu

    var id: String { rawValue }

    // ボタンに表示する名前
    var title: String {
        switch self {
        case .busRu: return "BUSーる"
        case .guide: return "まちのバス案内"
        }
    }

    // ボタンに表示する説明
    var subtitle: String {
        switch self {
        case .busRu: return "出発と到着を選んで、のりば番号と時刻をすぐ調べる"
        case .guide: return "行きたい場所を選ぶと、乗り方・運賃・時刻を順番に案内"
        }
    }

    // どんな人に向いているか（選ぶときの目安）
    var forWhom: String {
        switch self {
        case .busRu: return "いつもバスに乗る人に"
        case .guide: return "はじめて乗る人・道順を教えてほしい人に"
        }
    }

    var iconName: String {
        switch self {
        case .busRu: return "bus.fill"
        case .guide: return "map.fill"
        }
    }

    var color: Color {
        switch self {
        case .busRu: return Color(red: 0.72, green: 0.22, blue: 0.28)   // 小豆色
        case .guide: return Color(red: 0.15, green: 0.30, blue: 0.55)  // 藍色
        }
    }
}

struct ContentView: View {
    // nil のときは選択画面、選んだらそのアプリを表示
    @State private var selectedApp: BusAppChoice? = nil

    var body: some View {
        Group {
            switch selectedApp {
            case .none:
                AppSelectionView(selectedApp: $selectedApp)
            case .busRu:
                BusRuRootView()
                    .safeAreaInset(edge: .top, spacing: 0) {
                        BackToSelectionBar(selectedApp: $selectedApp)
                    }
            case .guide:
                GuideRootView()
                    .safeAreaInset(edge: .top, spacing: 0) {
                        BackToSelectionBar(selectedApp: $selectedApp)
                    }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: selectedApp)
    }
}

// MARK: - アプリ選択画面
struct AppSelectionView: View {
    @Binding var selectedApp: BusAppChoice?
    @State private var showAbout = false

    var body: some View {
        ZStack {
            Color(red: 0.97, green: 0.95, blue: 0.92).ignoresSafeArea()

            ScrollView {
                VStack(spacing: 28) {
                    VStack(spacing: 8) {
                        Image(systemName: "bus.doubledecker.fill")
                            .font(.system(size: 60))
                            .foregroundColor(Color(red: 0.72, green: 0.22, blue: 0.28))
                        Text("まちのバスアプリ")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                        Text("使いたいアプリを押してください")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 40)

                    ForEach(BusAppChoice.allCases) { choice in
                        Button {
                            selectedApp = choice
                        } label: {
                            HStack(spacing: 16) {
                                Image(systemName: choice.iconName)
                                    .font(.system(size: 36, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(width: 72, height: 72)
                                    .background(Circle().fill(choice.color))

                                VStack(alignment: .leading, spacing: 6) {
                                    Text(choice.forWhom)
                                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(choice.color))
                                    Text(choice.title)
                                        .font(.system(size: 28, weight: .bold, design: .rounded))
                                        .foregroundColor(choice.color)
                                    Text(choice.subtitle)
                                        .font(.system(size: 17, weight: .medium, design: .rounded))
                                        .foregroundColor(.primary)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(choice.color)
                            }
                            .padding(20)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 20)
                                    .fill(Color.white)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 20)
                                    .stroke(choice.color, lineWidth: 3)
                            )
                            .shadow(color: choice.color.opacity(0.25), radius: 6, x: 0, y: 4)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(choice.forWhom)。\(choice.title)。\(choice.subtitle)")
                    }

                    Button {
                        showAbout = true
                    } label: {
                        Label("このアプリについて・データの出典", systemImage: "info.circle.fill")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 40)
            }
        }
        .preferredColorScheme(.light)
        .sheet(isPresented: $showAbout) {
            AboutAppView()
        }
    }
}

// MARK: - 各アプリの上に出る「選択画面にもどる」バー
struct BackToSelectionBar: View {
    @Binding var selectedApp: BusAppChoice?

    var body: some View {
        HStack {
            Button {
                selectedApp = nil
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left")
                    Text("アプリをえらびなおす")
                }
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(Color.gray))
            }
            .buttonStyle(.plain)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(red: 0.97, green: 0.95, blue: 0.92))
    }
}

#Preview {
    ContentView()
}
