import MoleKit
import SwiftUI

/// Loading and first-load failure for a `DataResource` that has no value yet.
struct ResourceStateView<Value: Sendable>: View {
    let resource: DataResource<Value>
    let loadingTitle: String

    var body: some View {
        VStack(spacing: 6) {
            if let error = resource.error, !resource.isLoading {
                StatusGlyph(kind: .failure)
                Text("读取失败").font(.ui(11.5, weight: .semibold)).foregroundStyle(Tokens.ink)
                Text(error)
                    .font(.mono(10))
                    .foregroundStyle(Tokens.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
                    .textSelection(.enabled)
                Button("重试") { Task { await resource.refresh() } }
                    .buttonStyle(MoleButtonStyle())
                    .padding(.top, 6)
            } else {
                LiveDot()
                Text(loadingTitle).font(.ui(11.5, weight: .semibold)).foregroundStyle(Tokens.ink)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Tokens.paper)
    }
}

/// 5 pt vermilion dot beside a button that changes the Mac (design doc 3).
struct RiskDot: View {
    var body: some View {
        Circle().fill(Tokens.signal).frame(width: 5, height: 5)
    }
}

/// Refresh button for a top bar; spins down to a dot while loading.
struct RefreshButton<Value: Sendable>: View {
    let resource: DataResource<Value>

    var body: some View {
        Button {
            Task { await resource.refresh() }
        } label: {
            Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .medium))
        }
        .buttonStyle(MoleButtonStyle())
        .disabled(resource.isLoading)
        .help(resource.isLoading ? "读取中…" : "刷新")
    }
}
