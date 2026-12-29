shader_type canvas_item;
// Meadow with worn earth, soot and water from a coarse mask, broken into world pixels. One quad for the whole map.
// The colours of earth and soot follow assets/vau/canvas_env_village_ground.gdshader of the main game.
#include "res://assets/grade.gdshaderinc"
uniform sampler2D mask : filter_linear, repeat_disable; // r earth, g soot, b water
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

void fragment() {
 vec2 p = floor(world);
 vec3 m = texture(mask,(p+.5)/size).rgb;
 float n = noise(p*.055)*.55+noise(p*.17)*.3+noise(p*.45)*.15;
 float grain = hash(p);
 float clump = hash(floor(p/2.));
 vec3 c = texture(meadow,p/vec2(320.,256.)).rgb;
 c = mix(c,c*vec3(.82,.90,.80),smoothstep(.35,.7,noise(p*.012+7.)));
 float white = snow*smoothstep(.30,.52,n+.12+(clump-.5)*.10);
 float path = m.r+(n-.5)*.75+(clump-.5)*.16;
 if(path>.42) {
  float body = smoothstep(.5,1.05,path+(n-.5)*.3);
  vec3 e = mix(vec3(.47,.40,.24),vec3(.64,.52,.35),floor(body*4.)/4.);
  if(clump>.93) e = mix(e,vec3(.72,.65,.52),.5);
  if(clump<.05) e *= .84;
  if(!(path<.56 && grain>(path-.42)*7.)) { c = e; white *= .45; }
 }
 float black = m.g+(n-.5)*.9;
 if(black>.42 && (black>.60 || grain>.45)) c = mix(c,vec3(.16,.14,.125),clamp(black*.75,.3,.78));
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
