// The pack's light: day, rain and night, with drifting cloud shadow. Shared by grade.gdshader (props, ground) and
// canvas_env_village_ground.gdshader, so painted and generated ground sit under the same sky.
vec3 grade(vec3 c, vec2 world, float time, int sky, bool ruin_grade) {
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
 return c;
}
