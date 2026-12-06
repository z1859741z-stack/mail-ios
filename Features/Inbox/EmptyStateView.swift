import SwiftUI

/// 空状态（TASK-014，SPEC「空状态」）：圆角玻璃图标块 + 标题 + 一行灰字，
/// 安静无动画；稍后 / 星标 / 已处理 / 搜索无结果四处复用。
/// 在 List 里直接当一行用（行分隔线和背景已处理）。
struct EmptyStateView: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 56, height: 56)
                .adaptiveGlass(in: RoundedRectangle(cornerRadius: 16))
            Text(title)
                .font(.headline)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }
}
