"""Pack static triangle meshes with named pivots using macOS USD tools."""
from pathlib import Path
from shutil import copyfile
from subprocess import run
from tempfile import TemporaryDirectory
from mesh import add, sub, cross, unit


def vector(p):
    return '(' + ','.join(f'{v:.7g}' for v in p) + ')'


def normals(vertices, triangles):
    sums = [(0, 0, 0)] * len(vertices)
    for a, b, c in triangles:
        normal = unit(cross(sub(vertices[b], vertices[a]), sub(vertices[c], vertices[a])))
        for i in (a, b, c):
            sums[i] = add(sums[i], normal)
    return map(unit, sums)


def write_layer(model, file):
    def emit(s):
        print(s, file=file)

    def part(name):
        parent, pos = model.parts[name]
        emit(f'def Xform "{name}" {{')
        if parent:
            emit('double3 xformOp:translate = ' + vector(pos))
            emit('uniform token[] xformOpOrder = ["xformOp:translate"]')
        for (group, paint), (verts, faces) in model.meshes.items():
            if group != name:
                continue
            emit(f'def Mesh "P_{group}_{paint}" (prepend apiSchemas = ["MaterialBindingAPI"]) {{')
            emit('int[] faceVertexCounts = [' + ','.join(['3']*len(faces)) + ']')
            emit('int[] faceVertexIndices = [' + ','.join(str(i) for f in faces for i in f) + ']')
            emit('point3f[] points = [' + ','.join(map(vector,verts)) + ']')
            emit('normal3f[] normals = [' + ','.join(map(vector,normals(verts,faces))) +
                 '] (interpolation = "vertex")')
            uv = ((x+.51*y, z-.924*y) for x,y,z in verts)
            emit('texCoord2f[] primvars:st = [' + ','.join(map(vector,uv)) +
                 '] (interpolation = "vertex")')
            emit('uniform token subdivisionScheme = "none"')
            emit(f'rel material:binding = </Root/M_{paint}>')
            emit('}')
        for child, (owner, _) in model.parts.items():
            if owner == name:
                part(child)
        if not parent:
            for key, (rgb, rough, metal, alpha) in model.paints.items():
                emit(f'def Material "M_{key}" {{')
                emit(f'token outputs:surface.connect = </Root/M_{key}/PBR.outputs:surface>')
                emit('def Shader "PBR" {')
                emit('uniform token info:id = "UsdPreviewSurface"')
                emit('color3f inputs:diffuseColor = ' + vector(rgb))
                emit(f'float inputs:metallic = {metal}')
                emit(f'float inputs:roughness = {rough}')
                emit(f'float inputs:opacity = {alpha}')
                emit('token outputs:surface\n}\n}')
        emit('}')

    emit('#usda 1.0\n(\ndefaultPrim = "Root"\nmetersPerUnit = 1\nupAxis = "Y"\n)')
    part('Root')


def pack(model, destination):
    with TemporaryDirectory() as tmp:
        with open(Path(tmp)/'model.usda', 'w') as file:
            write_layer(model, file)
        run(['/usr/bin/usdcat', 'model.usda', '-o', 'model.usdc'], cwd=tmp, check=True)
        run(['/usr/bin/usdzip', 'model.usdz', 'model.usdc'], cwd=tmp, check=True)
        destination.parent.mkdir(exist_ok=True, parents=True)
        copyfile(Path(tmp)/'model.usdz', destination)
        print(destination.name, sum(len(f) for _,f in model.meshes.values()), 'triangles', flush=True)
