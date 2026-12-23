# build_bundle.py <shader dir> <Firefly's fireflybundle.ksp> <out file> [-DNAME=1 ...]
# Recompiles the 8 Direct3D 11 programs of Firefly's glow shader and writes a bundle with that shader only.
# None of Firefly's textures, materials or prefabs end up in the output.
# Needs: pip install UnityPy lz4, and fxc.exe from the Windows SDK (set FXC if it is somewhere else)
import UnityPy,sys,struct,subprocess,os,hashlib,lz4.block
from concurrent.futures import ThreadPoolExecutor
FXC=os.environ.get("FXC") or r"C:\Program Files (x86)\Windows Kits\10\bin\10.0.26100.0\x64\fxc.exe"
sd,inp,out=sys.argv[1:4]; defs=[a.replace('-D','/D') for a in sys.argv[4:]]
P=[('GlowPass','vert','vs'),('GlowPass','frag','ps'),('MainPass','gs_vert','vs'),('MainPass','gs_frag','ps'),('MainPass','gs_geom','gs'),('BowshockPass','gs_vert','vs'),('BowshockPass','gs_frag','ps'),('BowshockPass','gs_geom','gs')]
def comp(i):
    f,e,t=P[i]; src=os.path.join(sd,f'_{f}_{i}.hlsl')
    open(src,'w').write('#include "UnityCG.cginc"\n#include "CommonFunctions.cginc"\n#include "EffectPasses/%s.cginc"\n'%f)
    o=os.path.join(sd,f'new{i}.dxbc')
    r=subprocess.run([FXC,'/nologo','/O3','/T',t+'_4_0','/E',e,*defs,'/Fo',o,'/Fc',o+'.asm',src],capture_output=True,text=True)
    os.remove(src)
    if r.returncode: raise SystemExit(f'{f}/{e}:\n'+r.stdout+r.stderr)
    r2=subprocess.run([FXC,'/nologo','/dumpbin','/Qstrip_reflect','/Qstrip_debug','/Fo',o,o],capture_output=True,text=True)
    if r2.returncode: raise SystemExit(r2.stdout+r2.stderr)
    return open(o,'rb').read()
with ThreadPoolExecutor(8) as ex: new=list(ex.map(comp,range(8)))
env=UnityPy.load(inp)
for o in env.objects:
    if o.type.name!='Shader': continue
    t=o.read_typetree()
    if t['m_ParsedForm']['m_Name']!='Firefly/Firefly': continue
    assert t['platforms'][0]==4
    blob=bytes(t['compressedBlob']); segs=[]
    for k in range(len(t['platforms'])):
        a=t['offsets'][k][0]; segs.append(blob[a:a+t['compressedLengths'][k][0]])
    d=lz4.block.decompress(segs[0],uncompressed_size=t['decompressedLengths'][0][0])
    n=struct.unpack_from('<i',d)[0]; ents=[struct.unpack_from('<3i',d,4+12*i) for i in range(n)]
    body=b''; hdr=4+12*n; tab=[]
    for i,(a,l,z) in enumerate(ents):
        e=d[a:a+l]; j=e.find(b'DXBC'); size=struct.unpack_from('<I',e,j+24)[0]
        ln=struct.unpack_from('<i',e,j-10)[0]; assert ln==size+6,(i,ln,size)
        end=(j+size+3)&~3
        ne=e[:j-10]+struct.pack('<i',len(new[i])+6)+e[j-6:j]+new[i]; ne+=b'\0'*(-len(ne)%4); ne+=e[end:]
        tab.append((hdr+len(body),len(ne),z)); body+=ne
    d2=struct.pack('<i',n)+b''.join(struct.pack('<3i',*x) for x in tab)+body
    segs[0]=lz4.block.compress(d2,mode='high_compression',compression=9,store_size=False)
    off=0
    for k,s in enumerate(segs): t['offsets'][k][0]=off; t['compressedLengths'][k][0]=len(s); off+=len(s)
    t['decompressedLengths'][0][0]=len(d2); t['compressedBlob']=type(t['compressedBlob'])(b''.join(segs)) if not isinstance(t['compressedBlob'],list) else list(b''.join(segs))
    o.save_typetree(t)
# keep the shader and the bundle's own index, drop everything else
NAME='fireflysmooth.shader'; sf=next(o for o in env.objects if o.type.name=='AssetBundle').assets_file
keep={}
for pid,o in list(sf.objects.items()):
    if o.type.name=='Shader' and o.read_typetree()['m_ParsedForm']['m_Name']=='Firefly/Firefly': keep[pid]=o; shader=pid
    elif o.type.name=='AssetBundle': keep[pid]=o; index=o
sf.objects.clear(); sf.objects.update(keep)
t=index.read_typetree(); ref={'m_FileID':0,'m_PathID':shader}
t['m_Name']=t['m_AssetBundleName']=NAME; t['m_PreloadTable']=[ref]; t['m_Dependencies']=[]
t['m_Container']=[(k,dict(v,preloadIndex=0,preloadSize=1,asset=ref)) for k,v in t['m_Container'] if k.endswith('fireflyshader.shader')]
assert len(t['m_Container'])==1; index.save_typetree(t)
# a name of its own inside too: Unity refuses two loaded bundles with the same one
f=env.file; cab='CAB-'+hashlib.md5(NAME.encode()).hexdigest(); old=next(k for k,v in f.files.items() if v is sf)
f.files={cab:sf}; sf.name=cab
open(out,'wb').write(f.save(packer='lz4'))
print('ok',[len(x) for x in new])
