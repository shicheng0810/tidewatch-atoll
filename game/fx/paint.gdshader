shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;

uniform vec3 haze : source_color = vec3(0.60, 0.87, 0.95);
uniform float mist = 0.0;
uniform float night = 0.0;
uniform float lit = 0.0;
varying vec3 world;
varying vec3 n;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float dist = length(VERTEX);
	vec3 pigment = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		pigment = pow(pigment, vec3(2.2));
	}
	float air = smoothstep(25. - mist*11., 91. - mist*41., dist);
	air = mix(air, 1., mist * smoothstep(9., 36., dist) * .42);
	float sky = clamp(n.y*.48+.52,0.,1.);
	float shade = smoothstep(-.32,.58,world.y);
	float occlusion = mix(.70,1.,shade);
	float grain = fract(52.982 * fract(dot(FRAGCOORD.xy,vec2(.0671,.00584)))) - .5;
	float ground = (1. - air) * occlusion;
	ALBEDO = pigment * (ground * .86);
	ROUGHNESS = 1.;
	vec3 bounce = mix(vec3(.04,.12,.18), vec3(.18,.20,.15), sky);
	EMISSION = pigment * bounce * ground * (1.-night*.54) + haze*air + vec3(grain*.011);
	// Window glass uses the warm wheat swatch in the harbour kit.
	float pane = 1.-smoothstep(.028,.045,length(COLOR.rgb-vec3(1.,.867,.568)));
	EMISSION += pane*lit*vec3(.71,.38,.07)*step(1.2,world.y);
}
