"""Original 72x56 mounted Roman pixel sprite, 8 gait frames + idle/windup/strike/fallen.
Run from the Godot experiment directory. No external source art.
"""
from pathlib import Path
from PIL import Image, ImageDraw
import math
W,H = 72,56
INK = '#24202a'
BROWN = '#76462f'
DARK = '#4b2c2a'
MID = '#aa6f40'
LIGHT = '#c99557'
GOLD = '#c69a48'
RED = '#a13f2e'

def frame(k):
    im=Image.new('RGBA',(W,H))
    d=ImageDraw.Draw(im)
    def poly(pts,col,outline=INK): d.polygon(pts, fill=col, outline=outline)
    def line(pts,col,w=1): d.line(pts,fill=col,width=w)
    if k==11:
        # Distinct resting, collapsed animal and rider silhouettes.
        poly([(12,44),(15,39),(26,37),(43,38),(53,44),(61,47),(59,50),(20,51),(11,48)],BROWN)
        poly([(47,37),(51,33),(55,34),(61,41),(62,46),(55,47),(50,43)],MID)
        poly([(17,44),(9,48),(10,51),(22,49)],DARK)
        poly([(34,46),(42,49),(49,49),(51,52),(35,52)],DARK)
        poly([(11,32),(20,33),(28,40),(24,44),(14,39),(8,38)],RED)
        poly([(8,30),(14,29),(18,33),(16,37),(8,36),(5,33)],GOLD)
        line([(5,46),(31,53)],INK,2); line([(5,45),(31,52)],'#9e7246')
        return im
    moving=k<8
    phase=2*math.pi*k/8 if moving else 0
    bob=round(1.2*math.cos(phase*2)) if moving else 0
    if k==9: bob=-1
    if k==10: bob=1
    def leg(base,ph,far):
        # Distinct planted vs swing halves; actual knee, fetlock and hoof movement.
        if moving:
            a=math.sin(phase+ph)
            lift=max(0,math.cos(phase+ph))
            hoof=(base+round(a*7),52-round(lift*7))
            knee=(base+round(a*3)-round(lift*3),43+bob-round(lift*3))
        else:
            hoof=(base+(-3 if far else 2),52)
            knee=(base-1,44+bob)
        root=(base,35+bob)
        line([root,knee,hoof],INK,5 if far else 6)
        line([root,knee,hoof],DARK if far else MID,3)
        line([(hoof[0]-2,hoof[1]),(hoof[0]+2,hoof[1])],INK,3)
        line([root,knee],BROWN if far else LIGHT,1)
    # Back pair first, including lifted hooves.
    leg(23,math.pi*.2,True); leg(47,math.pi*1.25,True)
    # Tail with animated sweep.
    tail_dx=round(math.sin(phase)*4) if moving else 0
    poly([(19,30+bob),(14,34+bob),(10+tail_dx,41),(7+tail_dx,46),(7+tail_dx,40),(11,32),(18,26+bob)],DARK)
    line([(14,34+bob),(10+tail_dx,42)],MID)
    # Animal trunk, chest, sloped neck and long horse muzzle (not an ox).
    poly([(17,27+bob),(23,24+bob),(35,25+bob),(43,25+bob),(48,20+bob),(53,13+bob),(57,13+bob),(61,18+bob),(63,25+bob),(61,28+bob),(55,27+bob),(53,22+bob),(50,30+bob),(48,35+bob),(44,40+bob),(25,40+bob),(18,36+bob)],BROWN)
    poly([(19,28+bob),(25,25+bob),(35,27+bob),(43,26+bob),(46,30+bob),(41,34+bob),(27,34+bob),(21,33+bob)],MID,None)
    poly([(20,28+bob),(24,26+bob),(32,27+bob),(29,30+bob),(23,31+bob)],LIGHT,None)
    poly([(49,20+bob),(53,14+bob),(57,14+bob),(60,18+bob),(59,22+bob),(54,22+bob),(52,27+bob),(49,29+bob)],MID,None)
    poly([(52,14+bob),(52,9+bob),(55,12+bob),(56,10+bob),(58,14+bob)],DARK)
    poly([(47,24+bob),(50,17+bob),(53,13+bob),(54,15+bob),(51,23+bob),(49,26+bob)],DARK,None)
    d.point((58,17+bob),fill=INK); d.point((57,16+bob),fill='#f2d3a0')
    line([(58,22+bob),(63,24+bob)],INK,2)
    d.point((61,25+bob),fill='#39282a')
    # Near legs.
    leg(24,math.pi*1.2,False); leg(46,math.pi*.25,False)
    # Saddle cloth and rider seated astride.
    poly([(28,24+bob),(42,24+bob),(45,33+bob),(32,37+bob),(26,31+bob)],RED)
    line([(29,32+bob),(34,35+bob),(43,32+bob)],GOLD,2)
    line([(32,27+bob),(29,38+bob),(35,43+bob)],INK,5)
    line([(32,27+bob),(30,37+bob),(35,42+bob)],'#b09062',3)
    line([(33,42+bob),(39,42+bob)],DARK,3)
    lean=3 if k==10 else (-2 if k==9 else 0)
    # Short tunic, bronze helmet, cheekguard and small shoulder.
    poly([(32+lean,10+bob),(38+lean,10+bob),(43,17+bob),(41,26+bob),(32,27+bob),(28,17+bob)],RED)
    poly([(32+lean,9+bob),(32+lean,4+bob),(35+lean,2+bob),(39+lean,4+bob),(41+lean,8+bob),(39+lean,12+bob),(34+lean,13+bob)],GOLD)
    poly([(36+lean,7+bob),(40+lean,8+bob),(42+lean,9+bob),(38+lean,12+bob),(36+lean,10+bob)],'#dfaa68',None)
    line([(34+lean,4+bob),(38+lean,4+bob)],'#f1c86c')
    line([(34+lean,10+bob),(35+lean,12+bob)],'#866435')
    # Reins and hand. Spear has a different carried/wind-up/extended pose.
    line([(39,16+bob),(46,19+bob),(59,22+bob)],INK,2)
    line([(40,16+bob),(47,19+bob),(58,22+bob)],'#ce9b58')
    if k==9:
        a,b=(23,24+bob),(52,5+bob)
    elif k==10:
        a,b=(31,19+bob),(68,17+bob)
    else:
        a,b=(35,27+bob),(47,5+bob)
    line([a,b],INK,3); line([a,b],'#b48b55',1)
    ax,ay=b; ux,uy=(b[0]-a[0],b[1]-a[1]); L=math.hypot(ux,uy); ux/=L;uy/=L
    poly([(ax-uy*2,ay+ux*2),(round(ax+ux*5),round(ay+uy*5)),(ax+uy*2,ay-ux*2)],'#dce0d4')
    # Oval shield on near side: red leather + bronze boss, readable at 1x.
    d.ellipse((25,14+bob,43,33+bob),fill=INK)
    d.ellipse((27,15+bob,41,31+bob),fill=GOLD)
    d.ellipse((28,16+bob,40,30+bob),fill=RED)
    d.ellipse((32,20+bob,37,25+bob),fill=GOLD,outline=INK)
    d.point((34,21+bob),fill='#eed29c')
    return im

def main():
    atlas = Image.new('RGBA',(W*12,H))
    for k in range(12): atlas.alpha_composite(frame(k),(W*k,0))
    path=Path('assets/vau/equites.png')
    atlas.save(path)
if __name__=='__main__': main()
