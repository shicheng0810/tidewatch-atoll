shader_type sky;
uniform vec3 horizon : source_color = vec3(.75,.92,1.);
uniform vec3 zenith : source_color = vec3(.09,.55,.87);
uniform vec3 sunrise : source_color = vec3(1.,.87,.52);
uniform float night=0.;
uniform float clock=0.;
uniform float aurora = 0.;
uniform float disc_visibility=1.;
float hash(vec2 p){return fract(413.5*fract(dot(p,vec2(.28517,.91391))));}
void sky(){
	vec3 d=EYEDIR;
	float altitude=clamp(d.y,0.,1.);
	float height=smoothstep(-.01,.258,pow(altitude,.76));
	vec3 ink=mix(horizon,zenith,height);
	vec3 star=normalize(vec3(.164,.064,-1.));
	vec3 disc=mix(sunrise,vec3(.94,.98,1.),night);
	float delta=distance(d,star);
	ink=mix(ink,disc,(1.-smoothstep(.044,.25,delta))*.32*disc_visibility);
	ink=mix(ink,disc,(1.-smoothstep(.038,.041,delta))*disc_visibility);
	vec2 uv=SKY_COORDS*vec2(550.,260.);
	float spot=step(.96,hash(floor(uv)))*(1.-smoothstep(.0,.10,length(fract(uv)-.5)));
	ink+=night*spot*(.7+.28*sin(clock*1.2+uv.x));
	if(aurora>.01 && d.y>0.) {
		// Rays spread toward the zenith. The small ripples move within the broad bands.
		float lon = atan(d.x,-d.z);
		float w = lon*9.1 + .32*sin(lon*26.+clock*.22);
		float height2 = d.y - .077 - .043*sin(w+clock*.10) - .016*cos(w*2.6-clock*.17);
		float rim = 1.-smoothstep(0.,.028,abs(height2));
		float veil = exp(-max(height2,0.)*13.) * smoothstep(-.012,.026,height2);
		float shafts = .66+.19*sin(118.*lon+clock*.23) + .15*cos(261.*lon-clock*.31);
		vec3 northern = mix(vec3(.09,.94,.78),vec3(.46,.23,.95),smoothstep(.01,.10,height2));
		ink+=aurora*northern*shafts*(.31*rim+.58*veil)*smoothstep(.0,.06,d.y);
	}
	COLOR=ink;
}
