import SwiftUI

struct SettingsView: View {
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        Form {
            Section("托盘") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("自动收起延迟")
                        Spacer()
                        Text(settings.collapseDelay, format: .number.precision(.fractionLength(1)))
                            .foregroundStyle(.secondary)
                        Text("秒")
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $settings.collapseDelay, in: 0.2...2.0, step: 0.1)
                }

                Toggle("托盘跟随鼠标所在显示器", isOn: $settings.followsMouseScreen)
            }

            Section("启动") {
                Toggle(
                    "登录时自动启动",
                    isOn: Binding(
                        get: { settings.launchAtLoginEnabled },
                        set: { settings.setLaunchAtLogin($0) }
                    )
                )

                if let error = settings.launchAtLoginError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("快捷键") {
                LabeledContent("显示或收起托盘") {
                    Text("⌘ ⇧ Space")
                        .font(.system(.body, design: .rounded, weight: .semibold))
                }
                Text("快捷键使用系统热键注册，不需要辅助功能权限。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("关于") {
                LabeledContent("版本", value: "1.0")
                Text("SelfDrop 只保存用户主动拖入的文件引用，不会扫描目录，也不会在清空托盘时删除磁盘文件。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 390)
        .padding(8)
    }
}
