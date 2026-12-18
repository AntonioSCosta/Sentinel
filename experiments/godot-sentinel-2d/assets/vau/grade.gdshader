shader_type canvas_item;
// Canvas lights may illuminate the existing grade.
uniform int sky;
uniform float time;
uniform bool ruin_grade = false;
varying vec2 world;

void vertex() {
 world = (MODEL_MATRIX * vec4(VERTEX,0.,1.)).xy;
}

void fragment() {
 vec3 c = COLOR.rgb;
 float lum = dot(c,vec3(.30,.57,.13));
 vec2 p = floor(world/2.)*2.;
 float cloud = sin(p.x*.018+p.y*.021+time*.12)+sin(p.y*.028+time*.1)
    +sin(p.x*.055+p.y*.049)*.35+sin(p.x*.14-p.y*.086)*.14;
 float soft = smoothstep(.28,1.4,cloud);
 float shade = smoothstep(.81,1.2,cloud);
 if(sky==0 && ruin_grade) {
  // Overcast old ruins: muted granite and vegetation, without crushing silhouettes.
  c = mix(c,vec3(lum),.32)*vec3(.86,.87,.82)+vec3(.009,.013,.014);
  c *= .90+.10*(1.-soft);
 } else if(sky==0) {
  c = mix(c*vec3(1.05,1.045,1.01)+vec3(.0,.015,.02),c*vec3(.70,.81,.9)+vec3(.02,.025,.045),soft*.74+shade*.23);
 } else if(sky==1 && ruin_grade) {
  c = mix(c,vec3(lum),.34)*vec3(.78,.83,.80)+vec3(.016,.022,.023);
  c *= .96+.09*soft;
 } else if(sky==1) {
  c = mix(c,vec3(lum),.50)*vec3(.61,.77,.87)+vec3(.018,.056,.097);
  c *= .86+.18*soft;
 } else {
  c = mix(c,vec3(lum),.68)*vec3(.34,.52,.71)+vec3(.006,.036,.074);
  c *= .72+.34*soft;
 }
 COLOR.rgb = c;
}

