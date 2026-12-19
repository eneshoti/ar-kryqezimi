#!/usr/bin/env python3
"""Normalises the source USDZ assets for RealityKit.

For every model in AssetSource/usdz_original it produces Resources/Models/<name>.usdz that is
  * Y-up, metres, front toward -Z, base at y = 0, centred on X/Z (explicit transform, no reliance on upAxis handling)
  * textures converted from WebP/EXR to PNG/JPEG (the only formats USDZ/RealityKit supports reliably)
Requires: pip install usd-core numpy pillow
"""
import os, re, shutil, zipfile, math
import numpy as np
from pxr import Usd, UsdGeom, Gf, Sdf, UsdUtils
def load(path):
    st = Usd.Stage.Open(path)
    cache = UsdGeom.XformCache(Usd.TimeCode.Default())
    pts_all=[]
    for p in st.Traverse():
        if p.IsA(UsdGeom.Mesh):
            m=UsdGeom.Mesh(p)
            pts=m.GetPointsAttr().Get()
            if not pts: continue
            M=cache.GetLocalToWorldTransform(p)
            a=np.array([list(M.Transform(Gf.Vec3d(*v))) for v in pts])
            pts_all.append(a)
    return np.vstack(pts_all)

HERE=os.path.dirname(os.path.abspath(__file__))
SRC=os.path.join(HERE,'..','AssetSource','usdz_original'); OUT=os.path.join(HERE,'..','Resources','Models')
os.makedirs(SRC,exist_ok=True)
# name: (front direction in ORIGINAL Z-up coords, target real size in metres, which dimension: 'length'|'height'|'footprint')
CFG={
 'kiri':((1,0,0),'length',4.2), 'jeep':((0,-1,0),'length',4.8), 'zuk':((0,-1,0),'length',4.4), 'tata':((0,-1,0),'length',6.2),
 'isuzu':((0,-1,0),'length',8.0), 'moto':((0,-1,0),'length',2.0),
 'apartment':((0,-1,0),'footprint',12.0), 'panelki':((0,-1,0),'footprint',14.0), 'shop':((0,-1,0),'footprint',8.0),
 'house':((0,-1,0),'footprint',8.0), 'icecream':((0,-1,0),'footprint',6.0),
 'tree':((0,-1,0),'height',6.0), 'bench':((0,-1,0),'length',1.8), 'streetlight':((0,-1,0),'height',6.0),
 'stopsign':((0,-1,0),'height',2.2), 'trafficlight':((0,-1,0),'height',3.6),
}
ZUP2YUP=np.array([[1,0,0],[0,0,1],[0,-1,0]],float)
def yaw(t):
    c,s=math.cos(t),math.sin(t); return np.array([[c,0,s],[0,1,0],[-s,0,c]],float)
for name,(front,mode,target) in CFG.items():
    src=f'{SRC}/{name}.usdz'; work=f'/tmp/ar_norm/{name}'; shutil.rmtree(work,ignore_errors=True); os.makedirs(work)
    with zipfile.ZipFile(src) as z: z.extractall(work); names=z.namelist()
    root=[n for n in names if n.lower().endswith(('.usdc','.usda','.usd'))][0]
    # --- convert unsupported textures (webp/exr) to png/jpg and rewrite asset paths ---
    from PIL import Image
    mapping={}
    for n in names:
        low=n.lower()
        if low.endswith('.webp'):
            im=Image.open(f'{work}/{n}'); base=n[:-5]
            if im.mode in ('RGBA','LA') and im.getchannel('A').getextrema()[0]<255:
                new=base+'.png'; im.convert('RGBA').save(f'{work}/{new}')
            else:
                new=base+'.jpg'; im.convert('RGB').save(f'{work}/{new}',quality=92)
            mapping[n]=new
        elif low.endswith('.exr'):
            m=re.search(r'color_([0-9A-Fa-f]{6})',n); hexs=m.group(1) if m else '808080'
            rgb=tuple(int(hexs[i:i+2],16) for i in (0,2,4)); new=n[:-4]+'.png'
            Image.new('RGB',(4,4),rgb).save(f'{work}/{new}'); mapping[n]=new
    if mapping:
        lay=Sdf.Layer.FindOrOpen(f'{work}/{root}')
        def fix(p):
            q=p[2:] if p.startswith('./') else p
            return ('./' if p.startswith('./') else '')+mapping.get(q,q)
        UsdUtils.ModifyAssetPaths(lay,fix); lay.Save()
        for old in mapping: os.remove(f'{work}/{old}')
    P=load(src)                       # points in original (Z-up) world coords
    fz=ZUP2YUP@np.array(front,float)  # front after Z-up->Y-up
    # yaw so that front -> -Z. yaw(t) maps -Z to (sin t... ) solve numerically
    best=min(np.linspace(0,2*math.pi,721),key=lambda t:np.linalg.norm(yaw(t)@fz-np.array([0,0,-1.0])))
    R=yaw(best)@ZUP2YUP
    Q=(R@P.T).T; ext=Q.max(0)-Q.min(0)
    ref={'length':ext[2],'height':ext[1],'footprint':max(ext[0],ext[2])}[mode]
    s=target/ref
    Q=Q*s; mn,mx=Q.min(0),Q.max(0)
    t=np.array([-(mn[0]+mx[0])/2,-mn[1],-(mn[2]+mx[2])/2])
    A=np.eye(4); A[:3,:3]=s*R; A[:3,3]=t
    wrap=f'{work}/model.usda'
    st=Usd.Stage.CreateNew(wrap); UsdGeom.SetStageUpAxis(st,UsdGeom.Tokens.y); UsdGeom.SetStageMetersPerUnit(st,1.0)
    x=UsdGeom.Xform.Define(st,'/Model'); st.SetDefaultPrim(x.GetPrim())
    x.AddTransformOp().Set(Gf.Matrix4d(A.T.tolist()))
    x.GetPrim().GetReferences().AddReference('./'+root)
    st.GetRootLayer().Save()
    out=f'{OUT}/{name}.usdz'
    if os.path.exists(out): os.remove(out)
    ok=UsdUtils.CreateNewUsdzPackage(Sdf.AssetPath(wrap),out)
    # verify
    V=load(out); e=V.max(0)-V.min(0)
    print(f"{name:13s} ok={ok} ext(m) X={e[0]:.2f} Y={e[1]:.2f} Z={e[2]:.2f} minY={V.min(0)[1]:.3f} cx={(V.max(0)[0]+V.min(0)[0])/2:.3f} cz={(V.max(0)[2]+V.min(0)[2])/2:.3f} up={UsdGeom.GetStageUpAxis(Usd.Stage.Open(out))} size={os.path.getsize(out)/1e6:.2f}MB")
