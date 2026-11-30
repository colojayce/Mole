import MoleKit
import SwiftUI

struct AppsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let apps = model.apps {
            AppsContent(resource: apps)
                .task { await apps.refreshIfStale(maxAge: .seconds(300)) }
        }
    }
}

private enum AppsTab: Hashable {
    case all, app, homebrew
}

/// `mo uninstall --list` as a searchable, multi-select table. Preview and
/// uninstall run in the drawer, where mo shows its own plan and asks to confirm.
private struct AppsContent: View {
    @Environment(AppModel.self) private var model
    let resource: DataResource<[AppEntry]>
    @ViewState private var tab: AppsTab = .all
    @ViewState private var query = ""
    @ViewState private var selected: Set<String> = []
    @ViewState private var withData = false

    private static let columns = [
        GridColumn(title: "", width: 18),
        GridColumn(title: "名称"),
        GridColumn(title: "Bundle ID", width: 240),
        GridColumn(title: "来源", width: 80),
        GridColumn(title: "大小", width: 80, trailing: true),
    ]

    var body: some View {
        let apps = resource.value ?? []
        VStack(spacing: 0) {
            TopBar(title: "Apps", context: context(apps)) {
                RefreshButton(resource: resource)
                Button("预览卸载") { run(dryRun: true, apps: apps) }
                    .buttonStyle(MoleButtonStyle())
                    .disabled(chosen(apps).isEmpty || model.runs.isRunning)
                    .help("在执行抽屉里运行 mo uninstall --dry-run，不改动任何文件")
                Button { run(dryRun: false, apps: apps) } label: {
                    HStack(spacing: 6) {
                        RiskDot()
                        Text("卸载")
                    }
                }
                .buttonStyle(MoleButtonStyle(kind: .primary))
                .disabled(chosen(apps).isEmpty || model.runs.isRunning)
                .help("在执行抽屉里运行 mo uninstall；mo 会列出计划并要求确认，文件移到废纸篓")
            }
            .enterOnAppear()

            if resource.value == nil {
                ResourceStateView(resource: resource, loadingTitle: "正在读取应用列表…")
            } else {
                SummaryBand(height: Tokens.Size.summary * 0.6) {
                    VStack(alignment: .leading, spacing: 4) {
                        SectionLabel(text: "Selected")
                        BigNumber(value: "\(chosen(apps).count)", unit: "个")
                    }
                } metrics: {
                    MetricRow(label: "Installed", value: "\(apps.count)", unit: "个应用") { EmptyView() }
                    MetricRow(label: "Homebrew", value: "\(apps.filter(\.isHomebrew).count)", unit: "个 cask",
                              showsDivider: false) { EmptyView() }
                }
                .enterOnAppear(delay: 0.04)

                VStack(spacing: 0) {
                    TabBar(tabs: tabs(apps), selection: $tab) {
                        SearchField(text: $query)
                    }
                    TableHeader(columns: Self.columns)
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            let rows = visible(apps)
                            if rows.isEmpty { EmptyRow(text: query.isEmpty ? "没有应用" : "没有匹配「\(query)」的应用") }
                            ForEach(rows) { app in row(app) }
                        }
                    }
                    .background(Tokens.paper)
                    footer
                }
                .enterOnAppear(delay: 0.08)
            }
        }
        .onChange(of: resource.loadedAt) {
            // Drop selections whose app is gone (for example after an uninstall).
            let paths = Set((resource.value ?? []).map(\.path))
            selected.formIntersection(paths)
        }
    }

    // MARK: - Rows

    private func row(_ app: AppEntry) -> some View {
        let columns = Self.columns
        let passable = UninstallRequest.isPassable(app.uninstallName)
        let isOn = selected.contains(app.path)
        return Button {
            guard passable else { return }
            if isOn { selected.remove(app.path) } else { selected.insert(app.path) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 12))
                    .foregroundStyle(passable ? (isOn ? Tokens.ink : Tokens.line2) : Tokens.line)
                    .gridCell(columns[0])
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name).font(.ui(13, weight: .semibold)).foregroundStyle(Tokens.ink).lineLimit(1)
                    Text(app.path)
                        .font(.mono(10))
                        .foregroundStyle(Tokens.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .gridCell(columns[1])
                Text(app.bundleID.isEmpty ? "—" : app.bundleID)
                    .font(.mono(10.5))
                    .foregroundStyle(Tokens.ink2)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .gridCell(columns[2])
                Text(app.isHomebrew ? "Homebrew" : "App").font(.ui(11)).foregroundStyle(Tokens.ink2).gridCell(columns[3])
                Text(app.size == "--" ? "—" : app.size).font(.mono(11)).foregroundStyle(Tokens.ink).gridCell(columns[4])
            }
            .padding(.horizontal, 16)
            .frame(height: Tokens.Size.row)
            .background(isOn ? Tokens.selectedRow : Tokens.paper)
            .overlay(alignment: .bottom) { Rectangle().fill(Tokens.line.opacity(0.62)).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(passable ? app.uninstallName : "名称以 - 开头，mo 会把它当成选项，无法从这里卸载")
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Toggle(isOn: $withData) {
                Text("同时删除个人数据").font(.ui(10.5)).foregroundStyle(Tokens.ink2)
            }
            .toggleStyle(.checkbox)
            .help("传 --with-data：mo 预选全部个人数据（游戏库、虚拟机等保留项除外）。不勾时 mo 只预选该应用自己的数据。都可以在 mo 的预览里按 D 调整。")
            Spacer(minLength: 0)
            if !selected.isEmpty {
                Button("清除选择") { selected.removeAll() }
                    .buttonStyle(.plain)
                    .font(.ui(10.5))
                    .foregroundStyle(Tokens.muted)
            }
            Text("mo uninstall --list").font(.mono(10)).foregroundStyle(Tokens.faint)
        }
        .padding(.horizontal, 16)
        .frame(height: Tokens.Size.footer)
        .background(Tokens.canvas)
        .overlay(alignment: .top) { Rectangle().fill(Tokens.line).frame(height: 1) }
    }

    // MARK: - Data

    private func context(_ apps: [AppEntry]) -> String? {
        guard resource.value != nil else { return nil }
        var text = "\(apps.count) 个应用"
        if resource.error != nil { text += " · 刷新失败" }
        return text
    }

    private func tabs(_ apps: [AppEntry]) -> [TabItem<AppsTab>] {
        [
            TabItem(id: .all, title: "全部", count: "\(apps.count)"),
            TabItem(id: .app, title: "App", count: "\(apps.filter { !$0.isHomebrew }.count)"),
            TabItem(id: .homebrew, title: "Homebrew", count: "\(apps.filter(\.isHomebrew).count)"),
        ]
    }

    private func visible(_ apps: [AppEntry]) -> [AppEntry] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        return apps.filter { app in
            switch tab {
            case .all: break
            case .app: if app.isHomebrew { return false }
            case .homebrew: if !app.isHomebrew { return false }
            }
            guard !needle.isEmpty else { return true }
            return [app.name, app.bundleID, app.uninstallName].contains { $0.lowercased().contains(needle) }
        }
    }

    /// Selected rows in mo's list order, so the drawer command reads predictably.
    private func chosen(_ apps: [AppEntry]) -> [AppEntry] {
        apps.filter { selected.contains($0.path) }
    }

    private func run(dryRun: Bool, apps: [AppEntry]) {
        let names = chosen(apps).map(\.uninstallName)
        guard let request = UninstallRequest(names: names, data: withData ? .all : .own, dryRun: dryRun) else { return }
        let what = names.count == 1 ? names[0] : "\(names.count) 个应用"
        model.run(request.arguments, title: dryRun ? "预览卸载 \(what)" : "卸载 \(what)", mutatesSystem: !dryRun)
    }
}

/// Compact search box for a tab bar's tool area.
struct SearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass").font(.system(size: 10)).foregroundStyle(Tokens.muted)
            TextField("", text: $text, prompt: Text("搜索").foregroundStyle(Tokens.faint))
                .textFieldStyle(.plain)
                .font(.ui(11))
                .frame(width: 150)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 10)).foregroundStyle(Tokens.faint)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 3).fill(Tokens.canvas))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Tokens.line))
    }
}
