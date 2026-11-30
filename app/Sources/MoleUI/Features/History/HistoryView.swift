import MoleKit
import SwiftUI

struct HistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let history = model.history {
            HistoryContent(resource: history)
                .task { await history.refreshIfStale(maxAge: .seconds(30)) }
        }
    }
}

private enum HistoryTab: Hashable {
    case sessions, deletions
}

/// `mo history --json --limit 200`: session timeline and deletion ledger.
/// The AppModel refreshes it after every drawer command.
private struct HistoryContent: View {
    let resource: DataResource<HistoryReport>
    @ViewState private var tab: HistoryTab = .sessions
    /// nil shows every command.
    @ViewState private var command: String?

    var body: some View {
        let report = resource.value ?? HistoryReport(sessions: [], deletions: [])
        VStack(spacing: 0) {
            TopBar(title: "History", context: context(report)) {
                RefreshButton(resource: resource)
            }
            .enterOnAppear()

            if resource.value == nil {
                ResourceStateView(resource: resource, loadingTitle: "正在读取历史…")
            } else {
                SummaryBand(height: Tokens.Size.summary * 0.75) {
                    lead(report)
                } metrics: {
                    metrics(report)
                }
                .enterOnAppear(delay: 0.04)

                VStack(spacing: 0) {
                    TabBar(tabs: tabs(report), selection: $tab) {
                        if tab == .sessions { commandMenu(report) }
                    }
                    ScrollView {
                        switch tab {
                        case .sessions: SessionsTable(sessions: filtered(report))
                        case .deletions: DeletionsTable(deletions: report.deletions)
                        }
                    }
                    .background(Tokens.paper)
                    TableFooter(note: footerNote(report))
                }
                .enterOnAppear(delay: 0.08)
            }
        }
    }

    // MARK: - Summary

    private func totals(_ sessions: [HistoryReport.Session]) -> HistoryReport.Actions {
        var sum = HistoryReport.Actions()
        for s in sessions {
            sum.removed += s.actions.removed
            sum.trashed += s.actions.trashed
            sum.skipped += s.actions.skipped
            sum.failed += s.actions.failed
            sum.rebuilt += s.actions.rebuilt
            sum.other += s.actions.other
        }
        return sum
    }

    private func lead(_ report: HistoryReport) -> some View {
        let sum = totals(report.sessions)
        return VStack(alignment: .leading, spacing: 6) {
            SectionLabel(text: "Sessions")
            BigNumber(value: "\(report.sessions.count)", unit: "次")
            HStack(spacing: 12) {
                actionCount("移除", sum.removed)
                actionCount("废纸篓", sum.trashed)
                actionCount("跳过", sum.skipped)
                actionCount("失败", sum.failed, signal: sum.failed > 0)
                actionCount("重建", sum.rebuilt)
            }
        }
    }

    private func actionCount(_ label: String, _ value: Int, signal: Bool = false) -> some View {
        HStack(spacing: 4) {
            Text(label).font(.ui(10)).foregroundStyle(Tokens.muted)
            Text("\(value)").font(.mono(11, weight: .medium)).foregroundStyle(signal ? Tokens.signal : Tokens.ink)
        }
    }

    @ViewBuilder private func metrics(_ report: HistoryReport) -> some View {
        let latest = report.sessions.first
        let failedTasks = report.sessions.reduce(0) { $0 + $1.failedTasks }
        let deletedKB = report.deletions.reduce(0) { $0 + max($1.sizeKB, 0) }
        MetricRow(
            label: "Latest",
            value: latest?.baseCommand ?? "—",
            sub: latest.map { "\($0.isDryRun ? "预览 · " : "")\(time($0))" }
        ) { EmptyView() }
        MetricRow(
            label: "Deletions",
            value: "\(report.deletions.count)",
            unit: "条",
            sub: Format.bytes(UInt64(deletedKB) * 1024)
        ) { EmptyView() }
        MetricRow(
            label: "Failed tasks",
            value: "\(failedTasks)",
            sub: failedTasks > 0 ? "有任务失败，见会话表" : "无",
            subIsSignal: failedTasks > 0,
            showsDivider: false
        ) { EmptyView() }
    }

    // MARK: - Tabs and filter

    private func tabs(_ report: HistoryReport) -> [TabItem<HistoryTab>] {
        [
            TabItem(id: .sessions, title: "会话", count: "\(report.sessions.count)",
                    hot: report.sessions.contains { $0.glyph == .failure }),
            TabItem(id: .deletions, title: "删除明细", count: "\(report.deletions.count)"),
        ]
    }

    private func commandMenu(_ report: HistoryReport) -> some View {
        let commands = Array(Set(report.sessions.map(\.baseCommand))).sorted()
        return Menu {
            Button("全部命令") { command = nil }
            Divider()
            ForEach(commands, id: \.self) { name in
                Button(name) { command = name }
            }
        } label: {
            Text(command ?? "全部命令").font(.ui(11))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private func filtered(_ report: HistoryReport) -> [HistoryReport.Session] {
        guard let command else { return report.sessions }
        return report.sessions.filter { $0.baseCommand == command }
    }

    private func context(_ report: HistoryReport) -> String? {
        guard resource.value != nil else { return nil }
        var text = "最近 \(report.sessions.count) 次会话"
        if resource.error != nil { text += " · 刷新失败" }
        return text
    }

    private func footerNote(_ report: HistoryReport) -> String {
        tab == .sessions
            ? "mo history --json --limit 200 · 新的在前"
            : "~/Library/Logs/mole/deletions.log · 新的在前"
    }

    private func time(_ session: HistoryReport.Session) -> String {
        session.startedAt.isEmpty ? session.endedAt : session.startedAt
    }
}

// MARK: - Tables

private struct SessionsTable: View {
    let sessions: [HistoryReport.Session]

    private static let columns = [
        GridColumn(title: "", width: 10),
        GridColumn(title: "命令"),
        GridColumn(title: "开始", width: 140),
        GridColumn(title: "条目", width: 56, trailing: true),
        GridColumn(title: "大小", width: 76, trailing: true),
        GridColumn(title: "动作", width: 180),
    ]

    var body: some View {
        let columns = Self.columns
        LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
            Section {
                if sessions.isEmpty { EmptyRow(text: "还没有记录") }
                ForEach(sessions) { session in
                    DataRow {
                        StatusGlyph(kind: session.glyph).gridCell(columns[0])
                        HStack(spacing: 6) {
                            Text(session.baseCommand).font(.ui(13, weight: .semibold)).foregroundStyle(Tokens.ink)
                            if session.isDryRun {
                                Text("预览").font(.ui(10)).foregroundStyle(Tokens.muted)
                            }
                            if session.endedAt.isEmpty {
                                Text("未结束").font(.ui(10)).foregroundStyle(Tokens.signal)
                            }
                        }
                        .lineLimit(1)
                        .gridCell(columns[1])
                        Text(session.startedAt.isEmpty ? "—" : session.startedAt)
                            .font(.mono(10.5)).foregroundStyle(Tokens.ink2).gridCell(columns[2])
                        Text("\(session.items)").font(.mono(11)).gridCell(columns[3])
                        Text(session.size).font(.mono(11)).gridCell(columns[4])
                        ActionBar(actions: session.actions).gridCell(columns[5])
                    }
                }
            } header: {
                TableHeader(columns: columns)
            }
        }
    }
}

/// Proportional bar of a session's actions; failed is the only vermilion segment.
private struct ActionBar: View {
    let actions: HistoryReport.Actions

    var body: some View {
        let parts: [(Int, Color)] = [
            (actions.removed, Tokens.ink),
            (actions.trashed, Tokens.ink2),
            (actions.rebuilt, Tokens.muted),
            (actions.skipped, Tokens.line2),
            (actions.other, Tokens.track),
            (actions.failed, Tokens.signal),
        ]
        let total = max(actions.total, 1)
        HStack(spacing: 8) {
            Canvas { context, size in
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Tokens.track.opacity(0.6)))
                var x: CGFloat = 0
                for (count, color) in parts where count > 0 {
                    let width = size.width * CGFloat(count) / CGFloat(total)
                    context.fill(Path(CGRect(x: x, y: 0, width: width, height: size.height)), with: .color(color))
                    x += width
                }
            }
            .frame(width: 110, height: 5)
            .clipShape(RoundedRectangle(cornerRadius: 2))
            Text("\(actions.total)").font(.mono(10)).foregroundStyle(Tokens.muted)
        }
        .help("移除 \(actions.removed) · 废纸篓 \(actions.trashed) · 跳过 \(actions.skipped) · 失败 \(actions.failed) · 重建 \(actions.rebuilt) · 其他 \(actions.other)")
    }
}

private struct DeletionsTable: View {
    let deletions: [HistoryReport.Deletion]

    private static let columns = [
        GridColumn(title: "时间", width: 140),
        GridColumn(title: "方式", width: 64),
        GridColumn(title: "状态", width: 64),
        GridColumn(title: "大小", width: 76, trailing: true),
        GridColumn(title: "路径"),
    ]

    var body: some View {
        let columns = Self.columns
        LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
            Section {
                if deletions.isEmpty { EmptyRow(text: "还没有删除记录") }
                ForEach(deletions) { row in
                    DataRow {
                        Text(Self.shortTime(row.timestamp)).font(.mono(10.5)).foregroundStyle(Tokens.ink2).gridCell(columns[0])
                        Text(row.mode == "trash" ? "废纸篓" : row.mode).font(.ui(11)).gridCell(columns[1])
                        Text(row.status)
                            .font(.mono(10.5))
                            .foregroundStyle(row.status == "ok" || row.status == "dry-run" ? Tokens.ink2 : Tokens.signal)
                            .gridCell(columns[2])
                        Text(Format.bytes(UInt64(max(row.sizeKB, 0)) * 1024)).font(.mono(11)).gridCell(columns[3])
                        Text(row.path)
                            .font(.mono(10.5))
                            .foregroundStyle(Tokens.ink)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                            .gridCell(columns[4])
                    }
                }
            } header: {
                TableHeader(columns: columns)
            }
        }
    }

    /// `2026-11-30T10:00:30+0800` → `2026-11-30 10:00:30`.
    static func shortTime(_ iso: String) -> String {
        String(iso.prefix(19)).replacingOccurrences(of: "T", with: " ")
    }
}
