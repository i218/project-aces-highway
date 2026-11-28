"""Build Highway's own transport hardware and stowed rotor geometry."""
from math import cos, sin, tau, sqrt
from pathlib import Path


MEDIA = Path(__file__).resolve().parents[1] / 'Contents/mods/AcesW900/42/media'
DECK = .402
STEEL, CABLE, RUBBER, BLADE, HUB, TIP = 9, 4, 7, 10, 0, 5


def sub(a, b):
    return tuple(x-y for x, y in zip(a,b))


def cross(a, b):
    return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])


def unit(v):
    length = sqrt(sum(x*x for x in v))
    return tuple(x/length for x in v)


class Mesh:
    def __init__(self):
        self.vertices, self.normals, self.uv = [], [], []

    def face(self, points, color):
        for index in range(1,len(points)-1):
            a,b,c = points[0], points[index], points[index+1]
            self.vertices.extend((a,b,c))
            self.normals.append(unit(cross(sub(b,a),sub(c,a))))
            self.uv.extend([((color+.5)/13,.5)]*3)

    def prism(self, lower, upper, color):
        self.face(lower[::-1],color)
        self.face(upper,color)
        for i in range(len(lower)):
            j = (i+1) % len(lower)
            self.face((lower[i], lower[j], upper[j], upper[i]),color)

    def box(self, center, size, color):
        x,y,z = center
        a,b,c = (n/2 for n in size)
        self.prism([(x+dx*a,y+dy*b,z-c) for dx,dy in ((-1,-1),(1,-1),(1,1),(-1,1))],
                   [(x+dx*a,y+dy*b,z+c) for dx,dy in ((-1,-1),(1,-1),(1,1),(-1,1))],color)

    def tube(self, start, end, radius, color, sides=8):
        axis = unit(sub(end,start))
        side = unit(cross((0,0,1) if abs(axis[2]) < .95 else (0,1,0),axis))
        up = cross(axis,side)
        rings = [[tuple(p[k]+radius*(side[k]*cos(i*tau/sides)+up[k]*sin(i*tau/sides)) for k in range(3))
                  for i in range(sides)] for p in (start,end)]
        self.prism(*rings,color)

    def anchor(self, x, y):
        self.box((x,y,DECK),(.105,.14,.056),STEEL)
        self.tube((x-.039,y,DECK+.037),(x+.039,y,DECK+.037),.024,STEEL)
        return (x,y,DECK+.048)

    def cable(self, *points):
        rings = []
        for index,point in enumerate(points):
            direction = unit(sub(points[min(index+1,len(points)-1)],points[max(index-1,0)]))
            side = unit(cross((0,1,0),direction))
            up = cross(direction,side)
            rings.append([tuple(point[k]+.016*(side[k]*cos(i*tau/8)+up[k]*sin(i*tau/8)) for k in range(3))
                          for i in range(8)])
        self.face(rings[0][::-1],CABLE)
        self.face(rings[-1],CABLE)
        for before,after in zip(rings,rings[1:]):
            for i in range(8):
                j = (i+1)%8
                self.face((before[i],before[j],after[j],after[i]),CABLE)
        for start,end in ((points[0],points[1]),(points[-1],points[-2])):
            direction = unit(sub(end,start))
            sleeve = tuple(start[i]+direction[i]*.10 for i in range(3))
            self.tube(start,sleeve,.026,STEEL)

    def secured_airframe(self, routes, extended):
        edge = 1.90 if extended else 1.65
        for station,points in routes:
            self.cable(self.anchor(-edge,station),*((x,station,z) for x,z in points),self.anchor(edge,station))

    def roller(self, x, y, top, width):
        radius = .062
        center = top-radius
        self.box((x,y,DECK+.014),(width+.12,.19,.028),STEEL)
        for side in (-1,1):
            x_end = x+side*(width/2+.024)
            height = center-DECK+.036
            self.box((x_end,y,DECK+height/2),(.042,.13,height),STEEL)
        self.tube((x-width/2,y,center),(x+width/2,y,center),radius,RUBBER,12)

    def cross_tie(self, x, y, top, width, limit=1.60):
        left,right = x-width/2,x+width/2
        self.cable(self.anchor(max(-limit,left-.12),y),(left,y,top),(right,y,top),
                   self.anchor(min(limit,right+.12),y))

    def blade(self, x, y, bottom, length, width, angle=0, tip=False):
        # Angled leading edge, narrow root and squared tip. All vertices are made here.
        outline = [(-.19,-.50),(.18,-.50),(.45,-.36),(.50,.43),(.23,.50),(-.50,.49),(-.47,-.35)]
        points = [(x+u*width*cos(angle)-v*length*sin(angle),
                   y+u*width*sin(angle)+v*length*cos(angle)) for u,v in outline]
        self.prism([(a,b,bottom) for a,b in points],
                   [(a,b,bottom+.052) for a,b in points],BLADE)
        if tip:
            mark_y = y+.40*length*cos(angle)
            mark_x = x-.40*length*sin(angle)
            paint = [(mark_x+u*cos(angle)-v*sin(angle),mark_y+u*sin(angle)+v*cos(angle),bottom+.053)
                     for u,v in ((-.42*width,-.025),(.42*width,-.025),(.42*width,.025),(-.42*width,.025))]
            self.face(paint,TIP)

    def tail_assembly(self,x,y,blades,length,z,angle):
        self.tube((x,y,z),(x,y,z+.125),.15 if blades == 3 else .105,HUB,12)
        for i in range(blades):
            yaw = angle+i*tau/blades
            reach = length/2+.082
            bx,by = x-reach*sin(yaw),y+reach*cos(yaw)
            self.blade(bx,by,z,length,.22 if blades == 3 else .18,yaw,True)
            self.tube((x,y,z+.033),(x-.235*sin(yaw),y+.235*cos(yaw),z+.033),.052,HUB)

    def write(self,name):
        def data(rows):
            return [';'.join(f'{v:.6f}' for v in row)+(';;' if i == len(rows)-1 else ';,')
                    for i,row in enumerate(rows)]

        # Model coordinates are X across, Y up, Z longitudinal, as on the deck mesh.
        corners = [((round(x,6),round(z,6),round(y,6)),uv) for (x,y,z),uv in zip(self.vertices,self.uv)]
        vertices = {corner:index for index,corner in enumerate(dict.fromkeys(corners))}
        face_normals = [(round(x,6),round(z,6),round(y,6)) for x,y,z in self.normals]
        normals = {normal:index for index,normal in enumerate(dict.fromkeys(face_normals))}
        triangle_count = len(face_normals)
        indices = [vertices[corner] for corner in corners]
        faces = [f'3;{indices[i]},{indices[i+2]},{indices[i+1]};'+(';' if i == len(indices)-3 else ',')
                 for i in range(0,len(indices),3)]
        normal_faces = [f'3;{n},{n},{n};'+(';' if i == triangle_count-1 else ',')
                        for i,n in enumerate(normals[normal] for normal in face_normals)]
        path = MEDIA / 'models_X' / (name+'.x')
        path.write_text('\n'.join(['xof 0303txt 0032',f'Mesh {name} {{',f'{len(vertices)};',
            *data([pos for pos,_ in vertices]),f'{triangle_count};',*faces,'MeshNormals {',f'{len(normals)};',
            *data(list(normals)),f'{triangle_count};',*normal_faces,'}','MeshTextureCoords {',f'{len(vertices)};',
            *data([uv for _,uv in vertices]),'}','}'])+'\n',encoding='ascii')


def skid_rotors(mesh, huey):
    length = 6.05 if huey else 6.42
    center = 1.40 if huey else .34
    bottom = .525
    for x in (-.37,.37):
        mesh.blade(x,center,bottom,length,.33 if huey else .35,tip=True)
        for offset in (-2.41,-1.25,1.25,2.41):
            mesh.roller(x,center+offset,bottom,.28)
        for offset in (-1.25,1.25):
            mesh.cross_tie(x,center+offset,bottom+.064,.27)
    x,y = (1.42,4.9) if huey else (1.39,4.9)
    mesh.tail_assembly(x,y,2,1.02,bottom,0)
    for offset in (-.57,.57):
        mesh.roller(x,y+offset,bottom,.20)
        mesh.cross_tie(x,y+offset,bottom+.065,.16)
    if huey:
        mesh.tube((0,2.10,3.01),(0,2.10,3.49),.068,HUB,12)
        mesh.tube((-.27,2.10,3.40),(.27,2.10,3.40),.10,HUB,12)


def nightfang_rotors(mesh, extended):
    x,y = (1.51,4.58) if extended else (1.37,3.55)
    bottom, spacing = (.52,.128) if extended else (.493,.114)
    for side,count in ((-1,3),(1,2)):
        for layer in range(count):
            mesh.blade(x*side,y,bottom+layer*spacing,6.2,.32,tip=True)
        for station in (y-2.17,y+2.18):
            mesh.box((x*side,station,(DECK+bottom)/2),(.36,.23,bottom-DECK),RUBBER)
            for layer in range(count-1):
                mesh.box((x*side,station,bottom+.052+(spacing-.052)/2+spacing*layer),
                         (.33,.19,spacing-.052),RUBBER)
            mesh.cross_tie(x*side,station,bottom+.066+spacing*(count-1),.33,1.87 if extended else 1.60)
    x,y,z = -.20,-4.75,.52
    mesh.tail_assembly(x,y,3,1.43,z,.19)
    for dx,dy in ((0,0),(-.52,-.62),(1.0,-.47)):
        mesh.box((x+dx,y+dy,(DECK+z)/2),(.22,.23,z-DECK),RUBBER)
    mesh.cross_tie(x,y-.08,z+.14,.24)
    mesh.cross_tie(x,y+.18,z+.075,.21)


# Each route follows the taut upper profile of the loaded aircraft at that station.
# Nightfang's front routes explicitly clear both stacks of main blades.
ROUTES = {
    'AH1SuperCobra': (
        (-2.2, ((-0.688, 2.684), (-0.668, 2.705), (-0.573, 2.741), (0.554, 2.742), (0.649, 2.725),
                 (0.688, 2.684),)),
        (1.95, ((-0.42, 2.672), (-0.363, 2.749), (-0.267, 2.836), (0.267, 2.836), (0.363, 2.749),
                 (0.42, 2.672),)),
    ),
    'Cessna172': (
        (-1.35, ((-0.248, 1.886), (-0.038, 2.084), (0, 2.095), (0.038, 2.083), (0.229, 1.899),)),
        (2.65, ((-0.325, 1.666), (-0.172, 1.719), (0, 1.738), (0.172, 1.719), (0.325, 1.665),)),
    ),
    'F16': (
        (-3.06, ((-1.089, 2.602), (-1.07, 2.636), (0, 3.387), (1.07, 2.63),)),
        (2.9, ((-0.84, 2.603), (-0.382, 3.591), (-0.306, 3.68), (-0.229, 3.735), (-0.115, 3.781),
                 (0, 3.795), (0.134, 3.775), (0.229, 3.735), (0.306, 3.679), (0.382, 3.583),
                 (0.84, 2.598),)),
    ),
    'F16Extended': (
        (-1.65, ((-1.08, 2.608), (0, 3.216), (1.058, 2.616), (1.08, 2.585),)),
        (2.3, ((-1.21, 2.506), (-0.151, 3.332), (0, 3.362), (0.151, 3.327), (1.188, 2.507),)),
    ),
    'MH92Nightfang': (
        (-2.78, ((-0.401, 2.699), (-0.287, 2.797), (-0.191, 2.829), (-0.076, 2.837), (0.115, 2.799),
                 (0.229, 2.707),)),
        (3.16, ((-1.509, 0.837), (-0.477, 2.573), (-0.42, 2.647), (-0.287, 2.741), (-0.076, 2.786),
                 (0.115, 2.743), (0.267, 2.632), (1.509, 0.723),)),
    ),
    'MH92NightfangExtended': (
        (-2, ((-0.346, 2.663), (-0.216, 2.761), (-0.086, 2.773), (0.043, 2.755), (0.173, 2.671),)),
        (5, ((-1.663, 0.892), (-0.497, 2.652), (-0.41, 2.74), (-0.324, 2.791), (-0.216, 2.835),
                 (-0.086, 2.855), (0.151, 2.794), (0.238, 2.745), (0.324, 2.661),)),
    ),
    'MidwestHornet': (
        (-1.24, ((-0.134, 2.235), (0, 2.254), (0.057, 2.242),)),
        (1.02, ((-0.057, 2.212), (-0.019, 2.231), (0.134, 2.205),)),
    ),
    'MiG29': (
        (3.45, ((-1.089, 2.729), (-0.382, 4.066), (-0.306, 4.155), (-0.21, 4.216), (0, 4.266),
                 (0.21, 4.216), (0.306, 4.155), (0.382, 4.066), (1.089, 2.729),)),
        (6.5, ((-0.458, 3.085), (-0.382, 3.196), (-0.267, 3.29), (-0.115, 3.352), (0, 3.365),
                 (0.115, 3.352), (0.267, 3.29), (0.382, 3.196), (0.458, 3.085),)),
    ),
    'PA18SuperCub': (
        (-0.6, ((-0.21, 2.264), (0, 2.271), (0.21, 2.264),)),
        (2.6, ((-0.287, 1.87), (-0.153, 1.943), (0, 1.968), (0.153, 1.943), (0.286, 1.871),)),
    ),
    'UH1BHuey': (
        (-0.3, ((-0.287, 1.97), (0, 2.209), (0.286, 1.97),)),
        (2.9, ((-1.31, 1.66), (-1.05, 2.316), (-0.955, 2.408), (-0.382, 2.553), (0.325, 2.557),
                 (0.955, 2.408), (1.05, 2.316), (1.31, 1.66),)),
    ),
}


def build():
    for name,routes in ROUTES.items():
        extended = name.endswith('Extended')
        mesh = Mesh()
        mesh.secured_airframe(routes, extended)
        if name in ('UH1BHuey','AH1SuperCobra'):
            skid_rotors(mesh,name == 'UH1BHuey')
        elif name in ('MH92Nightfang','MH92NightfangExtended'):
            nightfang_rotors(mesh,extended)
        limit_x,limit_y = (1.96,7.92) if extended else (1.71,6.72)
        assert all(abs(x) <= limit_x and -6.72 <= y <= limit_y for x,y,_ in mesh.vertices), name
        mesh.write('AcesW900Tiedowns'+name)


if __name__ == '__main__':
    build()
