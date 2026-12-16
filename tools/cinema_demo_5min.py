import bpy, math, sys, json, struct, random
from pathlib import Path
from mathutils import Vector
args=sys.argv[sys.argv.index("--")+1:]
root=Path(args[0]); animated=Path(args[1]); shot=int(args[2]); output=args[3]; preview=len(args)>4 and args[4]=="preview"
random.seed(100+shot)
bpy.ops.object.select_all(action="SELECT"); bpy.ops.object.delete(use_global=False)
scene=bpy.context.scene
scene.render.engine="BLENDER_WORKBENCH"
scene.render.resolution_x=960; scene.render.resolution_y=540; scene.render.resolution_percentage=100
scene.render.fps=24; scene.frame_start=1; scene.frame_end=48 if preview else 720
scene.render.image_settings.file_format="PNG"
import tempfile, subprocess
frames=tempfile.TemporaryDirectory(prefix="cinema_frames_")
scene.render.filepath=frames.name+"/frame_"
sh=scene.display.shading
sh.light="STUDIO"; sh.color_type="TEXTURE"; sh.show_shadows=True
sh.show_cavity=True; sh.cavity_type="BOTH"; sh.curvature_ridge_factor=1.1; sh.curvature_valley_factor=0.9
sh.show_specular_highlight=True; sh.background_type="WORLD"
scene.world.color=(0.20,0.27,0.38)
scene.display.render_aa="8"
def material(name,color):
    m=bpy.data.materials.new(name);m.diffuse_color=(*color,1);return m
ground=material("Mossy ground",(.17,.28,.13));pathmat=material("Ochre trail",(.38,.29,.17));stone=material("Slate",(.32,.36,.40));wood=material("Timber",(.22,.12,.07)); water=material("River",(.10,.31,.40))
def cube(name,loc,scale,mat):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc);o=bpy.context.object;o.name=name;o.dimensions=scale;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o.data.materials.append(mat);return o
def asset(rel,loc,scale=1,rot=0):
    p=root/rel
    if not p.exists(): raise FileNotFoundError(p)
    before=set(bpy.data.objects);bpy.ops.import_scene.gltf(filepath=str(p));objs=set(bpy.data.objects)-before
    holder=bpy.data.objects.new(p.stem,None);scene.collection.objects.link(holder)
    for o in objs:
        if o.parent is None: o.parent=holder
    holder.location=loc;holder.scale=(scale,)*3;holder.rotation_euler.z=rot
    return holder
def clone(source,loc,rot=0,scale=1):
    h=bpy.data.objects.new(source.name+"_instance",None);scene.collection.objects.link(h)
    h.location=loc;h.rotation_euler.z=rot;h.scale=(scale,)*3
    def rec(old,new):
        for c in old.children:
            n=c.copy();scene.collection.objects.link(n);n.parent=new;n.matrix_parent_inverse=c.matrix_parent_inverse.copy();n.matrix_basis=c.matrix_basis.copy();rec(c,n)
    rec(source,h);return h
nature="assets/nature/glTF/"
props="assets/props/Exports/glTF/"
arch="assets/architecture/glTF/"
cube("Ground",(0,0,-.16),(70,70,.3),ground)
cube("Trail",(0,0,-.025),(5,30,.05),pathmat)
tree=asset(nature+"CommonTree_1.gltf",(-7,-8,0),1.2)
tree2=asset(nature+"CommonTree_3.gltf",(7,5,0),1.1)
rock=asset(nature+"Rock_Medium_1.gltf",(4,3,0),.8)
for i in range(34):
    x=random.choice([-1,1])*random.uniform(5,21); y=random.uniform(-16,21)
    clone(tree if i%2 else tree2,(x,y,0),random.uniform(0,6.28),random.uniform(.7,1.5))
for i in range(12):
    clone(rock,(random.choice([-1,1])*random.uniform(3.2,12),random.uniform(-12,15),0),random.uniform(0,6.28),random.uniform(.45,1.1))
grass=asset(nature+"Grass_Common_Tall.gltf",(-3,2,0),1)
for i in range(48):
    clone(grass,(random.choice([-1,1])*random.uniform(3,10),random.uniform(-13,15),0),random.uniform(0,6.28),random.uniform(.7,1.2))
if shot in (0,1,2,3,8,9):
    for x in (-5,5):
        for y in (5,8,11):
            asset(arch+"Wall_UnevenBrick_Straight.gltf",(x,y,0),1,math.pi/2)
    asset(arch+"Wall_Arch.gltf",(0,10,0),1)
    asset(props+"Barrel.gltf",(-2.8,4,0),1)
    asset(props+"Crate_Wooden.gltf",(3,4,0),1)
if shot in (1,2,9):
    asset(props+"Bench.gltf",(-1.3,1,0),1)
    asset(props+"Table_Large.gltf",(2.8,2,0),1)
if shot==5:
    cube("Practice platform",(1.7,2,.48),(2.5,2,1),stone)
    cube("Practice platform 2",(-2,4,.78),(2,2,1.6),stone)
if shot==7:
    cube("River",(0,5,-.01),(8,9,.07),water)
def trim_glb(src,dst,names):
    data=src.read_bytes();n,t=struct.unpack_from("<II",data,12);j=json.loads(data[20:20+n])
    available={a.get("name"):a for a in j.get("animations",[])}
    missing=set(names)-set(available)
    if missing: raise RuntimeError("Missing clips: "+str(missing))
    j["animations"]=[available[x] for x in dict.fromkeys(names)]
    raw=json.dumps(j,separators=(",",":")).encode();raw+=b" "*((-len(raw))%4)
    tail=data[20+n:];dst.write_bytes(struct.pack("<4sII",b"glTF",2,20+len(raw)+len(tail))+struct.pack("<II",len(raw),0x4e4f534a)+raw+tail)
def actor(sex,clips,pos,rot):
    source=animated/("Superhero_"+sex+"_FullBody.glb");tmp=Path("/tmp")/(sex+"_"+str(shot)+".glb")
    trim_glb(source,tmp,clips)
    before=set(bpy.data.objects); prior=set(bpy.data.actions)
    bpy.ops.import_scene.gltf(filepath=str(tmp));new=set(bpy.data.objects)-before
    arms=[o for o in new if o.type=="ARMATURE"]
    if len(arms)!=1: raise RuntimeError("Expected one armature")
    arm=arms[0];ad=arm.animation_data_create()
    actions=set(bpy.data.actions)-prior
    if ad.action: actions.add(ad.action)
    for tr in ad.nla_tracks:
        for st in tr.strips: actions.add(st.action)
    selected={}
    for clip in clips:
        matches=[a for a in actions if clip in a.name]
        if len(matches)!=1: raise RuntimeError("Cannot uniquely bind "+clip+" "+str([a.name for a in actions]))
        selected[clip]=matches[0]
    ad.action=None
    for t in list(ad.nla_tracks): ad.nla_tracks.remove(t)
    track=ad.nla_tracks.new();track.name="Film timeline"
    for idx,clip in enumerate(clips):
        act=selected[clip];s,e=act.frame_range
        if e-s<1: raise RuntimeError("Static clip "+clip)
        start=1+240*idx
        strip=track.strips.new(clip,start,act)
        strip.action_frame_start=s;strip.action_frame_end=e
        strip.repeat=max(1,240/(e-s))
        strip.frame_end=start+240
        strip.extrapolation="NOTHING"
    h=bpy.data.objects.new(sex+" performer",None);scene.collection.objects.link(h)
    for o in new:
        if o.parent is None:o.parent=h
    h.location=pos;h.rotation_euler.z=rot
    return h
u1=lambda s:"ual1__"+s
u2=lambda s:"ual2__"+s
story=[
(["Walk_Loop","Idle_Talking_Loop","Walk_Formal_Loop"],["Idle_Loop","Idle_Talking_Loop","Walk_Loop"]),
(["Sitting_Enter","Sitting_Talking_Loop","Sitting_Exit"],["Idle_Talking_Loop","Sitting_Idle_Loop","Idle_Talking_Loop"]),
(["Interact","PickUp_Table","Push_Loop"],["Idle_Loop","Idle_Talking_Loop","Idle_Torch_Loop"]),
(["Sword_Idle","Sword_Attack","Sword_Attack"],["Idle_Loop","Hit_Chest","Roll"]),
(["Punch_Jab","Punch_Cross","Roll"],["Punch_Cross","Hit_Head","Punch_Jab"]),
(["Jump_Start","Jump_Loop","Jump_Land"],["Roll","Jump_Start","Jump_Land"]),
(["Sprint_Loop","Roll","Jog_Fwd_Loop"],["Jog_Fwd_Loop","Roll","Sprint_Loop"]),
(["Swim_Fwd_Loop","Swim_Idle_Loop","Swim_Fwd_Loop"],["Swim_Idle_Loop","Swim_Fwd_Loop","Swim_Idle_Loop"]),
(["Spell_Simple_Enter","Spell_Simple_Shoot","Spell_Simple_Exit"],["Idle_Loop","Hit_Chest","Idle_Loop"]),
(["Dance_Loop","Idle_Talking_Loop","Walk_Loop"],["Idle_Talking_Loop","Dance_Loop","Walk_Formal_Loop"])]
male,female=story[shot]
# Both sexes use original fully skinned textured bodies; outfits are not falsely presented as complete characters.
A=actor("Male",[u1(c) for c in male],(-.75,0,0),math.pi/3)
B=actor("Female",[u1(c) for c in female],(.75,0,0),-math.pi/3)
if shot==7:A.location.z=-.55;B.location.z=-.55
for h,side in ((A,-1),(B,1)):
    for f in (1,240,241,480,481,720):
        y=0
        if shot in (0,6):y=-3+6*(f-1)/719
        elif shot==7:y=2+5*(f-1)/719
        h.location.y=y;h.keyframe_insert(data_path="location",frame=f)
    if h.animation_data and h.animation_data.action:
        for fc in getattr(h.animation_data.action,"fcurves",[]):
            for k in fc.keyframe_points:k.interpolation="LINEAR"
# Cameras cut every ten seconds and move across the real 3D space.
bpy.ops.object.camera_add();cam=bpy.context.object;scene.camera=cam;cam.data.lens=37
for f,loc in [(1,(4.8,-7,3.2)),(240,(3.4,-5.8,2.7)),(241,(-3.9,-6.5,2.8)),(480,(-2.4,-5.1,2.3)),(481,(1,-8.2,3.8)),(720,(2.5,-6.3,2.7))]:
    y=0 if shot not in (0,6,7) else (-3+6*(f-1)/719 if shot!=7 else 2+5*(f-1)/719)
    cam.location=(loc[0],loc[1]+y,loc[2]);cam.rotation_euler=(Vector((0,y,1.1))-cam.location).to_track_quat("-Z","Y").to_euler()
    cam.keyframe_insert(data_path="location",frame=f);cam.keyframe_insert(data_path="rotation_euler",frame=f)
scene.frame_set(1)
bpy.ops.render.render(animation=True)
subprocess.run(["ffmpeg","-v","error","-y","-framerate","24","-start_number","1","-i",frames.name+"/frame_%04d.png","-c:v","libx264","-pix_fmt","yuv420p","-movflags","+faststart",output],check=True)
frames.cleanup()
