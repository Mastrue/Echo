shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform vec3 ink : source_color = vec3(0.094, 0.035, 0.171);
uniform vec3 leather : source_color = vec3(0.161, 0.075, 0.265);
uniform vec3 finger : source_color = vec3(0.238, 0.136, 0.371);
// CUSTOM0 keeps pre-skinning coordinates and surface sign on the open mesh.
// The shoulder follows its folded-wing bone while the membrane wraps around it.
uniform float tuck = 0.0;
uniform mat4 hinge_l;
uniform mat4 hinge_r;
uniform bool airborne = false;
uniform mat4 torso;
uniform vec2 stroke_l;
uniform vec2 stroke_r;
void vertex(){
	if(airborne && abs(CUSTOM0.x)>0.001){
		vec3 rest = CUSTOM0.xyz;
		float side = sign(rest.x);
		vec2 stroke = side<0.0 ? stroke_l : stroke_r;
		float span = abs(rest.x)-0.073;
		float lift = rest.y-0.545;
		float flex = smoothstep(0.06,0.54,span);
		float angle = mix(stroke.x,stroke.y,0.16+0.69*flex)*0.63;
		float cs = cos(angle);
		float sn = sin(angle);
		float camber = lift - span*0.55;
		float pitch = clamp(-0.45*angle,0.0,0.65);
		lift -= camber*(1.0-cos(pitch));
		vec3 flap = vec3(side*(0.073+span*cs-lift*sn),0.545+lift*cs+span*sn,rest.z-camber*sin(pitch));
		VERTEX = (torso*vec4(flap,1.0)).xyz;
		NORMAL = normalize(mat3(torso)*vec3(side*0.35,-0.5,-1.0)*CUSTOM0.w);
	}
	if(tuck > 0.0 && abs(CUSTOM0.x)>0.001){
		vec3 rest = CUSTOM0.xyz;
		float side = sign(rest.x);
		float span = abs(rest.x)-0.07;
		float lift = rest.y-0.545;
		float along = span*0.50+lift*0.055-0.065;
		float height = 0.49+lift*0.295+span*0.112;
		float barrel = 0.117+0.026*smoothstep(0.06,0.19,along)-1.65*(height-0.50)*(height-0.50);
		float thick = (0.001+0.009*smoothstep(0.0,5.0,UV.x))*CUSTOM0.w;
		vec3 target = vec3(side*(barrel+thick),height,along);
		float t = smoothstep(0.0,1.0,tuck);
		vec3 bent = mix(rest, target, t);
		bent.z += 0.080*sin(t*3.141593)*span/0.53;
		bent.y += 0.035*sin(t*3.141593)*span/0.53;
		mat4 hinge = side<0.0 ? hinge_l : hinge_r;
		vec3 posed = (hinge*vec4(bent,1.0)).xyz;
		VERTEX = mix(VERTEX,posed,smoothstep(0.0,0.32,tuck));
	}
}
void fragment(){
	float edge = max(fwidth(UV.x)*0.6,0.055);
	float rib = max(fwidth(UV.y)*0.6,0.07);
	vec3 tone = mix(finger,leather,smoothstep(-rib,rib,UV.y));
	tone = mix(ink,tone,smoothstep(1.0-edge,1.0+edge,UV.x));
	ALBEDO = tone*0.48;
	EMISSION = tone*0.52;
	ROUGHNESS = 1.0;
}

