shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled;

uniform float tide = 0.;
uniform float flutter = 1.;
varying float wing;

void vertex(){
	// A travelling fin stroke starts at the leading edge and lags at the tips.
	float z = abs(VERTEX.z);
	float tip = smoothstep(.27,1.65,z);
	float tail = smoothstep(.88,2.5,-VERTEX.x);
	float stroke = tide*2.6 + VERTEX.x*1.25 - tip*1.49;
	VERTEX.y += (.18 + flutter*.55*sin(stroke))*tip;
	VERTEX.z *= 1.-.092*tip*(1.-cos(stroke));
	VERTEX.z += tail * sin(tide*2.2 + VERTEX.x*3.2)*.26*flutter;
	VERTEX.y += tail * cos(tide*1.6 + VERTEX.x*2.)*.15*flutter;
	wing = clamp(tip + tail,0.,1.);
}

void fragment(){
	vec3 ink = COLOR.rgb;
	if(!OUTPUT_IS_SRGB) ink=pow(ink, vec3(2.2));
	ALBEDO = ink * (.93 + .1*wing) + vec3(.02,.11,.18)*wing;
}
