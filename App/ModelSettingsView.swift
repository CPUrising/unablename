import SwiftUI

struct ModelSettingsButton: View {
    @State private var showing = false

    var body: some View {
        Button("模型设置", systemImage: "gearshape") { showing = true }
            .labelStyle(.iconOnly)
            .sheet(isPresented: $showing) {
                NavigationStack { ModelSettingsView() }
            }
    }
}

private struct ModelSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var service = ModelService.chat
    @State private var testing = false

    var body: some View {
        Form {
            Picker("服务", selection: $service) {
                ForEach(ModelService.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .disabled(testing)
            ModelServiceForm(service: service, testing: $testing).id(service)
        }
        .navigationTitle("模型设置")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("关闭") { dismiss() } }
        }
    }
}

private struct ModelServiceForm: View {
    let service: ModelService
    @Binding var testing: Bool
    @State private var address = ""
    @State private var model = ""
    @State private var key = ""
    @State private var saved: ModelProfile?
    @State private var notice = ""
    @State private var clearing = false
    @State private var connection: Task<Void, Never>?
    private let store = ModelSettings.shared
    private var chat: Bool { service == .chat }

    var body: some View {
        Section {
            Text(chat ? "服务基础地址" : "完整转写接口地址").font(.caption).foregroundStyle(.secondary)
            TextField(chat ? "服务基础地址" : "完整转写接口地址", text: $address)
                .keyboardType(.URL)
            LabeledContent("模型名称") { TextField("填写模型 ID", text: $model).multilineTextAlignment(.trailing) }
            SecureField(saved == nil || saved?.address.absoluteString != address
                        ? "API 密钥" : "已保存密钥，留空沿用", text: $key)
        } header: {
            Text(chat ? "兼容 OpenAI 的对话服务" : "独立转写服务（可选）")
        } footer: {
            Text(chat ? "自动追加 /chat/completions。讲题、分句和纠错会使用此服务。读图需要模型支持图片。"
                 : "填写包含 /audio/transcriptions 或自定义路径的完整地址。转写不会使用对话密钥，本机识别无需配置。")
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .disabled(testing)

        Section {
            if chat {
                Button(testing ? "取消测试" : "测试连接") {
                    if testing { cancel() } else { test() }
                }
            }
            Button("保存配置") {
                do {
                    let value = try validated()
                    try store.save(value, for: service)
                    display(value)
                    notice = "已保存，下次请求生效。"
                } catch { notice = error.localizedDescription }
            }.disabled(testing)
            if saved != nil {
                Button("清除配置", role: .destructive) { clearing = true }.disabled(testing)
            }
            if !notice.isEmpty { Text(notice).font(.footnote).foregroundStyle(.secondary) }
        } footer: {
            Text("密钥保存在本机钥匙串。请只使用可信服务，切换前请保存当前修改。" + (chat ? "测试只发送一条固定问候语。" : ""))
        }
        .confirmationDialog("清除当前服务的地址、模型和密钥？", isPresented: $clearing, titleVisibility: .visible) {
            Button("清除配置", role: .destructive) {
                do {
                    try store.clear(service)
                    display(nil)
                    notice = "配置已清除。"
                } catch { notice = error.localizedDescription }
            }
        }
        .onAppear {
            do { display(try store.load(service)) }
            catch { notice = "无法读取配置，请解锁设备后重试。" }
        }
        .onDisappear { cancel() }
    }

    private func display(_ value: ModelProfile?) {
        saved = value
        address = value?.address.absoluteString ?? (chat ? "https://api.deepseek.com" : "")
        model = value?.model ?? ""
        key = ""
    }

    private func validated() throws -> ModelProfile {
        try ModelProfile(address: address, model: model, newKey: key, saved: saved)
    }

    private func cancel() {
        connection?.cancel()
        connection = nil
        testing = false
        notice = ""
    }

    private func test() {
        do {
            let client = OpenAICompatibleLLMClient(configuration: try validated().chat)
            testing = true
            notice = "正在测试对话服务…"
            connection = Task {
                defer { if !Task.isCancelled { testing = false } }
                do {
                    try await client.testConnection()
                    try Task.checkCancellation()
                    notice = "对话连接成功。修改后请保存配置。"
                } catch {
                    if !Task.isCancelled { notice = "连接失败，请检查网络、地址、模型和密钥。" }
                }
            }
        } catch { notice = error.localizedDescription }
    }
}
