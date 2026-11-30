import MoleKit
import SwiftUI

/// `mo slim`: terminal-only output, so preview and run both happen in the drawer.
struct SlimView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            TopBar(title: "Slim", context: "移除通用应用里的 Intel 代码") {
                Button {
                    model.run(["slim", "--dry-run"], title: "Slim 预览", mutatesSystem: false)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "eye").font(.system(size: 11))
                        Text("预览")
                    }
                }
                .buttonStyle(MoleButtonStyle())
                .disabled(model.runs.isRunning)
                .help("mo slim --dry-run：列出可瘦身的应用和可回收空间，不做改动")
                Button {
                    model.run(["slim"], title: "Slim", mutatesSystem: true)
                } label: {
                    HStack(spacing: 6) {
                        RiskDot()
                        Text("瘦身")
                    }
                }
                .buttonStyle(MoleButtonStyle(kind: .primary))
                .disabled(model.runs.isRunning)
                .help("mo slim：在执行抽屉里运行，原件移到废纸篓")
            }
            .enterOnAppear()

            VStack(alignment: .leading, spacing: 14) {
                SectionLabel(text: "How it works")
                VStack(alignment: .leading, spacing: 7) {
                    line("每个应用先在副本上瘦身，副本通过代码签名和 Gatekeeper 检查后才替换原件，原件移到废纸篓。")
                    line("应用更新后，Intel 代码会回来。")
                    line("~/.config/mole/whitelist 里的应用会被跳过。")
                }
                if let last = lastSlim {
                    HStack(spacing: 6) {
                        StatusGlyph(kind: last.glyph)
                        Text("上次：\(last.command) · \(last.startedAt) · \(last.items) 项 · \(last.size)")
                            .font(.mono(10))
                            .foregroundStyle(Tokens.muted)
                    }
                    .padding(.top, 4)
                }
                Spacer(minLength: 0)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Tokens.paper)
            .enterOnAppear(delay: 0.04)
        }
        .task { await model.history?.refreshIfStale(maxAge: .seconds(30)) }
    }

    private func line(_ text: String) -> some View {
        Text(text).font(.ui(11.5)).foregroundStyle(Tokens.ink2)
    }

    /// History lists newest first.
    private var lastSlim: HistoryReport.Session? {
        model.history?.value?.sessions.first { $0.baseCommand == "slim" }
    }
}
