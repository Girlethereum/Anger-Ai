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
precondition(neededMarks(marks,targetTenths:46,value:5,weight:1)==5)
precondition(neededMarks(marks,targetTenths:46,value:4,weight:1)==nil)
precondition(neededMarks(marks,targetTenths:36,value:3,weight:1)==0)
let low=[Mark(subject:"Алгебра",value:2,weight:1),Mark(subject:"Алгебра",value:2,weight:1)]
precondition(neededMarks(low,targetTenths:26,value:3,weight:1)==3)
precondition(neededMarks(low,targetTenths:36,value:5,weight:1)==3)
precondition(neededMarks(low,targetTenths:46,value:5,weight:2)==7)
precondition(parseMarks("5 4, 3*2")?.count==3)
precondition(parseMarks("5*2")?.first?.1==2)
precondition(parseMarks("6")==nil)
precondition(parseMarks("5*0")==nil)
precondition(parseMarks("5*")==nil)
let encoded=try JSONEncoder().encode(lessons)
let decoded=try JSONDecoder().decode([Lesson].self,from:encoded)
precondition(decoded.count==lessons.count)
print("PASS: 35 lessons; all weekdays and times; weighted average; grade goals 2.6/3.6/4.6; bulk input; data persistence round-trip")
'''
Path("/tmp/anger-school-model-tests.swift").write_text("import Foundation\n"+core+"\n"+tests)
