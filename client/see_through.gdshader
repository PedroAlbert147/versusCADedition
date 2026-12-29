shader_type canvas_item;

// Fades wall faces inside see-through circles. A face that can be cut has UV.x = 10 + a bit for each
// circle that applies to it; everything else drawn has UVs up to 1 and is left alone.

const int MAX_HOLES = 16;

uniform vec3 holes[MAX_HOLES]; // centre and radius, in WorldView's pixels
uniform float see_through = 0.2;
uniform float soft = 0.3; // share of the radius over which the edge fades

varying vec2 spot;
varying float mask;

void vertex() {
	spot = VERTEX;
	mask = UV.x;
}

void fragment() {
	int bits = int(round(mask)) - 10;
	if (bits > 0) {
		float hidden = 1.0;
		for (int i = 0; i < MAX_HOLES; i++) {
			if ((bits & (1 << i)) != 0 && holes[i].z > 0.0) {
				hidden = min(hidden, smoothstep(holes[i].z * (1.0 - soft), holes[i].z, distance(spot, holes[i].xy)));
			}
		}
		COLOR.a *= mix(see_through, 1.0, hidden);
	}
}
