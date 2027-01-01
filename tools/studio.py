"""VoiceDrop — a single microphone key for the interactive web demo."""
import bpy, json, os
from math import sin, cos, pi
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view
from pathlib import Path
root=Path(__file__).resolve().parent.parent / "build" / "studio"
root.mkdir(exist_ok=True, parents=True)
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
fontPath=Path(__file__).resolve().parent.parent / 'docs' / 'assets' / 'geist.woff2'
typeface=instantiateVariableFont(TTFont(fontPath),{'wght':560})
typeface.flavor=None
typeface.save(root/'Medium.ttf')
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.render.engine='CYCLES'
scene.cycles.samples=int(os.environ.get('SAMPLES','24'))
scene.cycles.use_denoising=True
scene.render.threads_mode='FIXED'
scene.render.threads=8
scene.cycles.max_bounces=5
scene.cycles.transparent_max_bounces=6
scene.cycles.use_adaptive_sampling=True
scene.render.resolution_x=int(os.environ.get('SIZE','1280'))
scene.render.resolution_y=round(scene.render.resolution_x*0.94)
scene.render.resolution_percentage=100
scene.render.film_transparent=True
scene.render.image_settings.file_format='PNG'
scene.render.image_settings.color_mode='RGBA'
scene.view_settings.view_transform='AgX'
scene.view_settings.look='AgX - Medium High Contrast'
scene.world=bpy.data.worlds.new('Studio')
scene.world.use_nodes=True
scene.world.node_tree.nodes["Background"].inputs[0].default_value=(.12,.13,.15,1)
scene.world.node_tree.nodes["Background"].inputs[1].default_value=.56
def mat(name,col,r=.32,m=0.,noise=None,emit=None):
    x=bpy.data.materials.new(name);x.use_nodes=True
    n=x.node_tree.nodes; bs=n.get('Principled BSDF')
    bs.inputs['Base Color'].default_value=(*col,1)
    bs.inputs['Roughness'].default_value=r
    bs.inputs['Metallic'].default_value=m
    if noise:
        a=n.new('ShaderNodeTexNoise');a.inputs['Scale'].default_value=noise[0]
        a.inputs['Detail'].default_value=1.5;a.inputs['Roughness'].default_value=.69
        b=n.new('ShaderNodeBump');b.inputs['Strength'].default_value=noise[1];b.inputs['Distance'].default_value=noise[2]
        t=n.new('ShaderNodeTexCoord')
        x.node_tree.links.new(t.outputs['Object'],a.inputs['Vector'])
        x.node_tree.links.new(a.outputs['Fac'],b.inputs['Height'])
        x.node_tree.links.new(b.outputs['Normal'],bs.inputs['Normal'])
    if emit:
        bs.inputs['Emission Color'].default_value=(*emit[0],1)
        bs.inputs['Emission Strength'].default_value=emit[1]
    return x
titan=mat('Machined graphite',(.148,.148,.165),.32,.84,(170,.22,.012))
edge=mat('Polished chamfers',(.58,.55,.52),.24,.88)
satin=mat('Satin anodised aluminium',(.31,.309,.325),.31,.77,(210,.25,.009))
rubber=mat('Black gasket',(.008,.008,.01),.58,.05)
cavity=mat('Black recess',(.001,.001,.001),.84)
glass=mat('Smoked glass',(.006,.006,.01),.2,.26)
red=mat('Vermilion',(.93,.037,.021),.36,.055,(110,.16,.01))
redside=mat('Coral lower edge',(.48,.016,.009),.36,.035)
white=mat('Ivory on red',(.98,.96,.89),.32)
led=mat('LED',(.9,.014,.004),.28,0,emit=((1,.048,.022),5))
blackmetal=mat('Recessed alloy',(.035,.034,.036),.29,.82)
def attach(mesh,name,material):
    ob=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(ob)
    if material:ob.data.materials.append(material)
    return ob
def rounded(w,h,r,N=18):
    return [(sx*(w/2-r)+r*cos(a),sy*(h/2-r)+r*sin(a))
       for j,(sx,sy) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)])
       for i in range(N+1) for a in [pi*.5*(j+i/N)]]
def loft(name,x,y,profile,material,rims=(),edges=None):
    verts=[];faces=[];N=18;ct=(N+1)*4
    for z,w,h,r in profile:
        pts=rounded(w,h,min(r,min(w,h)*.4999),N);verts.extend((a,b,z) for a,b in pts)
    faces.append(tuple(reversed(range(ct))))
    for j in range(len(profile)-1):
        for i in range(ct):
            p=j*ct+i;q=j*ct+(i+1)%ct
            faces.append((p,q,q+ct,p+ct))
    faces.append(tuple(range(len(verts)-ct,len(verts))))
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(verts,[],faces);mesh.update()
    obj=attach(mesh,name,material);obj.location=(x,y,0)
    if edges: mesh.materials.append(edges)
    for i,f in enumerate(mesh.polygons):
        if i>0 and i<len(faces)-1:
            f.use_smooth=True
            if (i-1)//ct in rims:f.material_index=1
    return obj
def box(name,x,y,z,w,h,d,r,b,material):
    prof=[]
    for i in range(6):
        a=i*pi/10;t=b*(1-sin(a))
        prof.append((z+b*(1-cos(a)),w-2*t,h-2*t,max(.001,r-t)))
    for i in range(6):
        a=i*pi/10;t=b*(1-cos(a))
        prof.append((z+d-b+b*sin(a),w-2*t,h-2*t,max(.001,r-t)))
    return loft(name,x,y,prof,material)
def dot(name,x,y,z,r,h,material):
    bpy.ops.mesh.primitive_cylinder_add(vertices=32,radius=r,depth=h,location=(x,y,z+h/2))
    o=bpy.context.object;o.name=name;o.data.materials.append(material)
    a=o.modifiers.new('Fine edge','BEVEL');a.width=min(h*.35,r*.2);a.segments=3
    return o
def stroke(name,xy,z,w,material,closed=False):
    curve=bpy.data.curves.new(name,'CURVE');curve.dimensions='3D'
    curve.bevel_depth=w/2;curve.bevel_resolution=5;curve.use_fill_caps=True
    spline=curve.splines.new('POLY');spline.points.add(len(xy)-1)
    for p,(x,y) in zip(spline.points,xy):p.co=(x,y,z,1)
    spline.use_cyclic_u=closed
    o=attach(curve,name,material)
    if not closed:
        for x,y in [xy[0],xy[-1]]:
            bpy.ops.mesh.primitive_uv_sphere_add(segments=12,ring_count=8,radius=w/2,location=(x,y,z))
            bpy.context.object.data.materials.append(material)
    return o
font=bpy.data.fonts.load(str(root/'Medium.ttf'))
def text(name,x,y,z,content,size,material,align='CENTER'):
    f=bpy.data.curves.new(name,'FONT');f.font=font;f.size=size;f.body=content
    f.align_x=align;f.align_y='CENTER';f.resolution_u=12;f.extrude=.0006
    o=attach(f,name,material);o.location=(x,y,z);return o
# A single stepped key in a satin shell. The LED and display stay on the deck.
box('Underside',0,0,-.105,4.35,3.90,.20,.55,.09,rubber)
box('Lower shell',0,0,0,4.54,4.09,.42,.62,.105,titan)
box('Parting line',0,0,.352,4.542,4.092,.04,.625,.012,rubber)
loft('Upper deck',0,0,[(.378,4.51,4.06,.60),(.402,4.564,4.115,.635),(.64,4.564,4.115,.635),(.68,4.54,4.09,.62),(.707,4.49,4.03,.59),(.712,4.46,4.0,.56)],satin,[0,3],edge)
y=-.54
box('Well chamfer',0,y,.709,4.07,2.61,.024,.442,.01,edge)
box('Keyboard well',0,y,.714,4.005,2.55,.026,.416,.008,rubber)
box('Inside',0,y,.736,3.93,2.49,.012,.398,.005,cavity)
box('LCD inset',-.094,1.438,.71,3.01,.776,.026,.218,.009,edge)
box('LCD frame',-.094,1.438,.72,2.96,.737,.031,.201,.012,rubber)
box('OLED glass',-.094,1.438,.743,2.89,.68,.026,.188,.01,glass)
dot('Socket',-1.872,1.438,.71,.086,.012,blackmetal)
dot('Signal',-1.872,1.438,.724,.058,.012,led)
for i in range(3):
    for j in range(4):
        x=1.64+i*.139;y0=1.438+(j-1.5)*.14
        if i==2 and j==3:continue
        dot('CNC',x,y0,.708,.05,.007,edge)
        dot('Grille',x,y0+.006,.715,.043,.004,cavity)
box('Key surround',0,y,.74,3.855,2.398,.037,.38,.015,blackmetal)
start=set(scene.objects)
loft('Fn',0,y,[(.52,3.68,2.25,.35),(.69,3.81,2.36,.372),(.842,3.81,2.36,.372),(.89,3.79,2.34,.365),(1.12,3.716,2.27,.35),(1.242,3.642,2.196,.342),(1.30,3.586,2.14,.33),(1.34,3.522,2.076,.312),(1.36,3.45,2.004,.292),(1.364,3.37,1.924,.27)],red,[0,1,2],redside)
z=1.366
k=1.55
box('Mic',0,y+.103*k,z-.002,.288*k,.513*k,.011,.144*k,.002,white)
pts=[(-.243*k,y+.083*k)]+[(.243*k*cos(a),y+k*(.008+.243*sin(a))) for a in [pi+i*pi/36 for i in range(37)]]+[(.243*k,y+.083*k)]
stroke('Pickup',pts,z,.052*k,white)
stroke('Staff',[(0,y-.235*k),(0,y-.39*k)],z,.066*k,white)
for side in (-1,1):
    stroke('Level',[(side*.374*k,y-.074*k),(side*.374*k,y+.192*k)],z,.055*k,white)
text('Fn legend',-1.30,y-.59,z,'fn',.39,white)
key=[(o,o.location.z) for o in set(scene.objects)-start]
def area(name,pos,aim,power,size,color,h=None):
    data=bpy.data.lights.new(name,'AREA');data.energy=power;data.shape='RECTANGLE'
    data.size=size;data.size_y=h or size;data.color=color
    ob=attach(data,name,None);ob.location=pos;ob.rotation_euler=(Vector(aim)-ob.location).to_track_quat('-Z','Y').to_euler();return ob
area('Softbox',(-4,-4.1,8),(0,0,.5),840,6.7,(1,.917,.85),4.4)
area('Horizon',(1,5.5,3.5),(0,0,.4),680,7.6,(.82,.86,1),.88)
area('Front strip',(2,-7,.1),(0,0,.5),115,5.4,(.8,.84,1),.65)
area('Cool edge',(-5,2,2),(-1,0,.5),160,3.2,(.88,.91,1),1)
area('Red rim',(6,.5,.7),(2,0,.4),184,3.4,(1,.093,.05),1.2)
data=bpy.data.cameras.new('Product');cam=attach(data,'Camera',None)
cam.location=(float(os.getenv('CX','-4.8')),-9.5,float(os.getenv('CZ','11.6')))
v=(Vector((0,0,.65))-cam.location).to_track_quat('-Z','Y')
cam.rotation_euler=v.to_euler()
data.type='ORTHO';data.ortho_scale=float(os.getenv('SCALE','6.7'))
scene.camera=cam
bpy.context.view_layer.update()
def project(v):
    p=world_to_camera_view(scene,cam,Vector(v))
    return [round(p.x,6),round(1-p.y,6)]
prefix=os.getenv('PREFIX','hi')
meta={'topLeft':project((-1.415,1.659,.78)),'topRight':project((1.227,1.659,.78)),'bottomLeft':project((-1.415,1.217,.78))}
(root/(prefix+'.json')).write_text(json.dumps(meta))
print('Projection',meta,flush=True)
for frame in os.getenv('STEPS','0,5,1,2,3,4').split(','):
    t=int(frame)
    for o,z in key: o.location.z=z-.411*t/5
    scene.render.filepath=str(root/(prefix+str(t)+'.png'))
    bpy.ops.render.render(write_still=True)
