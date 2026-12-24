import json,struct
from array import array
TC={5121:'B',5126:'f',5123:'H'};NC={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
def load(path):
    raw=open(path,'rb').read(); jl=struct.unpack('<I',raw[12:16])[0]; J=json.loads(raw[20:20+jl]); b=raw[28+jl:]
    def acc(i):
        a=J['accessors'][i]; v=J['bufferViews'][a['bufferView']]; o=v.get('byteOffset',0); n=NC[a['type']]; t=array(TC[a['componentType']]); t.frombytes(b[o:o+a['count']*n*t.itemsize]); t=list(t)
        return [tuple(t[k:k+n]) for k in range(0,len(t),n)]
    return J,acc
