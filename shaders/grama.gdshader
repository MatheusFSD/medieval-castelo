shader_type spatial;
render_mode cull_disabled;
// Folhas de grama de um MultiMesh. O degradê base escuro -> ponta clara vem da cor de vértice;
// a variação de tom, da cor de instância. O vento balança mais a ponta que a base (UV.y = altura).

uniform float vento : hint_range(0.0, 2.0) = 0.8;

void vertex() {
	vec3 mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float peso = UV.y * UV.y;
	float onda = sin(TIME * 1.7 + mundo.x * 0.45 + mundo.z * 0.31) + 0.5 * sin(TIME * 3.1 + mundo.x * 1.3 + mundo.z * 0.9);
	VERTEX.x += onda * 0.07 * peso * vento;
	VERTEX.z += onda * 0.04 * peso * vento;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	// Com cull_disabled o Godot inverte a normal no verso da folha, que ficava preto: força "para cima" (espaço da vista).
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.95;
}
