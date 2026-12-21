import pathlib,json,struct,zlib,math
root=pathlib.Path("App/Assets.xcassets")
d=root/"AppIcon.appiconset"
d.mkdir(parents=True,exist_ok=True)
(root/"Contents.json").write_text(json.dumps({"info":{"author":"xcode","version":1}}))
(d/"Contents.json").write_text(json.dumps({"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}))
def dist(x,y,a,b,c,d):
    t=max(0,min(1,((x-a)*(c-a)+(y-b)*(d-b))/((c-a)**2+(d-b)**2)))
    return math.hypot(x-a-t*(c-a),y-b-t*(d-b))
segments=[(224,287,512,365),(512,365,800,287),(800,287,800,720),(800,720,512,799),(512,799,224,720),(224,720,224,287),(512,365,512,799),(305,450,427,483),(305,550,427,583),(597,483,719,450),(597,583,719,550)]
raw=bytearray()
for y in range(1024):
    raw.append(0)
    for x in range(1024):
        ink=any(dist(x,y,*seg)<22 for seg in segments)
        glow=max(0,1-math.hypot(x-330,y-250)/1000)
        raw.extend((184,250,153) if ink else (int(9+15*glow),int(14+28*glow),int(20+19*glow)))
def chunk(t,data):return struct.pack(">I",len(data))+t+data+struct.pack(">I",zlib.crc32(t+data)&0xffffffff)
(d/"icon.png").write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",1024,1024,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(raw,9))+chunk(b"IEND",b""))
