import pathlib, json, struct, zlib, math
root = pathlib.Path("App/Assets.xcassets")
d = root / "AppIcon.appiconset"
d.mkdir(parents=True, exist_ok=True)
(root / "Contents.json").write_text(json.dumps({"info":{"author":"xcode","version":1}}))
(d / "Contents.json").write_text(json.dumps({"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}))
def distance(x,y,a,b,c,d):
    t = max(0,min(1,((x-a)*(c-a)+(y-b)*(d-b))/((c-a)**2+(d-b)**2)))
    return math.hypot(x-a-t*(c-a),y-b-t*(d-b))
raw = bytearray()
for y in range(1024):
    raw.append(0)
    for x in range(1024):
        ink = min(distance(x,y,235,810,512,190),distance(x,y,512,190,789,810),distance(x,y,340,585,684,585)) < 42 or math.hypot(x-803,y-198)<36
        raw.extend((166,239,111) if ink else (18,26,21))
def chunk(tag,data):
    return struct.pack(">I",len(data))+tag+data+struct.pack(">I",zlib.crc32(tag+data)&0xffffffff)
(d/"icon.png").write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",1024,1024,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(raw,9))+chunk(b"IEND",b""))
