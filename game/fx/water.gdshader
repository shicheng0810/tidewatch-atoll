shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform float clock = 0.0;
uniform float travel = 0.;
uniform float night = 0.;
uniform float starlight = 0.;
uniform vec3 lantern = vec3(0.);
uniform float squall = 0.;
uniform float mist = 0.;
uniform vec3 haze : source_color = vec3(.56,.85,.91);
uniform vec3 deep : source_color = vec3(.005,.38,.59);
uniform vec3 middle : source_color = vec3(.002,.69,.78);
uniform vec3 shoal : source_color = vec3(.14,.88,.79);
uniform vec3 foam : source_color = vec3(.86,1.,.98);
uniform vec4 coast[8];
uniform vec4 boat[3];
uniform vec2 wake_dir = vec2(1.,0.);
varying vec3 pos;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(.1031,.1030,.0973));
	p3 += dot(p3,p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float noise(vec2 p) {
	vec2 ip=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash(ip),hash(ip+vec2(1.,0.)),f.x),
		mix(hash(ip+vec2(0.,1.)),hash(ip+vec2(1.)),f.x),f.y);
}
void vertex(){
	vec3 p = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	float wave = sin(p.x*1.65+p.z*1.21+clock*2.)+sin(p.z*2.31-p.x*.69+clock*1.43);
	VERTEX.y += wave * (.028 + .062*squall);
	pos = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}
void fragment() {
	vec2 p = pos.xz;
	vec2 drift = p + vec2(travel,0.);
	float t = clock;
	float a = noise(drift*.22+vec2(t*.092,-t*.048));
	float b = noise(drift*vec2(1.8,3.6)+vec2(t*.36,t*.23));
	float c = noise(drift*vec2(3.4,9.)-vec2(t*.20,t*.56));
	float d = 30.;
	for(int i=0;i<8;i++){
		vec2 q = (p - coast[i].xy) / max(coast[i].zw,vec2(.1));
		d=min(d,(length(q)-1.)*coast[i].z);
	}
	float edge = d + a*.55 + b*.21 + c*.086 - .46 + sin(clock*1.65+d*2.+p.x)*.073;
	float dist=length(VERTEX);
	float air = smoothstep(23.-mist*11.,87.-mist*48.,dist);
	float band = clamp((.24+a*.47+sin(p.y*.26)*.08)+(1.-smoothstep(0.,6.,edge))*.30,0.,1.);
	vec3 color = mix(deep,middle,band);
	color = mix(color,shoal,(1.-smoothstep(.0,3.4,edge))*.9);
	color += (b-.5)*.044;
	float stripe = smoothstep(.78,.86,b+sin(t*.96+p.x*1.54)*.05);
	float small = smoothstep(.86,.94,b*.33+c*.67);
	float sun = smoothstep(.68,.89,noise(drift*vec2(1.,8.)+vec2(t*.33,t*.95)))*smoothstep(.38,.78,b);
	float surf = 1.-smoothstep(.03,.28,abs(edge-.16 + .04*sin(p.y*5.+t*1.3)));
	surf += (1.-smoothstep(.01,.06,abs(edge-1.+sin(t*1.38+d)*.20)))*smoothstep(.17,.64,b);
	float wake = 0.;
	for(int j=0;j<3;j++){
		vec2 dif=p-boat[j].xy;
		vec2 q=vec2(dot(dif,wake_dir),dot(dif,vec2(-wake_dir.y,wake_dir.x)))/max(boat[j].z,.01);
		float speed=boat[j].w;
		float hull=length((q-vec2(.05,0.))*vec2(.65,1.4));
		float shadow=1.-smoothstep(.61,1.55,hull);
		color=mix(color,deep*.54,shadow*.83);
		float wake_ring = 1.-smoothstep(.025,.22,abs(hull-.99+b*.22+.035*sin(t*3.)));
		wake += wake_ring*(.44+.53*b);
		float end = (1.-smoothstep(2.,7.,-q.x))*smoothstep(.2,1.6,-q.x);
		float line = abs(abs(q.y)-.51+q.x*.22+(b-.5)*.49);
		wake += end*speed*(1.-smoothstep(.03,.34,line))*(.45+b);
		wake += end*speed*(1.-smoothstep(.55,1.45,abs(q.y)))*smoothstep(.48,.94,b+c*.2)*.72;
	}
	float bright = clamp((stripe*.22+small*.54+sun*.85)*(1.-.81*smoothstep(16.,44.,dist))+surf+wake,0.,1.);
	color=mix(color,foam,bright);
	color=mix(color,color*vec3(.52,.62,.74),squall*.68);
	color=mix(color,color*vec3(.18,.32,.50),night);
	// Two curling bands of light on the lagoon. They share the water's
	// world-space coordinates and break up with the same capillary waves.
	if (starlight > .01) {
		float streak = sin(drift.x*.36+t*.16+drift.y*.49+a*1.95+.08*b);
		float curl = sin(drift.x*.31-drift.y*.46-t*.113+a*1.66);
		float ribbon = (1.-smoothstep(.0,.54,abs(streak)))*(.38+.62*a);
		float ray = (1.-smoothstep(.0,.57,abs(curl)))*(.37+.63*b);
		float shore = 1.-smoothstep(.0,2.6,edge);
		float shine = clamp(wake+surf,0.,1.);
		vec3 lagoon = color*vec3(.59,.54,.94)+vec3(.036,.022,.163);
		lagoon += vec3(.015,.32,.33)*ribbon + vec3(.22,.076,.34)*ray;
		lagoon += (.23+.13*b)*shore*vec3(.14,.91,.92);
		lagoon += vec3(.34,.71,.73)*shine;
		lagoon += vec3(.41,.59,.62)*(sun*.39 + small*.16);
		color = mix(color,lagoon,starlight);
	}
	// Scatter the relit beacon along the view vector, broken up into short wavelets.
	vec2 dir = normalize(CAMERA_POSITION_WORLD.xz-lantern.xy);
	vec2 delta = p-lantern.xy;
	float depth = dot(delta,dir);
	float trace = abs(dot(delta,vec2(dir.y,-dir.x))+.18*sin(p.y*3.+clock));
	float glow = (1.-smoothstep(.08,1.65,trace)) * smoothstep(2.,6.,depth) * (1.-smoothstep(11.,19.,depth));
	float glints = smoothstep(.49,.70,c)*.74 + .13*sun;
	color += lantern.z * glow * vec3(1.,.74,.28)*(.16+glints);
	color=mix(color,haze,air);
	// A small lit component receives the boat and shore's real-time shadows.
	ALBEDO=color*.34;
	EMISSION=color*.70;
	ROUGHNESS=1.;
}
