import SwiftUI
import UIKit

/// 收件箱底部悬浮胶囊 Tab：收件箱 / 稍后 / 星标 / 全部邮件 / 搜索。
/// 选中项有圆角高亮块，切换时高亮用 matchedGeometryEffect 滑过去；
/// 收件箱带未读数小红点；点按有轻触觉反馈。
enum InboxTab: String, CaseIterable {
    case inbox
    case deferred
    case starred
    case all
    case search

    var title: String {
        switch self {
        case .inbox: return "收件箱"
        case .deferred: return "稍后"
        case .starred: return "星标"
        case .all: return "全部邮件"
        case .search: return "搜索"
        }
    }

    var icon: String {
        switch self {
        case .inbox: return "tray"
        case .deferred: return "clock"
        case .starred: return "star"
        case .all: return "tray.full"
        case .search: return "magnifyingglass"
        }
    }
}

struct InboxTabBar: View {
    @Binding var selected: InboxTab
    var unreadCount: Int
    var namespace: Namespace.ID

    var body: some View {
        HStack(spacing: 2) {
            ForEach(InboxTab.allCases, id: \.self) { tab in
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        selected = tab
                    }
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 19))
                            .frame(width: 44, height: 44)
                        if tab == .inbox, unreadCount > 0 {
                            Text(unreadCount > 99 ? "99+" : "\(unreadCount)")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                                .background(Color.red, in: Capsule())
                                .offset(x: 6, y: -2)
                        }
                    }
                    .foregroundStyle(selected == tab ? .primary : .secondary)
                    .background {
                        if selected == tab {
                            RoundedRectangle(cornerRadius: 14)
                                .fill(Color.primary.opacity(0.10))
                                .matchedGeometryEffect(id: "tabHighlight", in: namespace)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .adaptiveGlass(in: Capsule())
        .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
    }
}
