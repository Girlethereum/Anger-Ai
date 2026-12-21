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
        let drawingGuide = """
        Дополнительные требования к оформлению ответа:
        Пиши по-русски, на уровне 10 класса. В режиме «В тетрадь» оформляй физику: Дано, Найти, СИ (если нужно), Решение, Ответ. Формулы и подстановки записывай отдельными строками; единицы измерения обязательны. Не дублируй итог в explanation: итог отдельно в answer. Не используй Markdown, LaTeX-команды или таблицы с вертикальными чертами: только обычный текст, Unicode (x², Δ, √, ≤, м/с²).
        Если рисунок нужен и включён, обязательно заполни figure. Для задач на динамику изобрази тело, опору, наклон, нить и другие существенные детали по условию. Покажи ВСЕ реально действующие на выбранное тело силы отдельными векторами со стрелками и подписями: mg вниз вертикально, N перпендикулярно поверхности от неё, Fтр против относительного скольжения или его тенденции, T вдоль нити от тела, Fупр в направлении восстановления, F_A вверх в жидкости/газе, приложенная сила по условию. Показывай только силы, которые действительно есть; не добавляй фиктивные силы или силы, действующие на другое тело. Не называй скорость и ускорение силами; оси и a обозначай отдельно. На наклонной плоскости укажи α и оси, если нужны для проекций. Векторы должны начинаться у тела, подписи рядом с концами стрелок, не пересекаться. Оставляй поля 0,08...0,92 для подписей.
        Для графиков: оси x и y, начало O, единичные деления, подписи функций, характерные точки, корректные ветви и асимптоты пунктиром. Учитывай область определения. Не соединяй разные ветви через разрыв. Координаты figure нормированы в пределах 0...1, ось y изображения направлена вниз. Используй достаточное число точек для плавной кривой.
        """
        let enriched = (text.isEmpty ? "Реши задание на приложенной фотографии." : text) + "\n\n" + drawingGuide
        let request = RequestBody(question: enriched, subject: subject, mode: mode.rawValue, verify: verify, draw: draw, image: image?.base64EncodedString())
        busy = true
        Task { defer { busy = false }; do { let response = try await solve(endpoint: endpoint, token: Secret.read(), body: request); result = response; history.insert(Record(date: Date(), question: text.isEmpty ? "Задание с фото" : text, result: response), at: 0); saveHistory() } catch { self.error = error.localizedDescription } }
    }
}
struct SettingsView: View {
    @Binding var endpoint: String
    @State private var address = ""
    @State private var token = ""
    @Environment(\.dismiss) private var dismiss
    var body: some View { NavigationStack { Form { Section { TextField("https://…/api/solve", text: $address).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled(); SecureField("Код доступа к серверу", text: $token).textInputAutocapitalization(.never) } header: { Text("Подключение ИИ") } footer: { Text("Адрес и код личного сервера. Ключ провайдера ИИ хранится только на сервере. Фотографии отправляются на сервер для обработки.") }; Section("Приложение") { NavigationLink { UpdateCenter() } label: { Label("Загрузить обновление", systemImage: "arrow.down.circle") } }; Section { Button("Сохранить") { endpoint = address.trimmingCharacters(in: .whitespacesAndNewlines); Secret.save(token.trimmingCharacters(in: .whitespacesAndNewlines)); dismiss() } } }.navigationTitle("Настройки").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }.onAppear { address = endpoint; token = Secret.read() } } }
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
        NotebookPreview(result: result)
        Button { UIPasteboard.general.string = [result.explanation, "Ответ: " + result.answer, result.check].filter { !$0.isEmpty }.joined(separator: "\n\n") } label: { Label("Копировать решение", systemImage: "doc.on.doc") }.buttonStyle(.bordered)
    }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(panel, in: RoundedRectangle(cornerRadius: 20)) }
}
struct FigureView: View {
    let figure: Figure
    var body: some View { VStack(alignment: .leading) {
        Text(figure.title).font(.caption.bold())
        Canvas { context, size in
            var grid = Path()
            for x in stride(from: CGFloat(0), through: size.width, by: CGFloat(12)) { grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: size.height)) }
            for y in stride(from: CGFloat(0), through: size.height, by: CGFloat(12)) { grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y)) }
            context.stroke(grid, with: .color(Color(red: 0.79, green: 0.87, blue: 0.94)), lineWidth: 0.55)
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


// MARK: - Local notebook export (no image generation API or extra inference)
private enum NotebookElement {
    case line(String)
    case figure(Figure)
    var height: CGFloat {
        switch self { case .line: return 50; case .figure: return 690 }
    }
}
private enum NotebookRenderer {
    static let pageWidth: CGFloat = 1200
    static let pageHeight: CGFloat = 1600
    static let left: CGFloat = 100
    static let right: CGFloat = 56
    static let top: CGFloat = 130
    static let bottom: CGFloat = 1500
    static let ink = UIColor(red: 0.09, green: 0.19, blue: 0.43, alpha: 1)
    static let font = UIFont.systemFont(ofSize: 34, weight: .regular)
    static let bold = UIFont.systemFont(ofSize: 36, weight: .semibold)
    static func lines(_ string: String) -> [NotebookElement] {
        let cleaned = string.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").replacingOccurrences(of: "**", with: "")
        let maxWidth = pageWidth - left - right - 8
        var rows: [NotebookElement] = []
        for raw in cleaned.components(separatedBy: "\n") {
            if raw.isEmpty { rows.append(.line("")); continue }
            var line = ""
            func fits(_ x: String) -> Bool { (x as NSString).size(withAttributes: [.font: bold]).width <= maxWidth }
            for word in raw.split(separator: " ", omittingEmptySubsequences: true) {
                let w = String(word)
                let candidate = line.isEmpty ? w : line + " " + w
                if fits(candidate) { line = candidate; continue }
                if !line.isEmpty { rows.append(.line(line)); line = "" }
                if fits(w) { line = w; continue }
                for ch in w {
                    let part = line + String(ch)
                    if !fits(part) && !line.isEmpty { rows.append(.line(line)); line = String(ch) } else { line = part }
                }
            }
            if !line.isEmpty { rows.append(.line(line)) }
        }
        return rows
    }
    static func render(_ result: Solution) -> [UIImage] {
        var elements = lines(result.explanation.trimmingCharacters(in: .whitespacesAndNewlines))
        if result.explanation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { elements = [] }
        if let fig = result.figure {
            let at = elements.firstIndex { element in
                if case let .line(text) = element { return text.lowercased().trimmingCharacters(in: .whitespaces).hasPrefix("решение") }
                return false
            } ?? elements.count
            elements.insert(.figure(fig), at: at)
        }
        elements.append(.line(""))
        let answer = result.answer.trimmingCharacters(in: .whitespacesAndNewlines)
        elements += lines(answer.lowercased().hasPrefix("ответ:") ? answer : "Ответ: " + answer)
        var pages: [[NotebookElement]] = [[]]
        var cursor = top
        for element in elements {
            if cursor + element.height > bottom && !pages[pages.count-1].isEmpty {
                pages.append([]); cursor = top
            }
            pages[pages.count-1].append(element); cursor += element.height
        }
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: pageWidth, height: pageHeight), format: format)
        return pages.enumerated().map { index, page in
            renderer.image { output in
                let cg = output.cgContext
                UIColor(red: 0.99, green: 0.99, blue: 0.965, alpha: 1).setFill()
                cg.fill(CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight))
                cg.setStrokeColor(UIColor(red: 0.77, green: 0.86, blue: 0.94, alpha: 1).cgColor)
                cg.setLineWidth(1)
                for x in stride(from: CGFloat(0), through: pageWidth, by: CGFloat(25)) { cg.move(to: CGPoint(x: x, y: 0)); cg.addLine(to: CGPoint(x: x, y: pageHeight)) }
                for y in stride(from: CGFloat(0), through: pageHeight, by: CGFloat(25)) { cg.move(to: CGPoint(x: 0, y: y)); cg.addLine(to: CGPoint(x: pageWidth, y: y)) }
                cg.strokePath()
                cg.setStrokeColor(UIColor(red: 0.89, green: 0.46, blue: 0.49, alpha: 0.8).cgColor)
                cg.setLineWidth(2); cg.move(to: CGPoint(x: 75, y: 0)); cg.addLine(to: CGPoint(x: 75, y: pageHeight)); cg.strokePath()
                write("Решение задания", at: CGPoint(x: left, y: 52), font: bold, color: ink)
                let number = "\(index+1) / \(pages.count)"
                let numberWidth = (number as NSString).size(withAttributes: [.font: font]).width
                write(number, at: CGPoint(x: pageWidth - right - numberWidth, y: 54), font: font, color: ink)
                var y = top
                for element in page {
                    switch element {
                    case let .line(t):
                        let lower = t.lowercased()
                        let heading = ["дано", "найти", "си:", "решение", "ответ"].contains { lower.hasPrefix($0) }
                        write(t, at: CGPoint(x: left, y: y), font: heading ? bold : font, color: ink)
                    case let .figure(f):
                        drawFigure(f, at: y, context: cg)
                    }
                    y += element.height
                }
            }
        }
    }
    static func write(_ text: String, at point: CGPoint, font: UIFont, color: UIColor) {
        (text as NSString).draw(at: point, withAttributes: [.font: font, .foregroundColor: color])
    }
    static func drawFigure(_ figure: Figure, at y: CGFloat, context cg: CGContext) {
        let title = figure.title.isEmpty ? "Рисунок" : figure.title
        (title as NSString).draw(with: CGRect(x: left, y: y+4, width: pageWidth-left-right, height: 75), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: [.font: bold, .foregroundColor: ink], context: nil)
        let rect = CGRect(x: left+140, y: y+80, width: 720, height: 600)
        func position(_ p: [Double]) -> CGPoint {
            CGPoint(x: rect.minX + CGFloat(p[0])*rect.width, y: rect.minY + CGFloat(p[1])*rect.height)
        }
        func color(_ name: String) -> UIColor {
            switch name { case "red": return UIColor(red: 0.65, green: 0.13, blue: 0.18, alpha: 1); case "green": return UIColor(red: 0.08, green: 0.35, blue: 0.21, alpha: 1); default: return ink }
        }
        cg.saveGState()
        cg.setLineCap(.round); cg.setLineJoin(.round)
        for stroke in figure.strokes {
            let pts = stroke.points.filter { $0.count == 2 && $0.allSatisfy { $0.isFinite && (0...1).contains($0) } }.map(position)
            guard let first = pts.first, let tip = pts.last, pts.count > 1 else { continue }
            cg.setStrokeColor(color(stroke.color).cgColor); cg.setLineWidth(3.8)
            cg.setLineDash(phase: 0, lengths: stroke.dashed ? [12, 9] : [])
            cg.beginPath(); cg.move(to: first); for p in pts.dropFirst() { cg.addLine(to: p) }; cg.strokePath()
            if stroke.arrow {
                let from = pts[pts.count-2]; let angle = atan2(tip.y-from.y, tip.x-from.x)
                if hypot(tip.x-from.x, tip.y-from.y) > 0.1 {
                    cg.setLineDash(phase: 0, lengths: [])
                    cg.beginPath(); cg.move(to: CGPoint(x: tip.x-20*cos(angle-0.44), y: tip.y-20*sin(angle-0.44))); cg.addLine(to: tip); cg.addLine(to: CGPoint(x: tip.x-20*cos(angle+0.44), y: tip.y-20*sin(angle+0.44))); cg.strokePath()
                }
            }
        }
        cg.restoreGState()
        let labelFont = UIFont.systemFont(ofSize: 28, weight: .semibold)
        for label in figure.labels where label.x.isFinite && label.y.isFinite && (0...1).contains(label.x) && (0...1).contains(label.y) {
            let p = position([label.x, label.y])
            let text = String(label.text.prefix(90))
            let size = (text as NSString).size(withAttributes: [.font: labelFont])
            let x = min(max(left, p.x - size.width/2), max(left, pageWidth-right-size.width))
            let labelY = min(max(y+78, p.y-size.height/2), y+686-size.height)
            write(text, at: CGPoint(x: x, y: labelY), font: labelFont, color: ink)
        }
    }
}
struct NotebookPreview: View {
    let result: Solution
    @State private var images: [UIImage] = []
    @State private var sharing = false
    @State private var expanded = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Label("Лист в клетку", systemImage: "square.grid.3x3.square").font(.headline); Spacer(); if !images.isEmpty { Text("\(images.count) стр.").font(.caption).foregroundStyle(.secondary) } }
            if let first = images.first {
                Button { expanded = true } label: {
                    Image(uiImage: first).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(alignment: .bottomTrailing) { Image(systemName: "arrow.up.left.and.arrow.down.right").padding(10).background(.black.opacity(0.7), in: Circle()).padding(8).foregroundStyle(.white) }
                }.buttonStyle(.plain)
                HStack {
                    Button { expanded = true } label: { Label("Открыть", systemImage: "magnifyingglass").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                    Button { sharing = true } label: { Label("Сохранить фото", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent)
                }
                Text("PNG · готовые страницы · без дополнительного запроса к ИИ").font(.caption2).foregroundStyle(.secondary)
            } else {
                ProgressView("Создаю страницы…")
            }
        }
        .onAppear { if images.isEmpty { images = NotebookRenderer.render(result) } }
        .sheet(isPresented: $sharing) { NotebookShare(items: images.map { $0 as Any }) }
        .fullScreenCover(isPresented: $expanded) {
            NavigationStack {
                ScrollView([.vertical, .horizontal]) {
                    VStack(spacing: 18) {
                        ForEach(Array(images.enumerated()), id: \.offset) { entry in
                            Image(uiImage: entry.element).resizable().scaledToFit().frame(width: 720)
                        }
                    }.padding(16)
                }.background(Color.black).navigationTitle("Листы в клетку").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { expanded = false } } }
            }
        }
    }
}
struct NotebookShare: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}


// MARK: - Public release updates; unsigned IPA is handed to the system share sheet.
private struct AppRelease: Decodable {
    let tag_name: String
    let name: String?
    let assets: [Asset]
    struct Asset: Decodable {
        let name: String
        let browser_download_url: URL
        let size: Int
    }
    var build: Int? {
        guard tag_name.hasPrefix("build-") else { return nil }
        return Int(tag_name.dropFirst(6))
    }
}
struct UpdateCenter: View {
    @State private var release: AppRelease?
    @State private var busy = false
    @State private var message = "Проверь, доступна ли новая версия."
    @State private var file: URL?
    @State private var share = false
    @State private var downloaded = false
    private let owner = "Girlethereum"
    private let repo = "Anger-Ai"
    private var currentBuild: Int {
        Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0") ?? 0
    }
    private var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }
    private var hasUpdate: Bool {
        guard let build = release?.build else { return false }
        return build > currentBuild
    }
    var body: some View {
        Form {
            Section("Текущая версия") {
                LabeledContent("Версия", value: currentVersion)
                LabeledContent("Сборка", value: String(currentBuild))
            }
            Section("Обновления") {
                Text(message).foregroundStyle(.secondary)
                if busy { ProgressView() }
                Button { Task { await check() } } label: { Label("Проверить обновления", systemImage: "arrow.clockwise") }.disabled(busy)
                if hasUpdate {
                    Button { Task { await download() } } label: { Label("Загрузить обновление", systemImage: "arrow.down.circle.fill") }.disabled(busy)
                }
                if downloaded && file != nil {
                    Button { share = true } label: { Label("Открыть IPA в ESign", systemImage: "square.and.arrow.up") }
                }
            }
            Section {
                Text("Anger Ai загружает IPA только из официального репозитория проекта. iOS требует подписать его в ESign и установить вручную. Используй тот же сертификат и идентификатор приложения; перед обновлением не удаляй старую версию, чтобы не потерять историю.")
                    .font(.footnote).foregroundStyle(.secondary)
                Link("Все опубликованные версии", destination: URL(string: "https://github.com/Girlethereum/Anger-Ai/releases")!)
            }
        }
        .navigationTitle("Обновления")
        .task { if release == nil && !busy { await check() } }
        .sheet(isPresented: $share) { if let file { NotebookShare(items: [file]) } }
    }
    @MainActor private func check() async {
        guard !busy else { return }
        busy = true; defer { busy = false }
        message = "Проверяю GitHub…"; release = nil
        do {
            let url = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/releases/latest")!
            var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
            req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            req.setValue("AngerAi-iOS", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse else { throw APIError(message: "Нет ответа GitHub.") }
            if http.statusCode == 404 { message = "Опубликованных обновлений пока нет."; return }
            guard http.statusCode == 200 else { throw APIError(message: "GitHub: HTTP \(http.statusCode)") }
            let candidate = try JSONDecoder().decode(AppRelease.self, from: data)
            guard let build = candidate.build, candidate.assets.contains(where: { $0.name == "Anger-Ai.ipa" && trusted($0.browser_download_url, tag: candidate.tag_name) && $0.size > 0 }) else {
                throw APIError(message: "В выпуске нет корректного IPA.")
            }
            release = candidate
            message = build > currentBuild ? "Доступно обновление: \(candidate.name ?? candidate.tag_name)." : "Установлена актуальная версия."
        } catch { message = error.localizedDescription }
    }
    private func trusted(_ url: URL, tag: String) -> Bool {
        url.scheme == "https" && url.host == "github.com" && url.path == "/\(owner)/\(repo)/releases/download/\(tag)/Anger-Ai.ipa"
    }
    @MainActor private func download() async {
        guard !busy, hasUpdate, let release, let asset = release.assets.first(where: { $0.name == "Anger-Ai.ipa" && trusted($0.browser_download_url, tag: release.tag_name) }) else { return }
        busy = true; defer { busy = false }; downloaded = false; file = nil
        message = "Скачиваю IPA…"
        do {
            let (temp, response) = try await URLSession.shared.download(from: asset.browser_download_url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw APIError(message: "Не удалось скачать IPA.") }
            let attrs = try FileManager.default.attributesOfItem(atPath: temp.path)
            guard let count = attrs[.size] as? NSNumber, count.intValue == asset.size else { throw APIError(message: "Файл скачан не полностью.") }
            let handle = try FileHandle(forReadingFrom: temp)
            let prefix = try handle.read(upToCount: 4); try handle.close()
            guard prefix == Data([0x50, 0x4B, 0x03, 0x04]) else { throw APIError(message: "Файл не является IPA-архивом.") }
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("AngerAiUpdates", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let target = dir.appendingPathComponent("Anger-Ai.ipa")
            if FileManager.default.fileExists(atPath: target.path) { try FileManager.default.removeItem(at: target) }
            try FileManager.default.moveItem(at: temp, to: target)
            file = target; downloaded = true
            message = "Обновление скачано. Открой файл в ESign, подпиши и установи."
            share = true
        } catch { message = error.localizedDescription }
    }
}
