#!/usr/bin/env python3
"""Offline glTF animation transfer for Quaternius rigs. No paid services.
Outputs original textured meshes with retargeted clips; does not merge heads/outfits.
Structural validation is not a visual animation test."""
import argparse, copy, json, math, struct, hashlib, re
from pathlib import Path
from urllib.parse import unquote
from base64 import b64decode

def read_model(path):
    if path.suffix.lower()==".glb":
        b=path.read_bytes()
        magic,version,length=struct.unpack_from("<4sII",b)
        if magic!=b"glTF" or version!=2 or length!=len(b): raise ValueError("invalid GLB")
        chunks={}; off=12
        while off<len(b):
            n,t=struct.unpack_from("<II",b,off); off+=8
            chunks[t]=b[off:off+n]; off+=n
        j=json.loads(chunks[0x4e4f534a]); binary=chunks.get(0x004e4942,b"")
    else:
        j=json.loads(path.read_text(encoding="utf-8-sig")); binary=b""
    def uri_bytes(uri):
        if uri.startswith("data:"): return b64decode(uri.split(",",1)[1])
        return (path.parent/unquote(uri)).read_bytes()
    buffers=[]
    for i,b in enumerate(j.get("buffers",[])):
        data=uri_bytes(b["uri"]) if "uri" in b else binary
        if len(data)<b["byteLength"]: raise ValueError("short buffer")
        buffers.append(data[:b["byteLength"]])
    return j,buffers,uri_bytes

def align(b):
    b.extend(b"\0"*((-len(b))%4))
def pack_target(j,buffers,uri_bytes):
    j=copy.deepcopy(j); out=bytearray(); offsets=[]
    for b in buffers:
        align(out); offsets.append(len(out)); out.extend(b)
    for v in j.get("bufferViews",[]):
        v["byteOffset"]=v.get("byteOffset",0)+offsets[v["buffer"]]; v["buffer"]=0
    for im in j.get("images",[]):
        if "uri" in im:
            uri=im.pop("uri"); data=uri_bytes(uri)
            mime=im.get("mimeType") or ("image/png" if data.startswith(b"\x89PNG") else "image/jpeg" if data.startswith(b"\xff\xd8") else None)
            if not mime: raise ValueError("unsupported image "+uri)
            align(out); idx=len(j.setdefault("bufferViews",[])); j["bufferViews"].append({"buffer":0,"byteOffset":len(out),"byteLength":len(data)})
            im["bufferView"]=idx; im["mimeType"]=mime; out.extend(data)
    j["buffers"]=[{"byteLength":len(out)}]
    return j,out

def floats(j,bufs,i):
    a=j["accessors"][i]; v=j["bufferViews"][a["bufferView"]]
    if a["componentType"]!=5126 or a.get("sparse"): raise ValueError("unsupported animation accessor")
    n={"SCALAR":1,"VEC3":3,"VEC4":4}[a["type"]]
    off=v.get("byteOffset",0)+a.get("byteOffset",0); stride=v.get("byteStride",n*4)
    vals=[struct.unpack_from("<"+"f"*n,bufs[v["buffer"]],off+k*stride) for k in range(a["count"])]
    if not all(math.isfinite(x) for row in vals for x in row): raise ValueError("nonfinite animation")
    return vals

def put(j,b,vals,typ,time=False):
    if not vals: raise ValueError("empty accessor")
    align(b); off=len(b); n=len(vals[0]); data=struct.pack("<"+"f"*(len(vals)*n),*(x for row in vals for x in row)); b.extend(data)
    v=len(j.setdefault("bufferViews",[])); j["bufferViews"].append({"buffer":0,"byteOffset":off,"byteLength":len(data)})
    a={"bufferView":v,"componentType":5126,"count":len(vals),"type":typ}
    if time: a.update(min=[vals[0][0]],max=[vals[-1][0]])
    i=len(j.setdefault("accessors",[])); j["accessors"].append(a); return i

def qmul(a,b):
    x,y,z,w=a; X,Y,Z,W=b
    return (w*X+x*W+y*Z-z*Y,w*Y-x*Z+y*W+z*X,w*Z+x*Y-y*X+z*W,w*W-x*X-y*Y-z*Z)
def qnorm(q):
    l=math.sqrt(sum(x*x for x in q))
    if l<1e-8: raise ValueError("zero quaternion")
    return tuple(x/l for x in q)
def qinv(q):
    x,y,z,w=qnorm(q); return (-x,-y,-z,w)
def vrot(q,v):
    return qmul(qmul(q,(*v,0)),qinv(q))[:3]
def key(n): return n.casefold().strip()
def index_nodes(j):
    result={}; dup=set()
    for i,n in enumerate(j.get("nodes",[])):
        k=key(n.get("name",""))
        if not k: continue
        if k in result: dup.add(k)
        result[k]=i
    return {k:i for k,i in result.items() if k not in dup}
def parents(j):
    return {c:i for i,n in enumerate(j["nodes"]) for c in n.get("children",[])}
def norm(v): return math.sqrt(sum(x*x for x in v))
CORE={"root","pelvis","spine_01","spine_02","spine_03","neck_01","head","upperarm_l","upperarm_r","lowerarm_l","lowerarm_r","hand_l","hand_r","thigh_l","thigh_r","calf_l","calf_r","foot_l","foot_r"}
def transfer(j,b,src,sbuf,clip,label):
    target=index_nodes(j); sn=index_nodes(src); tp=parents(j); sp=parents(src)
    if not CORE.issubset(target.keys() & sn.keys()):
        raise ValueError("skeleton core mismatch: "+str(sorted(CORE-(target.keys() & sn.keys()))))
    for k in CORE:
        a=sn[k]; z=target[k]
        if a in sp and z in tp and k!="root":
            if key(src["nodes"][sp[a]].get("name",""))!=key(j["nodes"][tp[z]].get("name","")): raise ValueError("hierarchy mismatch "+k)
    out={"name":label,"samplers":[],"channels":[]}; animated=set(); staged=[]; missing=[]
    bone_set={i for skin in j.get("skins",[]) for i in skin["joints"]}
    for c in clip.get("channels",[]):
        sidx=c["target"].get("node")
        if sidx is None: continue
        s=src["nodes"][sidx]; k=key(s.get("name","")); tidx=target.get(k)
        if tidx is None or tidx not in bone_set:
            if k in CORE: missing.append(k)
            continue
        t=j["nodes"][tidx]; prop=c["target"]["path"]
        if prop not in ("rotation","translation","scale"): continue
        if "matrix" in s or "matrix" in t: raise ValueError("matrix node "+k)
        samp=clip["samplers"][c["sampler"]]; mode=samp.get("interpolation","LINEAR")
        if mode not in ("LINEAR","STEP"): raise ValueError("unsupported interpolation "+mode)
        ts=floats(src,sbuf,samp["input"]); vs=floats(src,sbuf,samp["output"])
        if len(ts)!=len(vs) or not ts or any(a[0]>=z[0] for a,z in zip(ts,ts[1:])): raise ValueError("invalid keyframes")
        if prop=="rotation":
            sr=s.get("rotation",[0,0,0,1]); tr=t.get("rotation",[0,0,0,1])
            delta=qmul(qnorm(tr),qinv(sr)); values=[qnorm(qmul(delta,qnorm(v))) for v in vs]
            for i in range(1,len(values)):
                if sum(x*y for x,y in zip(values[i-1],values[i]))<0: values[i]=tuple(-x for x in values[i])
        elif prop=="translation":
            st=s.get("translation",[0,0,0]); tt=t.get("translation",[0,0,0])
            # Preserve the target's bone lengths; only transfer locomotion/pelvis offsets.
            if k not in ("root","pelvis"): continue
            ratio=norm(tt)/norm(st) if norm(st)>1e-5 and k=="pelvis" else 1.0
            values=[tuple(tt[i]+ratio*(v[i]-st[i]) for i in range(3)) for v in vs]
        else:
            ss=s.get("scale",[1,1,1]); tt=t.get("scale",[1,1,1])
            if any(abs(x)<1e-7 for x in ss): raise ValueError("zero rest scale")
            values=[tuple(tt[i]*v[i]/ss[i] for i in range(3)) for v in vs]
        if not all(math.isfinite(x) for v in values for x in v): raise ValueError("invalid transformed values")
        staged.append((tidx,prop,mode,ts,values)); animated.add(k)
    if missing or not staged: raise ValueError("empty or incomplete tracks")
    # Require body coverage, not an isolated finger or a mannequin pose.
    if len(animated & CORE)<8: raise ValueError("insufficient core coverage")
    for tidx,prop,mode,ts,values in staged:
        a=put(j,b,ts,"SCALAR",True); z=put(j,b,values,"VEC4" if prop=="rotation" else "VEC3")
        i=len(out["samplers"]); out["samplers"].append({"input":a,"output":z,"interpolation":mode}); out["channels"].append({"sampler":i,"target":{"node":tidx,"path":prop}})
    return out, len(animated & CORE)

def save_glb(j,b,path):
    align(b); j["buffers"]=[{"byteLength":len(b)}]
    raw=json.dumps(j,separators=(",",":"),ensure_ascii=False).encode("utf-8"); raw+=b" "*((-len(raw))%4)
    total=12+8+len(raw)+8+len(b)
    path.write_bytes(struct.pack("<4sII",b"glTF",2,total)+struct.pack("<II",len(raw),0x4e4f534a)+raw+struct.pack("<II",len(b),0x004e4942)+b)
    check,buf,_=read_model(path)
    assert len(check.get("animations",[]))==len(j["animations"])
    for a in check["animations"]:
        for s in a["samplers"]:
            t=floats(check,buf,s["input"]); v=floats(check,buf,s["output"]); assert len(t)==len(v)
        for c in a["channels"]:
            assert c["target"]["node"]<len(check["nodes"])
    return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    p=argparse.ArgumentParser(); p.add_argument("--lavande",type=Path,required=True); p.add_argument("--valdbrume",type=Path); p.add_argument("--out",type=Path,required=True); a=p.parse_args()
    a.out.mkdir(parents=True,exist_ok=True)
    base=a.lavande/"quarantine/characters/universal_base/Base Characters/Godot - UE"
    outfits=a.lavande/"quarantine/equipment/outfits/Exports/glTF (Godot-Unreal)/Outfits"
    targets=sorted(base.glob("*FullBody.gltf"))+sorted(outfits.glob("*.gltf"))
    sources=[]
    for pack in ["ual1","ual2"]:
        for f in sorted((a.lavande/"assets/animations"/pack).rglob("*.glb")):
            sources.append((f,pack+("_RM" if f.stem.endswith("_RM") else "")))
    if a.valdbrume:
        d=a.valdbrume/"vendor/quaternius/animations"
        for f in sorted(d.glob("UAL*.glb")): sources.append((f,"valdbrume_"+f.stem))
        for f in sorted((d/"parkour").glob("*.glb")): sources.append((f,"parkour"))
    for f in sorted((a.lavande/"quarantine/animations/kinemiq/GLB").glob("*.glb")): sources.append((f,"kinemiq"))
    report={"scope":"original humanoids and outfits; outfit exports are separate clothing assets, not complete dressed characters","validation":"structural only, no visual validation","sources":[],"characters":[]}
    loaded=[]
    for f,group in sources:
        try:
            j,buf,_=read_model(f); clips=j.get("animations",[]); loaded.append((f,group,j,buf,clips))
            report["sources"].append({"file":str(f),"group":group,"clips":[c.get("name") for c in clips]})
        except Exception as e: report["sources"].append({"file":str(f),"error":str(e)})
    for f in targets:
        row={"source":str(f),"name":f.stem,"type":"outfit" if f.parent==outfits else "body","accepted":[],"rejected":[]}
        report["characters"].append(row)
        try:
            j,buffers,uris=read_model(f); j,b=pack_target(j,buffers,uris)
            j["animations"]=[]; names=set()
            for srcfile,group,src,sbuf,clips in loaded:
                for i,clip in enumerate(clips):
                    n=clip.get("name") or f"clip_{i}"; suffix="_RM" if group.endswith("_RM") else ""
                    # Source-specific names prevent silently replacing alternative takes.
                    label=group+"__"+n
                    if label in names: continue
                    try:
                        anim,coverage=transfer(j,b,src,sbuf,clip,label); j["animations"].append(anim); names.add(label)
                        row["accepted"].append({"name":label,"core_coverage":coverage,"source":str(srcfile)})
                    except Exception as e: row["rejected"].append({"name":label,"reason":str(e)})
            if not j["animations"]: raise ValueError("no compatible animation")
            dest=a.out/(f.stem+".glb"); row["sha256"]=save_glb(j,b,dest); row["bytes"]=dest.stat().st_size
        except Exception as e: row["error"]=str(e)
    (a.out/"report.json").write_text(json.dumps(report,indent=2,ensure_ascii=False))
    print(json.dumps([{"name":r["name"],"accepted":len(r["accepted"]),"rejected":len(r["rejected"]),"error":r.get("error")} for r in report["characters"]],indent=2))
    if not targets or not all("sha256" in r for r in report["characters"]): raise SystemExit(1)
if __name__=="__main__": main()
