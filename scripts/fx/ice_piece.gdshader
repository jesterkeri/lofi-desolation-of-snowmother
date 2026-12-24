shader_type canvas_item;
// A piece of painted ice that tips and sinks (ice_sheet.gd): every point knows how deep it lies; what is under water turns dark and fades,
// and a thin pale line laps where the water meets the ice. Below the near edge of the ice nothing shows: the bank stands in front.
uniform vec3 pose;                 // x, y: px deeper per px, to the right and down the picture; z: px the middle has gone down
uniform float drop = 20.0;         // px the water lies under the ice's top
uniform float thick = 13.0;        // px the ice is thick
uniform vec4 sheet;                // where the ice's picture lies: x, y, width, height (world px); its alpha says where pieces may show
uniform vec3 deep_water : source_color = vec3(0.035, 0.105, 0.185);
varying float side;                // 1 = the cut edge under the top (the polygon's red says it)
varying float deep;
varying vec2 at;
varying vec2 world;

void vertex() {
	side = COLOR.r;
	deep = pose.z + side * thick + dot(pose.xy, VERTEX);
	at = VERTEX;
	VERTEX.y += deep;
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 tilt = pose.xy;
	vec4 c = texture(TEXTURE, UV);
	c.a = texture(TEXTURE, (world - sheet.xy) / sheet.zw).a;
	c.rgb = mix(c.rgb, c.rgb * vec3(0.40, 0.58, 0.74), side);
	float turned = dot(tilt, vec2(0.5, 0.9));                                         // away from the light it gets a deeper blue, toward it lighter
	c.rgb = mix(c.rgb, c.rgb * vec3(0.52, 0.72, 0.92), clamp(turned / 0.5, 0.0, 1.0));
	c.rgb += vec3(0.10, 0.12, 0.12) * clamp(-turned / 0.4, 0.0, 1.0);
	float under = deep - drop;
	vec3 sunk = mix(c.rgb * vec3(0.30, 0.52, 0.66), deep_water, clamp(under / 24.0, 0.0, 1.0));
	c.rgb = mix(c.rgb, sunk, smoothstep(-0.5, 2.0, under));
	float from_line = under / max(length(tilt), 0.10) + sin(at.x * 0.11 + at.y * 0.07) * 1.3;       // px along the ice from the waterline
	c.rgb += vec3(0.30, 0.36, 0.38) * exp(-pow(from_line / 1.7, 2.0)) * (1.0 - side * 0.7) * smoothstep(0.02, 0.10, length(tilt));
	c.a *= 1.0 - smoothstep(10.0, 34.0, under);
	COLOR = c;
}
