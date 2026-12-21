import SwiftUI
import UserNotifications
import UIKit
import SafariServices

private let mint = Color(red: 0.72, green: 0.98, blue: 0.60)
private let surface = Color(red: 0.095, green: 0.125, blue: 0.15)
private let schoolBackground = Color(red: 0.035, green: 0.052, blue: 0.073)
private let weekdays = ["Понедельник","Вторник","Среда","Четверг","Пятница","Суббота","Воскресенье"]
private let shortDays = ["Пн","Вт","Ср","Чт","Пт","Сб","Вс"]
private func dayIndex(_ date: Date) -> Int { (Calendar.current.component(.weekday, from: date)+5)%7 }
private func minutes(_ date: Date) -> Int { let c=Calendar.current.dateComponents([.hour,.minute], from: date); return (c.hour ?? 0)*60+(c.minute ?? 0) }
private func clock(_ n: Int) -> String { String(format:"%02d:%02d",n/60,n%60) }
private func dayDate(_ n: Int) -> Date { Calendar.current.date(byAdding:.day,value:n-dayIndex(Date()),to:Calendar.current.startOfDay(for:Date())) ?? Date() }
private func asDate(_ n: Int) -> Date { Calendar.current.date(bySettingHour:n/60,minute:n%60,second:0,of:Date()) ?? Date() }
private func gradeColor(_ value: Int) -> Color { value >= 5 ? mint : value == 4 ? .cyan : value == 3 ? .orange : .red }
private func decimal(_ x: Double) -> String { String(format:"%.2f",x).replacingOccurrences(of:".",with:",") }

struct Lesson: Codable, Identifiable {
    var id=UUID()
    var day: Int
    var title: String
    var start: Int
    var end: Int
    var room: String = ""
    var note: String = ""
}
struct Mark: Codable, Identifiable {
    var id=UUID()
    var subject: String
    var value: Int
    var weight: Int
    var date: Date = Date()
    var note: String = ""
}
struct Homework: Codable, Identifiable {
    var id=UUID()
    var subject: String
    var text: String
    var due: Date
    var done: Bool = false
    var reminder: Bool = false
}
private func weightedAverage(_ items:[Mark])->Double? {
    let w=items.reduce(0){$0+$1.weight}
    guard w>0 else{return nil}
    return Double(items.reduce(0){$0+$1.value*$1.weight})/Double(w)
}

private let gradeTargets = [26,36,46]
private func neededMarks(_ items:[Mark],targetTenths:Int,value:Int,weight:Int)->Int? {
    guard !items.isEmpty, (1...5).contains(value), weight>0 else{return nil}
    let totalWeight=items.reduce(0){$0+$1.weight}
    let total=items.reduce(0){$0+$1.value*$1.weight}
    guard totalWeight>0 else{return nil}
    let deficit=targetTenths*totalWeight-10*total
    if deficit<=0{return 0}
    let contribution=(10*value-targetTenths)*weight
    guard contribution>0 else{return nil}
    return (deficit+contribution-1)/contribution
}
private func targetLabel(_ n:Int)->String { "\(n/10),\(n%10)" }
private func countLabel(_ n:Int?)->String {
    guard let n else{return "—"}
    return n==0 ? "0" : "\(n)"
}
private func parseMarks(_ text:String)->[(Int,Int)]? {
    let chunks=text.split(whereSeparator:{ $0.isWhitespace || $0=="," || $0==";" })
    guard !chunks.isEmpty, chunks.count<=500 else{return nil}
    var result:[(Int,Int)]=[]
    for chunk in chunks {
        let pieces=chunk.replacingOccurrences(of:"×",with:"*").replacingOccurrences(of:"х",with:"*").replacingOccurrences(of:"x",with:"*").split(separator:"*",omittingEmptySubsequences:false)
        guard pieces.count==1 || pieces.count==2,let v=Int(pieces[0]),(1...5).contains(v) else{return nil}
        let w=pieces.count==2 ? Int(pieces[1]) : 1
        guard let w,(1...10).contains(w) else{return nil}
        result.append((v,w))
    }
    return result
}

private let defaultSubjects = ["Алгебра","Английский язык","Биология","Вероятность и статистика","География","Геометрия","История","Информатика","Литература","Обществознание","Русский язык","Физика","Химия","Экономика","ОБЗР","Основы предпринимательства","Физическая культура","Индивидуальный проект"]
private func initialSchedule() -> [Lesson] {
    let periods = [(520,560),(580,620),(635,675),(685,725),(735,775),(795,835),(850,890),(900,940)]
    let days: [[(Int,String)]] = [
        [(0,"Разговоры о важном"),(1,"Обществознание"),(2,"Алгебра"),(3,"Английский язык"),(4,"Вероятность и статистика"),(5,"Биология"),(6,"Физика")],
        [(0,"Литература"),(1,"Обществознание"),(2,"Экономика"),(3,"Геометрия"),(4,"Геометрия"),(5,"Английский язык"),(6,"Английский язык")],
        [(0,"История"),(1,"Английский язык"),(2,"Русский язык"),(3,"Информатика"),(4,"Алгебра"),(5,"Алгебра"),(6,"Основы предпринимательства")],
        [(1,"География"),(2,"Физическая культура"),(3,"Русский язык"),(4,"Литература"),(5,"Геометрия"),(6,"Литература"),(7,"История")],
        [(0,"Алгебра"),(1,"Индивидуальный проект"),(2,"Химия"),(3,"ОБЗР"),(4,"Английский язык"),(5,"История"),(6,"История")]
    ]
    return days.enumerated().flatMap { day, entries in entries.map { p, subject in Lesson(day:day,title:subject,start:periods[p].0,end:periods[p].1) } }
}
final class SchoolStore: ObservableObject {
    @Published var lessons: [Lesson] { didSet { save(lessons,"lessons") } }
    @Published var marks: [Mark] { didSet { save(marks,"marks") } }
    @Published var homework: [Homework] { didSet { save(homework,"homework") } }
    @Published var customSubjects: [String] { didSet { save(customSubjects,"subjects") } }
    init() {
        lessons=Self.load([Lesson].self,"lessons") ?? initialSchedule()
        marks=Self.load([Mark].self,"marks") ?? []
        homework=Self.load([Homework].self,"homework") ?? []
        customSubjects=Self.load([String].self,"subjects") ?? []
    }
    private static func load<T:Decodable>(_ type:T.Type,_ key:String)->T? { guard let d=UserDefaults.standard.data(forKey:"school."+key) else {return nil}; return try? JSONDecoder().decode(type,from:d) }
    private func save<T:Encodable>(_ v:T,_ key:String) { if let d=try? JSONEncoder().encode(v) {UserDefaults.standard.set(d,forKey:"school."+key)} }
    var subjects: [String] { Array(Set(defaultSubjects+lessons.map(\.title)+marks.map(\.subject)+homework.map(\.subject)+customSubjects)).sorted() }
    func lessonsFor(_ day:Int)->[Lesson] { lessons.filter{$0.day==day}.sorted{$0.start<$1.start} }
    func average(_ items:[Mark])->Double? {
        return weightedAverage(items)
    }
    func upsert(_ lesson:Lesson) { if let i=lessons.firstIndex(where:{$0.id==lesson.id}) {lessons[i]=lesson} else {lessons.append(lesson)} }
    func upsert(_ mark:Mark) { if let i=marks.firstIndex(where:{$0.id==mark.id}) {marks[i]=mark} else {marks.append(mark)} }
    func upsert(_ task:Homework) { if let i=homework.firstIndex(where:{$0.id==task.id}) {homework[i]=task} else {homework.append(task)} }
    func remove(_ lesson:Lesson) { lessons.removeAll{$0.id==lesson.id} }
    func remove(_ mark:Mark) { marks.removeAll{$0.id==mark.id} }
    func remove(_ task:Homework) { homework.removeAll{$0.id==task.id}; UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers:[task.id.uuidString]) }
    func toggle(_ task:Homework) { var t=task;t.done.toggle();upsert(t);if t.done {UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers:[t.id.uuidString])} else if t.reminder {Task { _=await scheduleReminder(t) }} }
}
private func scheduleReminder(_ task:Homework) async -> Bool {
    let center=UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers:[task.id.uuidString])
    guard task.reminder && !task.done && task.due>Date() else {return true}
    guard (try? await center.requestAuthorization(options:[.alert,.sound,.badge])) == true else {return false}
    let content=UNMutableNotificationContent(); content.title="Домашнее задание · \(task.subject)";content.body=task.text;content.sound = .default
    let trigger=UNTimeIntervalNotificationTrigger(timeInterval:max(1,task.due.timeIntervalSinceNow),repeats:false)
    do {try await center.add(UNNotificationRequest(identifier:task.id.uuidString,content:content,trigger:trigger));return true} catch{return false}
}
private struct Panel: ViewModifier {
    func body(content: Content)->some View {
        content.padding(18).frame(maxWidth:.infinity,alignment:.leading).background(surface,in:RoundedRectangle(cornerRadius:23))
            .overlay{RoundedRectangle(cornerRadius:23).strokeBorder(.white.opacity(0.07),lineWidth:1)}
    }
}
private struct Header: View {
    var title:String;var subtitle:String
    var body:some View {
        VStack(alignment:.leading,spacing:4){
            Text("ANGER / SCHOOL").font(.caption2.weight(.heavy).monospaced()).tracking(2).foregroundStyle(mint)
            Text(title).font(.system(size:35,weight:.heavy,design:.rounded)).tracking(-1.3)
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity,alignment:.leading).padding(.bottom,5)
    }
}
private struct Shell<Content:View>:View {
    @ViewBuilder var content:Content
    var body:some View {
        ScrollView{LazyVStack(alignment:.leading,spacing:16){content}.padding(18).padding(.bottom,18)}
            .background(schoolBackground.ignoresSafeArea()).scrollDismissesKeyboard(.interactively)
    }
}
private struct LessonRow:View {
    let lesson:Lesson
    var current:Bool=false
    var body:some View {
        HStack(spacing:13) {
            RoundedRectangle(cornerRadius:3).fill(current ? mint : Color.white.opacity(0.15)).frame(width:4,height:49)
            VStack(alignment:.leading,spacing:5){
                Text(clock(lesson.start)).font(.system(.subheadline,design:.monospaced).weight(.semibold))
                Text(clock(lesson.end)).font(.system(.caption,design:.monospaced)).foregroundStyle(.secondary)
            }.frame(width:59,alignment:.leading)
            VStack(alignment:.leading,spacing:4){
                Text(lesson.title).font(.subheadline.weight(.semibold))
                if !lesson.room.isEmpty || !lesson.note.isEmpty { Text([lesson.room,lesson.note].filter{!$0.isEmpty}.joined(separator:" · ")).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength:4)
            if current{Text("СЕЙЧАС").font(.system(size:9,weight:.bold)).foregroundStyle(mint)}
        }.padding(.vertical,8).contentShape(Rectangle())
    }
}
@main struct AngerSchoolApp:App {
    @StateObject private var store=SchoolStore()
    var body:some Scene {
        WindowGroup {
            TabView{
                TodayView().tabItem{Label("Сегодня",systemImage:"house.fill")}
                WeekView().tabItem{Label("Уроки",systemImage:"calendar")}
                GradesView().tabItem{Label("Оценки",systemImage:"chart.bar.xaxis")}
                HomeworkView().tabItem{Label("Д/З",systemImage:"checklist")}
                SettingsView().tabItem{Label("Ещё",systemImage:"square.grid.2x2")}
            }.environmentObject(store).preferredColorScheme(.dark).tint(mint)
        }
    }
}
struct TodayView:View {
    @EnvironmentObject var store:SchoolStore
    @State private var taskToEdit:Homework?
    var body:some View {
        NavigationStack {
            Shell {
                Header(title:"Сегодня",subtitle:Date().formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier:"ru_RU"))))
                TimelineView(.periodic(from:Date(),by:1)){ctx in
                    let now=ctx.date
                    let day=dayIndex(now)
                    let list=store.lessonsFor(day)
                    let m=minutes(now)
                    let live=list.first{$0.start<=m && m<$0.end}
                    let next=list.first{$0.start>m}
                    VStack(alignment:.leading,spacing:12){
                        Label(live != nil ? "УРОК ИДЁТ" : next != nil ? "СЛЕДУЮЩИЙ УРОК" : "СВОБОДНОЕ ВРЕМЯ",systemImage:"clock").font(.caption.weight(.bold)).foregroundStyle(mint)
                        Text(live?.title ?? next?.title ?? (list.isEmpty ? "Выходной" : "Уроки закончились")).font(.title2.bold())
                        if let lesson=live {
                            let seconds=max(0,lesson.end*60-m*60-Calendar.current.component(.second,from:now))
                            Text(String(format:"%02d:%02d",seconds/60,seconds%60)).font(.system(size:49,weight:.heavy,design:.monospaced)).monospacedDigit()
                            ProgressView(value:min(1,max(0,Double((lesson.end-lesson.start)*60-seconds)/Double(max(1,lesson.end-lesson.start)*60)))).tint(mint)
                            Text("До конца урока · \(clock(lesson.end))").font(.caption).foregroundStyle(.secondary)
                        } else if let lesson=next {
                            Text(clock(lesson.start)).font(.system(size:49,weight:.heavy,design:.monospaced))
                            Text("Начало через \(max(0,lesson.start-m)) мин.").font(.caption).foregroundStyle(.secondary)
                        } else {Text(list.isEmpty ? "На сегодня уроков нет" : "Все \(list.count) уроков завершены").foregroundStyle(.secondary)}
                    }.modifier(Panel())
                }
                HStack(spacing:12){
                    VStack(alignment:.leading,spacing:7){
                        Text("Средний балл").font(.caption).foregroundStyle(.secondary)
                        Text(store.average(store.marks).map(decimal) ?? "—").font(.system(size:30,weight:.heavy,design:.rounded)).foregroundStyle(mint)
                        Text("\(store.marks.count) оценок").font(.caption2).foregroundStyle(.secondary)
                    }.modifier(Panel())
                    VStack(alignment:.leading,spacing:7){
                        Text("Домашние задания").font(.caption).foregroundStyle(.secondary)
                        Text("\(store.homework.filter{!$0.done}.count)").font(.system(size:30,weight:.heavy,design:.rounded))
                        Text("Не выполнено").font(.caption2).foregroundStyle(.secondary)
                    }.modifier(Panel())
                }
                VStack(alignment:.leading,spacing:6){
                    Text("Расписание дня").font(.headline)
                    let list=store.lessonsFor(dayIndex(Date()))
                    if list.isEmpty {Text("Сегодня выходной.").foregroundStyle(.secondary).padding(.vertical,12)}
                    ForEach(list){LessonRow(lesson:$0)}
                }.modifier(Panel())
                let upcoming=store.homework.filter{!$0.done}.sorted{$0.due<$1.due}.prefix(3)
                if !upcoming.isEmpty{
                    VStack(alignment:.leading,spacing:12){
                        Text("Ближайшие задания").font(.headline)
                        ForEach(Array(upcoming)){task in Button{taskToEdit=task} label: {HomeworkRow(task:task)}.buttonStyle(.plain)}
                    }.modifier(Panel())
                }
            }.toolbar(.hidden,for:.navigationBar)
                .sheet(item:$taskToEdit){HomeworkEditor(task:$0)}
        }
    }
}
struct WeekView:View {
    @EnvironmentObject var store:SchoolStore
    @State private var day=dayIndex(Date())
    @State private var editing:Lesson?
    var body:some View {
        NavigationStack {
            Shell {
                Header(title:"Расписание",subtitle:"Повторяется каждую неделю")
                HStack(spacing:5){
                    ForEach(0..<7,id:\.self){i in
                        Button{withAnimation(.easeInOut(duration:0.18)){day=i}} label: {
                            VStack(spacing:6){
                                Text(shortDays[i]).font(.caption2.weight(.semibold))
                                Text("\(Calendar.current.component(.day,from:dayDate(i)))").font(.headline.monospacedDigit())
                                Circle().fill(store.lessonsFor(i).isEmpty ? Color.clear : day==i ? Color.black : mint).frame(width:4,height:4)
                            }.frame(maxWidth:.infinity).padding(.vertical,12).foregroundStyle(day==i ? Color.black : .white).background(day==i ? mint : surface,in:RoundedRectangle(cornerRadius:14))
                        }.buttonStyle(.plain)
                    }
                }
                HStack{Text(weekdays[day]).font(.title2.bold());Spacer();Button{editing=Lesson(day:day,title:"",start:520,end:560)} label: {Label("Добавить",systemImage:"plus.circle.fill").font(.subheadline)}}
                let list=store.lessonsFor(day)
                if list.isEmpty {ContentUnavailableView("Нет уроков",systemImage:"calendar.badge.checkmark",description:Text("Можно добавить урок вручную.")).padding(.vertical,30)}
                else{
                    VStack(spacing:0){
                        ForEach(Array(list.enumerated()),id:\.element.id){i,lesson in
                            Button{editing=lesson} label: {LessonRow(lesson:lesson)}.buttonStyle(.plain)
                            if i<list.count-1{
                                let gap=list[i+1].start-lesson.end
                                if gap>0{HStack{Rectangle().fill(.white.opacity(0.1)).frame(width:18,height:1);Text("Перемена · \(gap) мин").font(.caption2).foregroundStyle(.secondary);Spacer()}.padding(.leading,12).padding(.vertical,4)}
                            }
                        }
                    }.modifier(Panel())
                }
            }.toolbar(.hidden,for:.navigationBar).sheet(item:$editing){LessonEditor(lesson:$0)}
        }
    }
}
struct LessonEditor:View {
    @EnvironmentObject var store:SchoolStore
    @Environment(\.dismiss) var dismiss
    @State var lesson:Lesson
    var existing:Bool{store.lessons.contains{$0.id==lesson.id}}
    var body:some View {
        NavigationStack{
            Form{
                Section("Урок"){
                    TextField("Название",text:$lesson.title)
                    Picker("Из предметов",selection:Binding(get:{lesson.title},set:{lesson.title=$0})){Text("Выбрать").tag("");ForEach(Array(Set(store.subjects+[lesson.title])).filter{!$0.isEmpty}.sorted(),id:\.self){Text($0).tag($0)}}
                    Picker("День",selection:$lesson.day){ForEach(0..<7,id:\.self){Text(weekdays[$0]).tag($0)}}
                    DatePicker("Начало",selection:Binding(get:{asDate(lesson.start)},set:{lesson.start=minutes($0)}),displayedComponents:.hourAndMinute)
                    DatePicker("Конец",selection:Binding(get:{asDate(lesson.end)},set:{lesson.end=minutes($0)}),displayedComponents:.hourAndMinute)
                    TextField("Кабинет",text:$lesson.room)
                    TextField("Заметка",text:$lesson.note)
                }
                if lesson.end<=lesson.start{Text("Конец урока должен быть позже начала.").foregroundStyle(.orange)}
                if store.lessons.contains(where:{$0.id != lesson.id && $0.day==lesson.day && $0.start<lesson.end && lesson.start<$0.end}){Text("Время пересекается с другим уроком.").foregroundStyle(.orange)}
                if existing{Button("Удалить урок",role:.destructive){store.remove(lesson);dismiss()}}
            }.navigationTitle("Урок").toolbar{
                ToolbarItem(placement:.cancellationAction){Button("Отмена"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("Готово"){lesson.title=lesson.title.trimmingCharacters(in:.whitespacesAndNewlines);store.upsert(lesson);dismiss()}.disabled(lesson.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || lesson.end<=lesson.start)}
            }
        }
    }
}

struct GoalTable:View {
    let items:[Mark]
    var weight:Int=1
    var body:some View {
        VStack(alignment:.leading,spacing:13){
            Text("До желаемого балла").font(.headline)
            if items.isEmpty {Text("Добавь оценки за текущий период.").font(.caption).foregroundStyle(.secondary)}
            else {
                HStack{
                    Text("Цель").frame(maxWidth:.infinity,alignment:.leading)
                    ForEach(3...5,id:\.self){v in Text("\(v)").foregroundStyle(gradeColor(v)).frame(maxWidth:.infinity)}
                }.font(.caption.bold())
                ForEach(gradeTargets,id:\.self){target in
                    HStack{
                        Text(targetLabel(target)).font(.headline.monospacedDigit()).frame(maxWidth:.infinity,alignment:.leading)
                        ForEach(3...5,id:\.self){v in
                            Text(countLabel(neededMarks(items,targetTenths:target,value:v,weight:weight))).font(.headline.monospacedDigit()).frame(maxWidth:.infinity)
                        }
                    }
                    Divider()
                }
                Text("Количество новых одинаковых оценок · вес \(weight). 0 — цель достигнута, — цель недостижима этой оценкой.").font(.caption).foregroundStyle(.secondary)
                Text("Расчёт математический, без округления порога. Итоговую отметку определяет школа.").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}
struct BulkMarks:View {
    @EnvironmentObject var store:SchoolStore
    @Environment(\.dismiss) var dismiss
    var initialSubject:String
    @State private var subject=""
    @State private var input=""
    @State private var replace=false
    @State private var confirm=false
    @State private var date=Date()
    var parsed:[(Int,Int)]?{parseMarks(input)}
    private func commit(){
        guard let parsed else{return}
        if replace{store.marks.removeAll{$0.subject==subject}}
        store.marks.append(contentsOf:parsed.map{Mark(subject:subject,value:$0.0,weight:$0.1,date:date,note:"Введено списком")})
        dismiss()
    }
    var body:some View{
        NavigationStack{
            Form{
                Section("Предмет"){Picker("Предмет",selection:$subject){ForEach(store.subjects,id:\.self){Text($0).tag($0)}}}
                Section("Оценки из МЭШ"){
                    TextField("5 4 3 2 5*2",text:$input,axis:.vertical).lineLimit(4...9)
                    Text("Через пробел или запятую. 5*2 означает пятёрку с весом 2. Без веса используется 1.").font(.caption).foregroundStyle(.secondary)
                    DatePicker("Дата для записей",selection:$date,displayedComponents:.date)
                    if let parsed {
                        LabeledContent("Оценок",value:String(parsed.count))
                        LabeledContent("Средний балл списка",value:decimal(Double(parsed.reduce(0){$0+$1.0*$1.1})/Double(parsed.reduce(0){$0+$1.1})))
                    }else if !input.isEmpty{Text("Проверь формат: оценки 1–5, вес 1–10.").foregroundStyle(.orange)}
                }
                Section{Toggle("Заменить оценки этого предмета",isOn:$replace);Text("Вводи оценки только нужного учебного периода. При добавлении повторно возможны дубликаты.").font(.caption).foregroundStyle(.secondary)}
            }.navigationTitle("Быстрый ввод").toolbar{
                ToolbarItem(placement:.cancellationAction){Button("Отмена"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("Сохранить"){if replace{confirm=true}else{commit()}}.disabled(parsed==nil || subject.isEmpty)}
            }.confirmationDialog("Заменить все локальные оценки предмета?",isPresented:$confirm,titleVisibility:.visible){Button("Заменить",role:.destructive){commit()};Button("Отмена",role:.cancel){}}
            .onAppear{subject=initialSubject=="Все предметы" ? store.subjects.first ?? "Алгебра" : initialSubject}
        }
    }
}
struct MeshPortal:View {
    @State private var show=false
    var body:some View{
        Shell{
            Header(title:"Дневник МЭШ",subtitle:"Официальный личный кабинет")
            VStack(alignment:.leading,spacing:15){
                Label("Вход через mos.ru",systemImage:"person.badge.key").font(.title2.bold()).foregroundStyle(mint)
                Text("Открывай оценки, домашние задания и расписание в официальном дневнике. Авторизация происходит на сайте МЭШ, не в Anger School.")
                Button{show=true} label: {Label("Открыть МЭШ",systemImage:"arrow.up.right.square").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent).tint(mint).foregroundStyle(.black)
                Link("Открыть в Safari",destination:URL(string:"https://school.mos.ru")!)
                Text("Anger School не получает твой пароль, токены или содержимое аккаунта. Для локального прогноза перенеси оценки через быстрый ввод. Автоматическая синхронизация пока не подключена.").font(.footnote).foregroundStyle(.secondary)
            }.modifier(Panel())
            VStack(alignment:.leading,spacing:9){
                Text("Что можно посмотреть").font(.headline)
                Label("Оценки и их вес",systemImage:"chart.bar")
                Label("Домашние задания и вложения",systemImage:"checklist")
                Label("Актуальное расписание",systemImage:"calendar")
            }.modifier(Panel())
        }.navigationTitle("МЭШ").navigationBarTitleDisplayMode(.inline).toolbar(.visible,for:.navigationBar)
            .sheet(isPresented:$show){MeshSafari().ignoresSafeArea()}
    }
}
struct MeshSafari:UIViewControllerRepresentable{
    func makeUIViewController(context:Context)->SFSafariViewController{
        let c=SFSafariViewController(url:URL(string:"https://school.mos.ru")!)
        c.dismissButtonStyle = .close
        return c
    }
    func updateUIViewController(_ controller:SFSafariViewController,context:Context){}
}

struct GradesView:View {
    @EnvironmentObject var store:SchoolStore
    @State private var filter="Все предметы"
    @State private var editing:Mark?
    @State private var forecast=false
    @State private var bulk=false
    var selected:[Mark]{store.marks.filter{filter=="Все предметы" || $0.subject==filter}.sorted{$0.date>$1.date}}
    var body:some View{
        NavigationStack{
            Shell{
                Header(title:"Оценки",subtitle:"Точные расчёты · без нейросетей")
                VStack(alignment:.leading,spacing:12){
                    Text(filter).font(.subheadline).foregroundStyle(.secondary)
                    Text(store.average(selected).map(decimal) ?? "—").font(.system(size:55,weight:.heavy,design:.rounded)).foregroundStyle(mint)
                    HStack{Text("Средний взвешенный балл").font(.caption);Spacer();Text("\(selected.count) оценок").font(.caption)}.foregroundStyle(.secondary)
                    HStack(spacing:5){
                        ForEach(1...5,id:\.self){v in
                            let count=selected.filter{$0.value==v}.count
                            VStack(spacing:5){Text("\(count)").font(.caption2);RoundedRectangle(cornerRadius:5).fill(gradeColor(v).opacity(count==0 ? 0.15 : 0.85)).frame(height:CGFloat(max(5,min(62,count*10))));Text("\(v)").font(.caption)}
                                .frame(maxWidth:.infinity)
                        }
                    }.frame(height:96,alignment:.bottom)
                }.modifier(Panel())
                Picker("Предмет",selection:$filter){Text("Все предметы").tag("Все предметы");ForEach(store.subjects,id:\.self){Text($0).tag($0)}}
                    .frame(maxWidth:.infinity,alignment:.leading).modifier(Panel())
                HStack{
                    Button{editing=Mark(subject:filter=="Все предметы" ? store.subjects.first ?? "Алгебра" : filter,value:5,weight:1)} label: {Label("Добавить",systemImage:"plus").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent).tint(mint).foregroundStyle(.black)
                    Button{forecast=true} label: {Label("Прогноз",systemImage:"function").frame(maxWidth:.infinity)}.buttonStyle(.bordered)
                }
                Button{bulk=true} label: {Label("Ввести оценки списком",systemImage:"square.and.pencil").frame(maxWidth:.infinity)}.buttonStyle(.bordered)
                if filter != "Все предметы" {GoalTable(items:selected).modifier(Panel())}
                NavigationLink{MeshPortal()} label: {Label("Оценки в МЭШ",systemImage:"arrow.up.right.square").frame(maxWidth:.infinity,alignment:.leading).modifier(Panel())}.buttonStyle(.plain)
                if selected.isEmpty{ContentUnavailableView("Оценок пока нет",systemImage:"chart.bar",description:Text("Добавь оценки из дневника.")).padding(.vertical,18)}
                else{
                    VStack(alignment:.leading,spacing:14){
                        Text("Последние оценки").font(.headline)
                        ForEach(selected){mark in
                            Button{editing=mark} label: {
                                HStack{
                                    Text("\(mark.value)").font(.title2.bold()).frame(width:46,height:46).foregroundStyle(gradeColor(mark.value)).background(gradeColor(mark.value).opacity(0.12),in:RoundedRectangle(cornerRadius:13))
                                    VStack(alignment:.leading,spacing:4){Text(mark.subject).font(.subheadline.weight(.semibold));Text(mark.date.formatted(date:.abbreviated,time:.omitted)+" · вес \(mark.weight)"+(mark.note.isEmpty ? "" : " · "+mark.note)).font(.caption).foregroundStyle(.secondary)}
                                    Spacer();Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)
                                }
                            }.buttonStyle(.plain)
                        }
                    }.modifier(Panel())
                }
                if filter=="Все предметы"{
                    VStack(alignment:.leading,spacing:12){
                        Text("По предметам").font(.headline)
                        ForEach(store.subjects.filter{s in store.marks.contains{$0.subject==s}},id:\.self){subject in
                            Button{filter=subject} label: {HStack{Text(subject);Spacer();Text(store.average(store.marks.filter{$0.subject==subject}).map(decimal) ?? "—").foregroundStyle(mint).fontWeight(.bold)}}.buttonStyle(.plain)
                        }
                    }.modifier(Panel())
                }
            }.toolbar(.hidden,for:.navigationBar).sheet(item:$editing){MarkEditor(mark:$0)}.sheet(isPresented:$forecast){ForecastView(initialSubject:filter)}.sheet(isPresented:$bulk){BulkMarks(initialSubject:filter)}
        }
    }
}
struct MarkEditor:View{
    @EnvironmentObject var store:SchoolStore
    @Environment(\.dismiss) var dismiss
    @State var mark:Mark
    var body:some View{
        NavigationStack{
            Form{
                Picker("Предмет",selection:$mark.subject){ForEach(store.subjects,id:\.self){Text($0).tag($0)}}
                Picker("Оценка",selection:$mark.value){ForEach(1...5,id:\.self){Text("\($0)").tag($0)}}.pickerStyle(.segmented)
                Stepper("Вес оценки: \(mark.weight)",value:$mark.weight,in:1...10)
                DatePicker("Дата",selection:$mark.date,displayedComponents:.date)
                TextField("За что оценка",text:$mark.note)
                if store.marks.contains(where:{$0.id==mark.id}){Button("Удалить оценку",role:.destructive){store.remove(mark);dismiss()}}
            }.navigationTitle("Оценка").toolbar{
                ToolbarItem(placement:.cancellationAction){Button("Отмена"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("Готово"){store.upsert(mark);dismiss()}}
            }
        }
    }
}
struct ForecastView:View{
    @EnvironmentObject var store:SchoolStore
    @Environment(\.dismiss) var dismiss
    let initialSubject:String
    @State private var subject="Все предметы"
    @State private var future=[5,4]
    @State private var weight=1
    @State private var target=46
    private var existing:[Mark]{store.marks.filter{subject=="Все предметы" || $0.subject==subject}}
    private var sum:Int{existing.reduce(0){$0+$1.value*$1.weight}}
    private var weights:Int{existing.reduce(0){$0+$1.weight}}
    private var projected:Double{Double(sum+future.reduce(0,+)*weight)/Double(max(1,weights+future.count*weight))}
    var body:some View{
        NavigationStack{
            Form{
                Section("Предмет"){Picker("Предмет",selection:$subject){Text("Все предметы").tag("Все предметы");ForEach(store.subjects,id:\.self){Text($0).tag($0)}}}
                Section("Будущие оценки"){
                    ForEach(future.indices,id:\.self){i in Picker("Оценка \(i+1)",selection:Binding(get:{i<future.count ? future[i] : 5},set:{if i<future.count{future[i]=$0}})){ForEach(1...5,id:\.self){Text("\($0)").tag($0)}}.pickerStyle(.segmented)}
                    Button("Добавить ещё оценку"){if future.count<20{future.append(5)}}.disabled(future.count>=20)
                    Button("Убрать последнюю"){if future.count>1{future.removeLast()}}.disabled(future.count<=1)
                    Stepper("Вес: \(weight)",value:$weight,in:1...10)
                }
                Section("Прогноз"){
                    LabeledContent("Сейчас",value:store.average(existing).map(decimal) ?? "—")
                    HStack{Text("После оценок");Spacer();Text(decimal(projected)).font(.title.bold()).foregroundStyle(mint)}
                    Text("Прогноз не изменяет реальные оценки. Итоговую оценку определяет школа.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Цели среднего балла"){
                    GoalTable(items:existing,weight:weight)
                }
            }.navigationTitle("Калькулятор").toolbar{ToolbarItem(placement:.cancellationAction){Button("Закрыть"){dismiss()}}}.onAppear{subject=initialSubject}
        }
    }
}
struct HomeworkRow:View{
    let task:Homework
    var body:some View{
        VStack(alignment:.leading,spacing:5){
            HStack{Text(task.subject).font(.caption.bold()).foregroundStyle(mint);Spacer();Text(task.due.formatted(date:.abbreviated,time:.shortened)).font(.caption2).foregroundStyle(task.due<Date() && !task.done ? .orange : .secondary)}
            Text(task.text).font(.subheadline).strikethrough(task.done).foregroundStyle(task.done ? .secondary : .primary)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
struct HomeworkView:View{
    @EnvironmentObject var store:SchoolStore
    @State private var completed=false
    @State private var editing:Homework?
    var body:some View{
        NavigationStack{
            Shell{
                Header(title:"Домашние задания",subtitle:"Все задания в одном месте")
                NavigationLink{MeshPortal()} label: {Label("Домашние задания в МЭШ",systemImage:"arrow.up.right.square").frame(maxWidth:.infinity,alignment:.leading).modifier(Panel())}.buttonStyle(.plain)
                Picker("Список",selection:$completed){Text("Активные").tag(false);Text("Готовые").tag(true)}.pickerStyle(.segmented)
                Button{editing=Homework(subject:store.subjects.first ?? "Алгебра",text:"",due:Date().addingTimeInterval(86400))} label: {Label("Новое задание",systemImage:"plus.circle.fill").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent).tint(mint).foregroundStyle(.black)
                let items=store.homework.filter{$0.done==completed}.sorted{$0.due<$1.due}
                if items.isEmpty{ContentUnavailableView(completed ? "Нет выполненных" : "Всё свободно",systemImage:"checkmark.circle",description:Text("Добавляй задания и отмечай выполнение.")).padding(.vertical,30)}
                ForEach(items){task in
                    HStack(spacing:14){
                        Button{withAnimation(.easeInOut(duration:0.18)){store.toggle(task)}} label: {Image(systemName:task.done ? "checkmark.circle.fill":"circle").font(.title2).foregroundStyle(mint)}.buttonStyle(.plain).accessibilityLabel("Изменить выполнение")
                        Button{editing=task} label: {HomeworkRow(task:task)}.buttonStyle(.plain)
                    }.modifier(Panel())
                }
            }.toolbar(.hidden,for:.navigationBar).sheet(item:$editing){HomeworkEditor(task:$0)}
        }
    }
}
struct HomeworkEditor:View{
    @EnvironmentObject var store:SchoolStore
    @Environment(\.dismiss) var dismiss
    @State var task:Homework
    @State private var alert=false
    var body:some View{
        NavigationStack{
            Form{
                Picker("Предмет",selection:$task.subject){ForEach(store.subjects,id:\.self){Text($0).tag($0)}}
                TextField("Что нужно сделать",text:$task.text,axis:.vertical).lineLimit(4...9)
                DatePicker("Срок и время напоминания",selection:$task.due)
                Toggle("Напомнить уведомлением",isOn:$task.reminder)
                Toggle("Выполнено",isOn:$task.done)
                if store.homework.contains(where:{$0.id==task.id}){Button("Удалить",role:.destructive){store.remove(task);dismiss()}}
            }.navigationTitle("Задание").toolbar{
                ToolbarItem(placement:.cancellationAction){Button("Отмена"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("Готово"){
                    task.text=task.text.trimmingCharacters(in:.whitespacesAndNewlines)
                    store.upsert(task)
                    Task{if await scheduleReminder(task){dismiss()}else{alert=true}}
                }.disabled(task.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)}
            }.alert("Задание сохранено",isPresented:$alert){Button("OK"){dismiss()}} message: {Text("Уведомления не разрешены или не удалось их запланировать.")}
        }
    }
}
struct SettingsView:View{
    @EnvironmentObject var store:SchoolStore
    @State private var newSubject=""
    @State private var confirm=false
    var body:some View{
        NavigationStack{
            Shell{
                Header(title:"Anger School",subtitle:"Версия 1.1 · личный школьный помощник")
                VStack(alignment:.leading,spacing:12){
                    Label("Работает без интернета",systemImage:"wifi.slash").font(.headline).foregroundStyle(mint)
                    Text("Оценки, расписание и задания хранятся на устройстве. Сервер, аккаунт и ИИ не нужны.").font(.subheadline).foregroundStyle(.secondary)
                    Text("Время уроков берётся из часового пояса iPhone. Средний балл рассчитывается с учётом веса оценок.").font(.caption).foregroundStyle(.secondary)
                }.modifier(Panel())
                NavigationLink{MeshPortal()} label: {Label("МЭШ · официальный дневник",systemImage:"person.crop.circle.badge.checkmark").frame(maxWidth:.infinity,alignment:.leading).modifier(Panel())}.buttonStyle(.plain)
                NavigationLink{FocusView()} label: {Label("Таймер концентрации",systemImage:"timer").frame(maxWidth:.infinity,alignment:.leading).modifier(Panel())}.buttonStyle(.plain)
                NavigationLink{SchoolUpdates()} label: {Label("Загрузить обновление",systemImage:"arrow.down.circle").frame(maxWidth:.infinity,alignment:.leading).modifier(Panel())}.buttonStyle(.plain)
                VStack(alignment:.leading,spacing:12){
                    Text("Предметы").font(.headline)
                    TextField("Добавить свой предмет",text:$newSubject).textFieldStyle(.roundedBorder)
                    Button("Добавить"){let s=newSubject.trimmingCharacters(in:.whitespacesAndNewlines);if !s.isEmpty && !store.subjects.contains(s){store.customSubjects.append(s)};newSubject=""}.disabled(newSubject.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    Text("\(store.subjects.count) предметов").font(.caption).foregroundStyle(.secondary)
                }.modifier(Panel())
                Button(role:.destructive){confirm=true} label: {Text("Восстановить исходное расписание").frame(maxWidth:.infinity)}.buttonStyle(.bordered)
            }.toolbar(.hidden,for:.navigationBar).confirmationDialog("Заменить текущее расписание исходным?",isPresented:$confirm,titleVisibility:.visible){Button("Восстановить",role:.destructive){store.lessons=initialSchedule()};Button("Отмена",role:.cancel){}}
        }
    }
}
struct FocusView:View{
    @AppStorage("school.focusEnd") private var end:Double=0
    @State private var length=25
    var body:some View{
        Shell{
            Header(title:"Концентрация",subtitle:"Один урок за раз")
            TimelineView(.periodic(from:Date(),by:1)){ctx in
                let remaining=max(0,Int(ceil(end-ctx.date.timeIntervalSince1970)))
                VStack(spacing:18){
                    Image(systemName:"timer").font(.system(size:42)).foregroundStyle(mint)
                    Text(String(format:"%02d:%02d",remaining>0 ? remaining/60 : end==0 ? length : 0,remaining%60)).font(.system(size:58,weight:.heavy,design:.monospaced)).monospacedDigit()
                    if remaining>0{Button("Остановить"){end=0;UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers:["school.focus"])}.buttonStyle(.bordered)}
                    else{
                        Picker("Минуты",selection:$length){ForEach([5,15,25,40,50],id:\.self){Text("\($0) мин").tag($0)}}.pickerStyle(.segmented)
                        Button("Начать"){end=Date().addingTimeInterval(Double(length*60)).timeIntervalSince1970;let seconds=length*60;Task{let c=UNUserNotificationCenter.current();c.removePendingNotificationRequests(withIdentifiers:["school.focus"]);if (try? await c.requestAuthorization(options:[.alert,.sound]))==true{let n=UNMutableNotificationContent();n.title="Таймер завершён";n.body="Можно сделать перерыв.";n.sound = .default;try? await c.add(UNNotificationRequest(identifier:"school.focus",content:n,trigger:UNTimeIntervalNotificationTrigger(timeInterval:Double(seconds),repeats:false)))}}}.buttonStyle(.borderedProminent).tint(mint).foregroundStyle(.black)
                    }
                }.frame(maxWidth:.infinity).modifier(Panel())
            }
        }.navigationTitle("Таймер").navigationBarTitleDisplayMode(.inline).toolbar(.visible,for:.navigationBar)
    }
}
private struct SchoolRelease:Decodable{
    let tag_name:String
    let name:String?
    let assets:[Asset]
    struct Asset:Decodable{let name:String;let browser_download_url:URL;let size:Int}
    var build:Int{Int(tag_name.replacingOccurrences(of:"school-build-",with:"")) ?? 0}
}
struct SchoolUpdates:View{
    @State private var release:SchoolRelease?
    @State private var status="Проверка обновлений требует интернет."
    @State private var busy=false
    @State private var share=false
    @State private var file:URL?
    private var current:Int{Int(Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "0") ?? 0}
    var body:some View{
        Form{
            Section("Текущая версия"){LabeledContent("Anger School",value:Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "1.1");LabeledContent("Сборка",value:String(current))}
            Section("Обновления"){
                Text(status)
                if busy{ProgressView()}
                Button("Проверить обновления"){Task{await check()}}.disabled(busy)
                if let release,release.build>current{Button("Загрузить обновление"){Task{await download(release)}}.disabled(busy)}
                if file != nil{Button("Открыть в ESign"){share=true}}
            }
            Section{Text("Для установки IPA необходимо подписать его в ESign. Не удаляй старое приложение перед обновлением.").font(.footnote).foregroundStyle(.secondary)}
        }.navigationTitle("Обновления").toolbar(.visible,for:.navigationBar).sheet(isPresented:$share){if let file{ShareSheet(items:[file])}}
    }
    @MainActor private func check()async{
        busy=true;defer{busy=false};release=nil
        do{
            let u=URL(string:"https://api.github.com/repos/Girlethereum/Anger-Ai/releases?per_page=100")!
            let (d,r)=try await URLSession.shared.data(from:u)
            guard (r as? HTTPURLResponse)?.statusCode==200 else{throw URLError(.badServerResponse)}
            let releases=try JSONDecoder().decode([SchoolRelease].self,from:d)
            release=releases.filter{$0.tag_name.hasPrefix("school-build-") && $0.assets.contains{$0.name=="Anger-School.ipa"}}.max{$0.build<$1.build}
            status=(release?.build ?? 0)>current ? "Доступно обновление" : "Новых версий не найдено."
        }catch{status="Ошибка проверки: \(error.localizedDescription)"}
    }
    @MainActor private func download(_ r:SchoolRelease)async{
        guard let a=r.assets.first(where:{$0.name=="Anger-School.ipa"}),a.browser_download_url.scheme=="https",a.browser_download_url.host=="github.com",a.browser_download_url.path=="/Girlethereum/Anger-Ai/releases/download/\(r.tag_name)/Anger-School.ipa" else{return}
        busy=true;defer{busy=false}
        do{
            let (temp,response)=try await URLSession.shared.download(from:a.browser_download_url)
            guard (response as? HTTPURLResponse)?.statusCode==200 else{throw URLError(.badServerResponse)}
            let attrs=try FileManager.default.attributesOfItem(atPath:temp.path)
            guard (attrs[.size] as? NSNumber)?.intValue==a.size else{throw URLError(.cannotDecodeContentData)}
            let target=FileManager.default.temporaryDirectory.appendingPathComponent("Anger-School.ipa")
            try? FileManager.default.removeItem(at:target);try FileManager.default.moveItem(at:temp,to:target)
            file=target;status="IPA скачан. Подпиши в ESign.";share=true
        }catch{status="Ошибка загрузки: \(error.localizedDescription)"}
    }
}
struct ShareSheet:UIViewControllerRepresentable{
    let items:[Any]
    func makeUIViewController(context:Context)->UIActivityViewController{UIActivityViewController(activityItems:items,applicationActivities:nil)}
    func updateUIViewController(_ controller:UIActivityViewController,context:Context){}
}
