#!/usr/bin/env python3
from pathlib import Path
src=Path("App/AngerSchool.swift").read_text()
a=src.index("struct Lesson:")
b=src.index("final class SchoolStore:")
core=src[a:b]
tests=r'''
let lessons = initialSchedule()
precondition(lessons.count == 35)
for d in 0..<7 {
    let list=lessons.filter{$0.day==d}.sorted{$0.start<$1.start}
    precondition(list.count == (d<5 ? 7 : 0))
    precondition(list.allSatisfy{$0.start<$0.end})
    for i in list.indices.dropFirst(){precondition(list[i-1].end<=list[i].start)}
}
precondition(lessons.filter{$0.day==3}.last?.title=="История")
precondition(lessons.filter{$0.day==3}.last?.end==940)
precondition(lessons.filter{$0.day==4}.last?.title=="История")
precondition(lessons.filter{$0.day==4}.last?.end==890)
precondition(!lessons.contains{$0.title.lowercased().contains("агент")})
precondition(weightedAverage([])==nil)
let marks=[Mark(subject:"Алгебра",value:5,weight:2),Mark(subject:"Алгебра",value:2,weight:1)]
precondition(abs((weightedAverage(marks) ?? 0)-4)<0.00001)
let encoded=try JSONEncoder().encode(lessons)
let decoded=try JSONDecoder().decode([Lesson].self,from:encoded)
precondition(decoded.count==lessons.count)
print("PASS: 35 lessons; all weekdays and times; weighted average; data persistence round-trip")
'''
Path("/tmp/anger-school-model-tests.swift").write_text("import Foundation\n"+core+"\n"+tests)
