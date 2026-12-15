shader_type canvas_item;
render_mode unshaded;
uniform sampler2D knowledge : filter_linear, repeat_disable;
uniform vec2 company;
uniform vec2 extent;
uniform float sight;
uniform float dusk;
uniform float amber;
uniform float mist;
uniform bool atlas;

// Regional light for the campaign atlas (Astra, V0.5; V0.6 chunking). canvas_item, Compatibility and Forward+.
// Drawn on the terrain chunks and on the landmark layer: `world` is the vertex position in regional pixels (chunk
// sprites carry their place in `offset`), so every piece samples the same knowledge mask and light.
varying vec2 world;

void vertex() {
	world = VERTEX;
}

// Warped edges are visual only. No campaign or intel data is written.
void fragment() {
	vec2 p = world;
	vec2 q = p + vec2(sin(p.y*0.063) + cos(p.x*0.041),cos(p.x*0.074) + sin(p.y*0.052))*4.0;
	float sun = sin(q.x*.019+q.y*.028+TIME*.09) * cos(q.y*.021-TIME*.055);
	float wind = .5+.5*cos(q.x*.013-q.y*.017+TIME*.14+sin(q.y*.033));
	vec3 c = COLOR.rgb * (.99+.085*sun-.09*wind);
	float green = smoothstep(.01,.16,c.g-c.b);
	float field = .5+.5*sin(p.x*.014 + cos(q.y*.036)*.6 + sin(p.y*.025));
	c *= mix(vec3(1.),mix(vec3(.79,1.01,1.06),vec3(1.09,1.03,.96),field),green);
	c = mix(c,c*vec3(1.13,.91,.73)+vec3(.04,.009,.0),amber);
	float luma = dot(c,vec3(.29,.55,.16));
	vec3 moon = mix(c,vec3(luma),.42)*vec3(.42,.62,.82)+vec3(.014,.047,.08);
	c = mix(c,moon,dusk);
	float hidden = 1.0-smoothstep(.15,.83,texture(knowledge,q/extent).r);
	float faraway = smoothstep(sight-13.,sight+12.,distance(p,company));
	if (!atlas) {
		c *= 1.0-.12*faraway;
		vec3 fog = mix(c,vec3(dot(c,vec3(.29,.55,.16))),.56)*vec3(.58,.68,.77);
		fog += vec3(.022,.048,.077)*(1.+wind*.8+sun*.4);
		c = mix(c,fog,hidden);
	}
	c = mix(c,vec3(.58,.66,.68)*(1.-dusk*.56),mist*(.33+.67*wind));
	vec2 edge = min(p,extent-p);
	c *= .80+.20*smoothstep(0.,55.,min(edge.x,edge.y));
	COLOR = vec4(c,COLOR.a);
}
