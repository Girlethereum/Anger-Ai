import SwiftUI
import PhotosUI
import UIKit
import Security

private let accent = Color(red: 0.62, green: 0.89, blue: 0.40)
private let panel = Color(red: 0.11, green: 0.13, blue: 0.14)

@main struct AngerAiApp: App {
    var body: some Scene { WindowGroup { HomeView().preferredColorScheme(.dark).tint(accent) } }
}
enum Mode: String, CaseIterable, Identifiable {
    case notebook = "В тетрадь", detail = "Подробно", short = "Ответ"
    var id: String { rawValue }
}
struct Stroke: Codable { let points: [[Double]]; let arrow: Bool; let dashed: Bool; let color: String }
struct FigureLabel: Codable { let x: Double; let y: Double; let text: String }
struct Figure: Codable { let title: String; let strokes: [Stroke]; let labels: [FigureLabel] }
struct Solution: Codable { let answer: String; let explanation: String; let check: String; let figure: Figure? }
struct Record: Codable, Identifiable { var id = UUID(); let date: Date; let question: String; let result: Solution }
struct RequestBody: Encodable { let question: String; let subject: String; let mode: String; let verify: Bool; let draw: Bool; let image: String? }
struct APIError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
private enum Secret {
    static var query: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.angerai.study", kSecAttrAccount as String: "server-access"] }
    static func read() -> String {
        var q = query; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?; guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let d = result as? Data else { return "" }
        return String(data: d, encoding: .utf8) ?? ""
    }
    static func save(_ token: String) {
        SecItemDelete(query as CFDictionary)
        guard !token.isEmpty else { return }
        var q = query; q[kSecValueData as String] = Data(token.utf8); q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
}
private func solve(endpoint: String, token: String, body: RequestBody) async throws -> Solution {
    guard let url = URL(string: endpoint.trimmingCharacters(in: .whitespacesAndNewlines)), url.scheme == "https", url.host != nil else { throw APIError(message: "Укажи HTTPS-адрес сервера в настройках.") }
    guard !token.isEmpty else { throw APIError(message: "Укажи код доступа к серверу в настройках.") }
    var req = URLRequest(url: url, timeoutInterval: 300)
    req.httpMethod = "POST"; req.setValue("application/json", forHTTPHeaderField: "Content-Type"); req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
    req.httpBody = try JSONEncoder().encode(body)
    let (data, response) = try await URLSession.shared.data(for: req)
    guard let http = response as? HTTPURLResponse else { throw APIError(message: "Нет ответа сервера.") }
    guard (200...299).contains(http.statusCode) else {
        let error = try? JSONDecoder().decode([String:String].self, from: data)
        throw APIError(message: error?["error"] ?? "Ошибка сервера: " + String(http.statusCode))
    }
    return try JSONDecoder().decode(Solution.self, from: data)
}
private func imageData(_ image: UIImage) -> Data? {
    let scale = min(1, 1800 / max(1, max(image.size.width, image.size.height)))
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let format = UIGraphicsImageRendererFormat(); format.scale = 1
    let normalized = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    for q in [0.85, 0.65, 0.45, 0.3] { if let d = normalized.jpegData(compressionQuality: q), d.count <= 1_800_000 { return d } }
    return nil
}
struct HomeView: View {
    @AppStorage("endpoint") private var endpoint = ""
    @State private var question = ""
    @State private var subject = "Авто"
    @State private var mode: Mode = .notebook
    @State private var verify = true
    @State private var draw = true
    @State private var photo: UIImage?
    @State private var item: PhotosPickerItem?
    @State private var camera = false
    @State private var settings = false
    @State private var showHistory = false
    @State private var busy = false
    @State private var error: String?
    @State private var result: Solution?
    @State private var history: [Record] = []
    @FocusState private var focused: Bool
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack { Image(systemName: "sparkle").font(.system(size: 28, weight: .bold)).foregroundStyle(accent); Spacer(); Button { showHistory = true } label: { Image(systemName: "clock.arrow.circlepath").font(.title2) }; Button { settings = true } label: { Image(systemName: "gearshape").font(.title2) } }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("ANGER / AI").font(.system(size: 39, weight: .black, design: .monospaced)).tracking(-2)
                        Text("Твой учебный помощник").font(.subheadline).foregroundStyle(.secondary)
                    }
                    HStack { Text("10 КЛАСС"); Spacer(); Label(endpoint.isEmpty ? "Нужна настройка" : "Сервер указан", systemImage: endpoint.isEmpty ? "exclamationmark.circle" : "network") }.font(.caption.monospaced()).foregroundStyle(accent)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("01 / ЗАДАНИЕ").font(.caption.bold()).foregroundStyle(accent)
                        if let photo { ZStack(alignment: .topTrailing) { Image(uiImage: photo).resizable().scaledToFit().frame(maxHeight: 230).frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 12)); Button { self.photo = nil; item = nil } label: { Image(systemName: "xmark.circle.fill").font(.title).padding(8).foregroundStyle(.white) } } }
                        HStack(spacing: 10) {
                            Button { if UIImagePickerController.isSourceTypeAvailable(.camera) { camera = true } else { error = "Камера недоступна." } } label: { Label("Камера", systemImage: "camera.fill").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                            PhotosPicker(selection: $item, matching: .images) { Label("Фото", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                        }
                        ZStack(alignment: .topLeading) { if question.isEmpty { Text("Напиши задание или прикрепи фото…").foregroundStyle(.secondary).padding(.top, 8).padding(.leading, 5) }; TextEditor(text: $question).scrollContentBackground(.hidden).frame(minHeight: 90).focused($focused) }
                        Picker("Предмет", selection: $subject) { ForEach(["Авто", "Математика", "Физика", "Химия", "Русский", "Биология", "История", "Английский"], id: \.self) { Text($0) } }
                    }.padding(16).background(panel, in: RoundedRectangle(cornerRadius: 20))
                    VStack(alignment: .leading, spacing: 12) {
                        Text("02 / РЕЖИМ").font(.caption.bold()).foregroundStyle(accent)
                        Picker("Режим", selection: $mode) { ForEach(Mode.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                        Toggle("Повторная проверка ИИ", isOn: $verify)
                        Toggle("Графики и чертежи", isOn: $draw)
                    }.padding(16).background(panel, in: RoundedRectangle(cornerRadius: 20))
                    Button { start() } label: { HStack { if busy { ProgressView().tint(.black) } else { Image(systemName: "sparkles") }; Text(busy ? "Решаю задание…" : "Решить задание").fontWeight(.bold); Spacer(); Image(systemName: "arrow.up.right") }.padding(17).foregroundStyle(.black).background(accent, in: RoundedRectangle(cornerRadius: 16)) }.disabled(busy || (question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && photo == nil))
                    if let error { Text(error).font(.subheadline).foregroundStyle(.orange).textSelection(.enabled) }
                    if let result { SolutionView(result: result) }
                    Text("ИИ может ошибаться. Проверяй условие и вычисления.").font(.caption).foregroundStyle(.secondary)
                }.padding(20)
            }.background(Color.black).scrollDismissesKeyboard(.interactively).toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $settings) { SettingsView(endpoint: $endpoint) }
            .sheet(isPresented: $camera) { CameraView { if let image = $0 { photo = image }; camera = false } }
            .sheet(isPresented: $showHistory) { NavigationStack { List { ForEach(history) { record in NavigationLink { ScrollView { SolutionView(result: record.result).padding() } } label: { VStack(alignment: .leading) { Text(record.question).lineLimit(2); Text(record.date.formatted()).font(.caption).foregroundStyle(.secondary) } } }.onDelete { history.remove(atOffsets: $0); saveHistory() } }.navigationTitle("История").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { showHistory = false } } } } }
            .onChange(of: item) { _, value in Task { if let data = try? await value?.loadTransferable(type: Data.self), let image = UIImage(data: data) { photo = image } else if value != nil { error = "Не удалось открыть фото." } } }
            .onAppear { if let data = UserDefaults.standard.data(forKey: "history"), let records = try? JSONDecoder().decode([Record].self, from: data) { history = records } }
        }
    }
    private func saveHistory() { if let data = try? JSONEncoder().encode(Array(history.prefix(100))) { UserDefaults.standard.set(data, forKey: "history") } }
    private func start() {
        focused = false; error = nil; result = nil
        if endpoint.isEmpty || Secret.read().isEmpty { settings = true; return }
        let image = photo.flatMap(imageData)
        if photo != nil && image == nil { error = "Фото слишком большое. Попробуй другое."; return }
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = RequestBody(question: text, subject: subject, mode: mode.rawValue, verify: verify, draw: draw, image: image?.base64EncodedString())
        busy = true
        Task { defer { busy = false }; do { let response = try await solve(endpoint: endpoint, token: Secret.read(), body: request); result = response; history.insert(Record(date: Date(), question: text.isEmpty ? "Задание с фото" : text, result: response), at: 0); saveHistory() } catch { self.error = error.localizedDescription } }
    }
}
struct SettingsView: View {
    @Binding var endpoint: String
    @State private var address = ""
    @State private var token = ""
    @Environment(\.dismiss) private var dismiss
    var body: some View { NavigationStack { Form { Section { TextField("https://…/api/solve", text: $address).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled(); SecureField("Код доступа к серверу", text: $token).textInputAutocapitalization(.never) } header: { Text("Подключение ИИ") } footer: { Text("Адрес и код личного сервера. Ключ OpenAI хранится только на сервере. Фотографии отправляются на сервер для обработки.") }; Section { Button("Сохранить") { endpoint = address.trimmingCharacters(in: .whitespacesAndNewlines); Secret.save(token.trimmingCharacters(in: .whitespacesAndNewlines)); dismiss() } } }.navigationTitle("Настройки").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }.onAppear { address = endpoint; token = Secret.read() } } }
}
struct SolutionView: View {
    let result: Solution
    var body: some View { VStack(alignment: .leading, spacing: 15) {
        Text("03 / РЕШЕНИЕ").font(.caption.bold()).foregroundStyle(accent)
        if !result.explanation.isEmpty { Text(result.explanation).textSelection(.enabled) }
        if let figure = result.figure { FigureView(figure: figure) }
        Text("ОТВЕТ").font(.caption.bold()).foregroundStyle(accent)
        Text(result.answer).font(.title3.bold()).textSelection(.enabled)
        if !result.check.isEmpty { Label("Проверка", systemImage: "checkmark.shield").font(.caption.bold()).foregroundStyle(accent); Text(result.check).font(.subheadline).textSelection(.enabled) }
        Button { UIPasteboard.general.string = [result.explanation, "Ответ: " + result.answer, result.check].filter { !$0.isEmpty }.joined(separator: "\n\n") } label: { Label("Копировать решение", systemImage: "doc.on.doc") }.buttonStyle(.bordered)
    }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(panel, in: RoundedRectangle(cornerRadius: 20)) }
}
struct FigureView: View {
    let figure: Figure
    var body: some View { VStack(alignment: .leading) {
        Text(figure.title).font(.caption.bold())
        Canvas { context, size in
            func point(_ p: [Double]) -> CGPoint { CGPoint(x: CGFloat(p[0]) * size.width, y: CGFloat(p[1]) * size.height) }
            for stroke in figure.strokes {
                let points = stroke.points.filter { $0.count == 2 && $0.allSatisfy { $0.isFinite && (0...1).contains($0) } }.map(point)
                guard let first = points.first, points.count > 1 else { continue }
                let color: Color = stroke.color == "red" ? .red : stroke.color == "blue" ? .blue : stroke.color == "green" ? Color(red: 0.1, green: 0.5, blue: 0.15) : .black
                var path = Path(); path.move(to: first); for p in points.dropFirst() { path.addLine(to: p) }
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: stroke.dashed ? [5, 5] : []))
                if stroke.arrow, let tip = points.last { let from = points[points.count-2]; let angle = atan2(tip.y-from.y, tip.x-from.x); var head = Path(); head.move(to: CGPoint(x: tip.x-10*cos(angle-0.45), y: tip.y-10*sin(angle-0.45))); head.addLine(to: tip); head.addLine(to: CGPoint(x: tip.x-10*cos(angle+0.45), y: tip.y-10*sin(angle+0.45))); context.stroke(head, with: .color(color), lineWidth: 2) }
            }
            for label in figure.labels where label.x.isFinite && label.y.isFinite { context.draw(Text(label.text).font(.system(size: 12, weight: .semibold)).foregroundColor(.black), at: CGPoint(x: CGFloat(label.x) * size.width, y: CGFloat(label.y) * size.height)) }
        }.aspectRatio(1.2, contentMode: .fit).padding(10).background(.white, in: RoundedRectangle(cornerRadius: 10))
    } }
}
struct CameraView: UIViewControllerRepresentable {
    var onPhoto: (UIImage?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIImagePickerController { let controller = UIImagePickerController(); controller.sourceType = .camera; controller.delegate = context.coordinator; return controller }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraView; init(_ parent: CameraView) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) { parent.onPhoto(info[.originalImage] as? UIImage) }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.onPhoto(nil) }
    }
}
