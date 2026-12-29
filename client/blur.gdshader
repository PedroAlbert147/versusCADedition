shader_type canvas_item;

// An unconscious player's view: black, or the world blurred and dim during a glimpse.
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float glimpse = 0.0;

void fragment() {
	COLOR = vec4(textureLod(screen, SCREEN_UV, 3.5).rgb * 0.5 * glimpse, 1.0);
}
