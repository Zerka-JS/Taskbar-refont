#version 440
// Le verre du Dock : ce qui est derrière est tordu près du bord, un peu flouté, plafonné en
// luminosité, teinté, puis bordé de lumière. Mêmes formules que apercu.html, elles-mêmes
// portées du mod MacOS Style Dock (Zach Vaughn, GPL-3.0).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 lueurs;      // force de la lumière : haut, bas, gauche, droite
    vec4 epaisseurs;  // et son épaisseur, en pixels
    vec4 teinte;      // couleur, puis opacité
    vec2 taille;      // cet élément, marge comprise
    vec2 origine;     // sa place dans l'image de fond
    vec2 fond;        // taille de l'image de fond
    float marge;
    float rayon;
    float bord;       // profondeur de la partie tordue
    float force;
    float flou;
    float limite;
    float clair;
    float ligne;
    float finesse;    // pixels réels par pixel
};
layout(binding = 1) uniform sampler2D source;

const float PLI = 1.0 / 4.8, ETIRE = 0.6, COIN = 1.52866, N = 3.26;

float decalage(float u) {
    if (u >= PLI) return 2.0 * u * u + 2.0 * PLI * ETIRE;
    float x = max(u + ETIRE, 0.0);
    return 2.0 * PLI * x * x / (PLI + ETIRE);
}
// Distance au bord d'un rectangle aux coins continus : négative dedans.
float distance_bord(vec2 p, vec2 demi) {
    float r = min(COIN * rayon, min(demi.x, demi.y));
    vec2 q = abs(p) - (demi - r), m = max(q, 0.0);
    float l = pow(pow(m.x, N) + pow(m.y, N), 1.0 / N);
    return min(max(q.x, q.y), 0.0) + l - r;
}
float couvert(float d, float large) { return 1.0 - smoothstep(-large, large, d); }

void main() {
    vec2 demi = taille * 0.5 - marge;
    vec2 p = qt_TexCoord0 * taille - taille * 0.5;
    float d = distance_bord(p, demi), forme = clamp(0.5 - d * finesse, 0.0, 1.0);
    if (forme <= 0.0) { fragColor = vec4(0.0); return; }

    vec2 pris = p;
    float dedans = max(-d, 0.0), portee = bord * (1.0 + ETIRE);
    if (force > 0.0 && dedans < portee) {
        vec2 n = max(abs(p) - (demi - max(rayon, portee)), 0.0);
        if (length(n) > 0.0) pris -= sign(p) * normalize(n) * bord * decalage(1.0 - dedans / bord) * force;
    }
    vec3 c = vec3(0.0);
    float poids = 0.0;
    for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
        vec2 e = vec2(x, y);
        float g = exp(-dot(e, e) * 0.4);
        c += texture(source, (origine + pris + taille * 0.5 + e * flou * 0.9) / fond).rgb * g;
        poids += g;
    }
    c = min(c / poids, vec3(limite));
    c = mix(c, teinte.rgb, teinte.a);

    vec2 sens[4] = vec2[4](vec2(0, 1), vec2(0, -1), vec2(1, 0), vec2(-1, 0));
    float filet = 0.0;
    for (int i = 0; i < 4; i++) {
        if (lueurs[i] <= 0.0 || epaisseurs[i] <= 0.0) continue;
        float ombre = couvert(distance_bord(p - sens[i] * epaisseurs[i] * 0.4, demi), max(epaisseurs[i] * 0.38, 0.5));
        c = mix(c, vec3(clair), lueurs[i] * (1.0 - ombre));
        filet = max(filet, 1.0 - clamp(0.5 - distance_bord(p - sens[i], demi) * finesse, 0.0, 1.0));
    }
    c = mix(c, vec3(clair), ligne * 0.5 * filet);
    fragColor = vec4(c * forme, forme) * qt_Opacity;
}
