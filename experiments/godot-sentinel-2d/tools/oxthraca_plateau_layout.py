"""Playable O3 plateau revision. Coordinates in 16px tiles.
Keeps all 61 original building records, but moves them into a single irregular
fortified hill. The original concept JSON remains untouched as provenance.
"""
import math

# Clockwise ruined perimeter. Gap segments are intentional, not omitted wherever
# a random trail crosses. Both entrances are on the gentler landward slopes.
RIM = [(35,55),(36,49),(39,44),(40,39),(46,36),(51,33),(58,34),
       (63,30),(72,32),(77,35),(84,34),(92,37),(96,36),(101,40),
       (105,46),(108,52),(106,60),(109,64),(103,71),(96,74),(89,79),
       (80,80),(73,83),(69,82),(65,82),(60,81),(54,77),(47,76),
       (42,71),(38,66),(35,59)]
OPENINGS = {((69,82),(65,82)), ((35,59),(35,55))}
PORTALS = [(35,57),(67,82)]
ALTAR = (94.,42.)
BATH = (93.,69.)
FIELDS = [(39.,96.,7.6,4.0,-.17),(55.,95.,6.9,3.8,-.25),(47.,105.,9.2,4.1,-.12),
          (149.,87.,8.5,4.0,.22),(164.,91.,7.2,4.4,.15),(151.,98.,9.3,4.5,.19)]
FORD_Y = 107.0

def river_center(y):
    # A meandering natural channel, far below the eastern scarp.
    import numpy as np
    return 127 + 5.2*np.sin(y/9.9) + 2.8*np.sin(y/4.7+.6)

def river_half_width(y):
    import numpy as np
    return 1.28 + .36*np.sin(y/5.6+.7) + .21*np.sin(y/2.5) + .24*np.cos(y/11)

def revised_layout(source):
    L=source
    # Compact compounds, not a row-by-row distribution. Each existing model
    # occupies a different footprint and retains its original kind and role.
    locations = [
       (43,47),(47,43),(48,38),(46,51),(51,48),(54,44),(44,55),
       (57,45),(57,50),(61,42),(54,38),(67,40),(70,45),(75,39),
       (79,43),(84,39),(84,48),(82,52),(77,48),(74,55),(71,51),
       (59,57),(55,60),(51,56),(48,61),(51,66),(44,65),(55,70),
       (83,67),(87,62),(91,58),(95,53),(79,36),(65,35),(42,41),
       (39,51),(40,62),(60,76),(74,73),(78,69),
       (89,46),(91,50),(99,48),(101,53),(96,61),(99,66),(89,72),
       (85,75),(99,57),(98,44),(87,53),(95,57),
       (69,61),(46,70),(51,73),(40,57),(103,49),BATH,
       (59,66),(75,64),(81,60)
    ]
    assert len(locations)==len(L['structures'])==61
    for s,(x,y) in zip(L['structures'],locations):
        s.update(x=float(x),y=float(y))
    L['walls']={}  # new single irregular perimeter, detailed segments below
    L['gates']=[[67,82,'S']]
    L['streets']={
        'western_spine':[[35,57],[42,57],[48,53],[54,53],[60,54],[65,55],
                         [72,58],[80,56],[88,57],[95,55],[103,56]],
        'southern_spine':[[67,82],[66,76],[63,71],[64,65],[65,61],[65,55],[64,48],[63,40],[61,35]],
        'storage_lane':[[63,71],[57,74],[53,69],[46,67],[43,61],[42,57]],
        'upper_lane':[[48,53],[52,49],[53,42],[59,39],[63,40],[70,48],[76,50],[80,56]],
        'east_lane':[[80,56],[84,61],[88,65],[91,68],[96,72],[99,68],[103,61],[103,56]],
        'sanctuary_lane':[[88,57],[86,49],[90,44],[93,45],[100,45]],
        'ridge_lane':[[65,61],[71,66],[77,65],[84,61]],
    }
    L['main_streets']=['western_spine','southern_spine']
    L['road']=[[83,118],[81,112],[76,107],[72,101],[69,92],[68,87],[67,82]]
    L['tracks']={'west-track':[[0,59],[12,60],[21,56],[27,58],[35,57]],
                 'southern_fields':[[76,107],[101,108],[117,107],[134,107],[145,103],[153,99]],
                 'southwestern_fields':[[72,101],[63,101],[55,100],[47,100],[38,97]]}
    L['exits']={'west-track':[1,59],'south-track':[83,118]}
    L['spawn']=[83,114]
    L['orchard']=[85,85]
    L['shrine']=[87,41]
    L['discoveries'].update({
      'oxthraca-ruins.discovery.cold-hearth':[69,61],
      'oxthraca-ruins.discovery.chief-house':[61,42],
      'oxthraca-ruins.discovery.old-granary':[48.5,71.5],
      'oxthraca-ruins.discovery.forge':[40,57],
      'oxthraca-ruins.discovery.lookout':[103,49],
      'oxthraca-ruins.discovery.gate-stone':[67,82],
      'oxthraca-ruins.discovery.hidden-cleft':[96,39],
      'oxthraca-ruins.discovery.cairn':L['shrine'],
      'oxthraca-ruins.discovery.overgrown-orchard':L['orchard'],
      'oxthraca-ruins.discovery.abandoned-cart':[78,109]})
    return L

def rim_segments():
    # Short eroded stretches along a hand-drawn terrain-following route.
    # No perfect circles or orphaned walls. The two opening endpoints are exact.
    for a,b in zip(RIM,RIM[1:]+RIM[:1]):
        if (a,b) in OPENINGS:
            continue
        length=math.dist(a,b)
        n=max(1,math.ceil(length/1.30))
        points=[a]
        for j in range(1,n):
            u=j/n
            shift=math.sin(j*2.7+a[0]*.91+a[1])*.20
            points.append((a[0]+(b[0]-a[0])*u-(b[1]-a[1])/length*shift,
                           a[1]+(b[1]-a[1])*u+(b[0]-a[0])/length*shift))
        points.append(b)
        for p,q in zip(points,points[1:]):
            yield p,q
