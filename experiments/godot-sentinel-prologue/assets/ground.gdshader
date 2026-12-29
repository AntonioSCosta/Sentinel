shader_type canvas_item;
// Meadow with worn earth, soot and water from a coarse mask, broken into world pixels. One quad for the whole map.
// The colours of earth and soot follow assets/vau/canvas_env_village_ground.gdshader of the main game.
// A ditch is real relief: `relief` holds how far each place is from its middle, and the ground is looked at from the south, so
// the far side shows, the near lip hides the bottom, and the thrown earth stands up.
#include "res://assets/grade.gdshaderinc"
uniform sampler2D mask : filter_linear, repeat_disable; // r earth, g soot, b water
uniform sampler2D relief : filter_linear, repeat_disable; // r distance from the middle of the ditch, more than 0 inside the ring; g how far dug, 0..1
uniform bool dug = false;
uniform float half_width = 22.0;
uniform sampler2D meadow : filter_nearest, repeat_enable;
uniform vec2 size;
uniform int sky;
uniform bool ruin;
uniform float snow = 0.0;
varying vec2 world;

void vertex() {
 world = VERTEX;
}

float hash(vec2 p) {
 vec3 q = fract(vec3(p.xyx)*.1031);
 q += dot(q,q.yzx+33.33);
 return fract((q.x+q.y)*q.z);
}

float noise(vec2 p) {
 vec2 i = floor(p), f = fract(p);
 f = f*f*(3.-2.*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}

// Height in world pixels: down to -20 in the ditch, up to about 11 on the bank thrown to the outside.
float height(vec2 q) {
 vec2 r = texture(relief,(q+.5)/size).rg;
 if(r.g<.02) return 0.;
 float d = r.r+(noise(q*.09)-.5)*7.+(noise(q*.3)-.5)*3.;
 float wide = half_width*(.35+.65*r.g);
 float in_ditch = clamp((wide-abs(d))/(wide*.62),0.,1.);
 float out_side = -d-wide-2.;
 float bank = smoothstep(0.,9.,out_side)*(1.-smoothstep(13.,30.,out_side));
 float crumbs = smoothstep(0.,3.,d-wide)*(1.-smoothstep(3.,12.,d-wide))*smoothstep(.52,.8,noise(q*.16+9.));
 return r.g*(-20.*in_ditch+bank*(7.+8.*noise(q*.12+3.))+crumbs*3.5);
}

vec3 meadow_at(vec2 p) {
 vec3 c = texture(meadow,p/vec2(320.,256.)).rgb;
 return mix(c,c*vec3(.82,.90,.80),smoothstep(.35,.7,noise(p*.012+7.)));
}

void fragment() {
 vec2 p = floor(world);
 vec3 m = texture(mask,(p+.5)/size).rgb;
 float n = noise(p*.055)*.55+noise(p*.17)*.3+noise(p*.45)*.15;
 float grain = hash(p);
 float clump = hash(floor(p/2.));
 vec3 c = meadow_at(p);
 float white = snow*smoothstep(.30,.52,n+.12+(clump-.5)*.10);
 vec2 rel = dug ? texture(relief,(p+.5)/size).rg : vec2(99.,0.);
 float trodden = rel.g*(1.-smoothstep(half_width+4.,half_width+38.,abs(rel.r)))*.52;
 float path = max(m.r,trodden)+(n-.5)*.75+(clump-.5)*.16;
 if(path>.42) {
  float body = smoothstep(.5,1.05,path+(n-.5)*.3);
  vec3 e = mix(vec3(.47,.40,.24),vec3(.64,.52,.35),floor(body*4.)/4.);
  if(clump>.93) e = mix(e,vec3(.72,.65,.52),.5);
  if(clump<.05) e *= .84;
  if(!(path<.56 && grain>(path-.42)*7.)) { c = e; white *= .45; }
 }
 float black = m.g+(n-.5)*.9;
 if(black>.42 && (black>.60 || grain>.45)) c = mix(c,vec3(.16,.14,.125),clamp(black*.75,.3,.78));
 if(rel.g>.02 && abs(rel.r)<half_width+48.) {
  // look along the slanted line of sight for the first ground it meets
  vec2 q = p+vec2(0.,14.);
  float h = height(q);
  for(int i=0;i<36;i++) {
   if(h>=q.y-p.y) break;
   q.y -= 1.;
   h = height(q);
  }
  float dx = height(q+vec2(2.,0.))-height(q-vec2(2.,0.));
  float dy = height(q+vec2(0.,2.))-height(q-vec2(0.,2.));
  float lit = clamp(.62+dx*.085+dy*.10,.0,1.25);          // the light comes from the upper left
  float clod = hash(floor(q/2.)+vec2(floor(h/2.),3.));
  float vein = noise(vec2(q.x*.06+q.y*.02,h*.55));
  if(h>1.2) {
   vec3 e = mix(vec3(.52,.38,.23),vec3(.72,.55,.35),noise(q*.2)*.7+clod*.3);
   if(clod>.90) e = mix(e,vec3(.70,.63,.52),.6);
   if(clod<.10) e *= .72;
   float cover = smoothstep(1.2,3.4,h+(clump-.5)*3.);
   if(cover>.35 || grain<cover) { c = e*(.50+.66*floor(lit*5.)/5.); white *= .25; }
  } else if(h<-1.2) {
   vec3 e = mix(vec3(.36,.25,.15),vec3(.66,.47,.28),smoothstep(-5.,-9.,h+vein*3.));       // turf roots, then subsoil
   e = mix(e,vec3(.52,.45,.36),smoothstep(-12.,-18.,h+vein*4.));                        // grey clay at the bottom
   if(clod>.93) e *= 1.22;
   if(fract(q.x*.17+noise(q*.05)*2.)<.13 && h>-17.) e *= .84;                           // marks of the spade
   float deep = clamp(-h/20.,0.,1.);
   e *= (.40+.80*floor(lit*6.)/6.)*(1.-.30*deep);
   if(sky==1 && h<-17.5) e = mix(e,vec3(.24,.29,.32),.7+.2*sin(q.x*.3+TIME*2.));         // rain standing in it
   c = e; white = 0.;
   if(h>-3. && clump>.55) c = mix(c,meadow_at(p)*.72,.8);                              // grass hanging over the edge
  } else if(dx+dy<-2.5) c *= .74;                                                     // the bank's own shade on the grass
 }
 float wet = m.b+(n-.5)*.28;
 if(wet>.40) {
  if(wet<.52) { c = mix(c,vec3(.36,.30,.20),.8); }
  else {
   c = mix(vec3(.10,.33,.34),vec3(.05,.22,.27),smoothstep(.55,.95,wet));
   float r = sin(p.y*.55+sin(p.x*.09+TIME*.7)*2.6+TIME*1.7)+sin(p.x*.31-TIME*1.1);
   if(r+noise(p*.08+vec2(0.,TIME*.4))*1.3>2.0 && grain>.3) c += vec3(.16,.24,.22);
   white = 0.;
  }
 }
 c = mix(c,vec3(.80,.84,.88)*(.90+.14*n),white);
 COLOR = vec4(grade(c,world,TIME,sky,ruin),1.);
}
