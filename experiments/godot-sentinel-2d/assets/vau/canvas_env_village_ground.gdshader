shader_type canvas_item;
// SENTINEL, V0.10a. Purpose: worn earth, soot and ploughed soil of a village, from VillageGround's coarse mask, broken
// into world pixels with no smooth edges. Target: Windows PC, Compatibility renderer. Budget: one full-map quad per
// village, 1 texture read and 4 value-noise reads per pixel. The branches keep the common case (plain meadow) cheap.
#include "res://assets/vau/grade.gdshaderinc"
uniform sampler2D worn : filter_linear, repeat_disable; // r trodden earth, g soot, b ploughed soil
uniform vec4 extent;            // mask origin and size in world pixels
uniform int sky;
uniform float time = 0.0;      // the renderer's clock, so cloud shadows line up with the props
uniform float burnt : hint_range(0.0, 1.0) = 0.0; // fields Rome set fire to
const float SOIL_EDGE = .55;   // mask level where ploughed soil begins
const float PATH_EDGE = .42;   // ... trodden earth
const float SOOT_EDGE = .42;   // ... soot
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

void fragment() {
 vec2 p = floor(world);
 vec3 m = texture(worn,(p+.5-extent.xy)/extent.zw).rgb;
 float n = noise(p*.055)*.55+noise(p*.17)*.3+noise(p*.45)*.15;
 float grain = hash(p);
 float clump = hash(floor(p/2.));
 float path = m.r+(n-.5)*.75+(clump-.5)*.16;
 float soil = m.b+(n-.5)*.5+(clump-.5)*.2;
 vec3 c = vec3(0.);
 float a = 0.;
 if(soil>SOIL_EDGE) {
  // furrows follow the ox, not a ruler
  float f = fract((p.y+sin(p.x*.05)*2.+noise(p*.03)*6.)/11.);
  c = f<.38 ? vec3(.33,.25,.16) : (f<.72 ? vec3(.43,.33,.20) : vec3(.50,.39,.24));
  if(clump>.86) c *= 1.13;
  if(clump<.10) c *= .85;
  // fire runs in patches: black where it took, bare or singed ground between
  c = mix(c,vec3(.17,.145,.125)*(.75+.6*n),burnt*(n+(grain-.5)*.12>.44 ? .82 : .3));
  a = soil<SOIL_EDGE+.11 && grain>.6 ? 0. : 1.;
 }
 if(path>PATH_EDGE) {
  float body = smoothstep(.5,1.05,path+(n-.5)*.3);
  vec3 e = mix(vec3(.50,.42,.23),vec3(.72,.57,.36),floor(body*4.)/4.);
  if(n>.61) e *= 1.07;
  if(n<.37) e *= .93;
  if(clump>.93) e = mix(e,vec3(.80,.70,.52),.5);      // small stones
  if(clump<.05) e *= .84;
  bool broken = path<PATH_EDGE+.14 && grain>(path-PATH_EDGE)*7.;        // grass comes in at the edges
  if(!broken) { c = e; a = 1.; }
 }
 float black = m.g+(n-.5)*.9;
 if(black>SOOT_EDGE && (black>SOOT_EDGE+.18 || grain>.45)) {
  c = mix(a>0. ? c : vec3(.36,.36,.19),vec3(.16,.14,.125),clamp(black*.75,.3,.78));
  a = 1.;
 }
 COLOR = vec4(grade(c,world,time,sky,false),a);
}
