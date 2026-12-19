"""VoiceDrop — an original three-key studio instrument for the interactive web demo."""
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
typeface=instantiateVariableFont(TTFont(fontPath),{'wght':525})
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
scene.render.resolution_x=int(os.environ.get('SIZE','1600'))
scene.render.resolution_y=round(scene.render.resolution_x*0.72)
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
ink=mat('Typeset legends',(.019,.019,.021),.4)
cavity=mat('Black recess',(.001,.001,.001),.84)
glass=mat('Smoked glass',(.006,.006,.01),.2,.26)
keycap=mat('Warm grey keycaps',(.654,.631,.597),.41,.04,(105,.23,.013))
capshadow=mat('Key skirt',(.32,.31,.29),.43,.04,(130,.20,.008))
red=mat('Vermilion',(.86,.046,.032),.36,.055,(110,.16,.01))
redside=mat('Coral lower edge',(.48,.016,.009),.36,.035)
white=mat('Ivory on red',(.98,.96,.89),.32)
led=mat('LED',(.9,.014,.004),.28,0,emit=((1,.048,.022),5))
blackmetal=mat('Recessed alloy',(.035,.034,.036),.29,.82)
typeset=mat('Light ink',(.69,.68,.68),.38,.15)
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
# Bevels are real geometry. The seam and chamfer catch separate lights.
box('Underside',0,0,-.08,7.98,3.49,.18,.5,.07,rubber)
box('Lower shell',0,0,0,8.12,3.64,.36,.54,.09,titan)
box('Parting line',0,0,.292,8.115,3.635,.046,.54,.012,rubber)
loft('Upper deck',0,0,[(.318,8.08,3.60,.53),(.342,8.136,3.655,.55),(.54,8.136,3.655,.55),(.58,8.112,3.63,.537),(.607,8.05,3.568,.505),(.612,8.026,3.544,.496)],satin,[0,3],edge)
box('Well chamfer',0,-.524,.607,7.72,2.10,.024,.348,.01,edge)
box('Keyboard well',0,-.524,.612,7.666,2.054,.026,.328,.008,rubber)
box('Inside',0,-.524,.635,7.59,1.975,.012,.29,.005,cavity)
# Smoked glass top strip, tactile speaker perforations, bright power dot.
box('LCD inset',.08,1.095,.61,3.92,.815,.026,.218,.009,edge)
box('LCD frame',.08,1.095,.62,3.876,.782,.031,.201,.012,rubber)
box('OLED glass',.08,1.095,.642,3.816,.729,.026,.188,.01,glass)
dot('Socket',-3.487,1.095,.61,.087,.012,blackmetal)
dot('Signal',-3.487,1.095,.624,.055,.009,led)
text('Wordmark',-3.27,1.095,.613,'VoiceDrop',.26,ink,'LEFT')
for i in range(10):
    for j in range(4):
        x=2.34+i*.143;y=1.095+(j-1.5)*.144
        if (i==0 or i==9) and (j==0 or j==3):continue
        dot('CNC',x,y,.608,.05,.007,edge)
        dot('Grille',x,y+.006,.615,.042,.004,cavity)
keys=[]
def makekey(x,w,name,base,low):
    y=-.524
    shadow=box(name+' surround',x,y,.64,w+.032,1.863,.037,.242,.015,blackmetal)
    start=set(bpy.context.scene.objects)
    loft(name,x,y,[(.40,w-.08,1.74,.223),(.54,w,1.822,.245),(.717,w,1.822,.245),(.755,w-.014,1.809,.242),(.90,w-.065,1.758,.236),(1.015,w-.135,1.69,.224),(1.058,w-.176,1.647,.22),(1.088,w-.24,1.583,.206),(1.1,w-.316,1.507,.193),(1.102,w-.39,1.43,.176)],base,[0,1,2],low)
    z=1.103
    if name=='control':
        stroke(name,[(x-.184,y+.154),(x,y+.353),(x+.184,y+.154)],z,.053,ink)
        text('control',x,y-.30,z,'control',.286,ink)
    elif name=='option':
        stroke(name,[(x-.269,y+.45),(x-.139,y+.45),(x+.094,y+.084),(x+.266,y+.084)],z,.054,ink)
        stroke(name,[(x+.055,y+.45),(x+.266,y+.45)],z,.054,ink)
        text('option',x,y-.30,z,'option',.286,ink)
    else:
        # The same silhouette as the app icon, modelled on the long key.
        x0=x;y0=y
        box('Mic',x,y+.103,z-.002,.288,.513,.01,.144,.002,white)
        pts=[(x-.243,y+.083)]+[(x+.243*cos(a),y+.008+.243*sin(a)) for a in [pi+i*pi/30 for i in range(31)]]+[(x+.243,y+.083)]
        stroke('Pickup',pts,z,.052,white)
        stroke('Staff',[(x,y-.235),(x,y-.39)],z,.066,white)
        for s in (-1,1):
            stroke('Level',[(x+s*.374,y-.074),(x+s*.374,y+.192)],z,.055,white)
        for s in (-1,1):
            stroke('Dash',[(x+s*.87,y),(x+s*1.22,y)],z,.023,white)
    objs=list(set(bpy.context.scene.objects)-start);keys.append([(o,o.location.z) for o in objs])
makekey(-2.796,1.785,'control',keycap,capshadow)
makekey(-.887,1.785,'option',keycap,capshadow)
makekey(1.903,3.593,'space',red,redside)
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
cam.location=(float(os.getenv('CX','-4.1')),-9.5,float(os.getenv('CZ','13.3')))
v=(Vector((0,0,.485))-cam.location).to_track_quat('-Z','Y')
cam.rotation_euler=v.to_euler()
data.type='ORTHO';data.ortho_scale=float(os.getenv('SCALE','9.7'))
scene.camera=cam
bpy.context.view_layer.update()
def project(v):
    p=world_to_camera_view(scene,cam,Vector(v))
    return [round(p.x,6),round(1-p.y,6)]
prefix=os.getenv('PREFIX','hi')
meta={'topLeft':project((-1.711,1.352,.675)),'topRight':project((1.871,1.352,.675)),'bottomLeft':project((-1.711,.838,.675)),'keys':[project((x,-.524,1.103)) for x in [-2.796,-.887,1.903]]}
(root/(prefix+'.json')).write_text(json.dumps(meta))
print('Projection',meta,flush=True)
for frame in os.getenv('STEPS','0,5,1,2,3,4').split(','):
    t=int(frame)
    for j,objs in enumerate(keys):
        for o,z in objs:o.location.z=z-.317*min(1,max(0,(t-j)/3))
    scene.render.filepath=str(root/(prefix+str(t)+'.png'))
    bpy.ops.render.render(write_still=True)
