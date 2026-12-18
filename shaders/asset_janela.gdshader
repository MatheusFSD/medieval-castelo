shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Os ASSETS do castelo (casas, árvores, objetos), com a mesma janela pontilhada das paredes.
//
// POR QUE EXISTE. Os assets usavam StandardMaterial3D (LevelBuilder.material_fundido), e
// StandardMaterial3D não tem como descartar pixel por uma posição do mundo. Num castelo feito de
// paredes isso não importava: a parede abria e o objeto, baixo, não tapava nada. Na vila importa
// tudo — qualquer casebre do lado +X/+Z de Aldric o esconderia para sempre.
//
// A primeira metade é o StandardMaterial3D reescrito à mão (albedo triplanar no mundo vezes a cor
// do vértice, rugosidade fixa, especular 0,5, burley): o mesmo cálculo que o Godot gera para
// material_fundido, para que trocar de material não mude a cor de nada que já estava na cena.
// A segunda metade é a janela, copiada de castelo.gdshader. As duas precisam continuar IGUAIS:
// se uma janela abrir num raio e a outra noutro, o jogador vê a casa e a parede atrás dela
// recortadas em círculos diferentes.

uniform sampler2D textura : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float rugosidade = 0.92;
uniform float escala = 0.35;            // = uv1_scale de material_fundido

global uniform vec3 jogador_mundo;
global uniform float revelar_raio;

varying vec3 pos_tri;
varying vec3 peso_tri;
varying vec3 pos_mundo;

const float BAYER[16] = float[](0.0, 0.5, 0.125, 0.625, 0.75, 0.25, 0.875, 0.375,
	0.1875, 0.6875, 0.0625, 0.5625, 0.9375, 0.4375, 0.8125, 0.3125);


void vertex() {
	// A cor de vértice foi pintada em sRGB (vertex_color_is_srgb do material original).
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) * (1.0 / (1.0 + 0.055)), vec3(2.4)),
			COLOR.rgb * (1.0 / 12.92), lessThan(COLOR.rgb, vec3(0.04045)));
	}
	vec3 n = MODEL_NORMAL_MATRIX * NORMAL;
	peso_tri = abs(n);
	peso_tri /= dot(peso_tri, vec3(1.0));
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	pos_tri = pos_mundo * escala * vec3(1.0, -1.0, 1.0);
}


void fragment() {
	vec4 t = texture(textura, pos_tri.xy) * peso_tri.z
		+ texture(textura, pos_tri.xz) * peso_tri.y
		+ texture(textura, pos_tri.zy * vec2(-1.0, 1.0)) * peso_tri.x;
	ALBEDO = t.rgb * COLOR.rgb;
	ROUGHNESS = rugosidade;
	SPECULAR = 0.5;

	// A janela: o que está na frente do jogador (em relação à câmera) E acima dos pés dele.
	vec3 jog = (VIEW_MATRIX * vec4(jogador_mundo + vec3(0.0, 1.0, 0.0), 1.0)).xyz;
	if (VERTEX.z > jog.z + 0.4 && pos_mundo.y > jogador_mundo.y + 0.3) {
		float d = length(VERTEX.xy - jog.xy);
		float visivel = smoothstep(revelar_raio * 0.5, revelar_raio, d);
		int ix = int(mod(FRAGCOORD.x, 4.0)) + 4 * int(mod(FRAGCOORD.y, 4.0));
		if (visivel < BAYER[ix]) {
			discard;
		}
	}
}
