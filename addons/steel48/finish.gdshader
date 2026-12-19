shader_type spatial;
render_mode cull_back;

uniform int finish_id = 0;
uniform int wear_id = 0;
uniform vec3 base_linear = vec3(0.405, 0.076, 0.036);
uniform float metal_level = 0.0;
uniform float rough_level = 0.65;

varying vec3 v_pos;
varying vec3 v_nrm;
varying vec3 v_off;
varying float v_var;

float h3(vec3 p) {
    p = fract(p * 0.3183099 + vec3(0.11, 0.17, 0.23));
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float n3(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(mix(h3(i), h3(i + vec3(1.0, 0.0, 0.0)), f.x),
            mix(h3(i + vec3(0.0, 1.0, 0.0)), h3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
        mix(mix(h3(i + vec3(0.0, 0.0, 1.0)), h3(i + vec3(1.0, 0.0, 1.0)), f.x),
            mix(h3(i + vec3(0.0, 1.0, 1.0)), h3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y),
        f.z);
}

float fbm(vec3 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 3; i++) {
        v += a * n3(p);
        p = p * 2.07 + vec3(13.1, 7.7, 5.3);
        a *= 0.5;
    }
    return v;
}

vec2 spangle(vec3 p) {
    vec3 i = floor(p - 0.5);
    float dmin = 9.0;
    vec3 best = i;
    for (int z = 0; z < 2; z++) {
        for (int y = 0; y < 2; y++) {
            for (int x = 0; x < 2; x++) {
                vec3 c = i + vec3(float(x), float(y), float(z));
                vec3 j = vec3(h3(c), h3(c + vec3(7.1, 3.7, 1.9)), h3(c + vec3(2.3, 8.9, 5.1)));
                vec3 d = c + 0.15 + 0.70 * j - p;
                float dist = dot(d, d);
                if (dist < dmin) {
                    dmin = dist;
                    best = c;
                }
            }
        }
    }
    return vec2(h3(best + vec3(4.3, 1.1, 6.7)), h3(best + vec3(9.7, 5.3, 2.1)));
}

void vertex() {
    v_pos = VERTEX;
    v_nrm = NORMAL;
    vec3 wp = vec3(float(INSTANCE_ID),float(finish_id),0.73);
    float s1 = h3(wp + vec3(1.1, 2.3, 3.7));
    float s2 = h3(wp + vec3(5.3, 1.7, 2.9));
    float s3 = h3(wp + vec3(2.9, 6.1, 0.7));
    v_off = (vec3(s1, s2, s3) - 0.5) * 19.0;
    v_var = s1 - 0.5;
}

void fragment() {
    vec3 n = normalize(v_nrm);
    float is_cut = step(0.99, abs(n.x));
    float up = max(0.0, n.y);
    vec3 p = v_pos + v_off;

    float m_lo = fbm(p * 1.35);
    float m_hi = fbm(p * 21.0);
    float m_fine = n3(p * 105.0);
    float tone = clamp(0.45 + (m_lo - 0.5) * 0.42 + (m_hi - 0.5) * 0.22, 0.0, 1.0);

    bool is_paint = (finish_id == 2 || finish_id == 3 || finish_id == 6);
    vec3 col = base_linear;
    float met = metal_level;
    float rough = rough_level;
    float spec = is_paint ? 0.35 : 0.55;

    if (finish_id == 0) {
        float roll = n3(vec3(p.x * 3.0, p.y * 85.0, p.z * 85.0));
        col = mix(base_linear * vec3(0.82, 0.84, 0.90), base_linear * vec3(1.20, 1.16, 1.10), tone) * (0.95 + 0.10 * roll);
        rough = rough_level + (m_lo - 0.5) * 0.14 + (m_hi - 0.5) * 0.08;
        met = metal_level * (0.88 + 0.20 * tone);
    } else if (finish_id == 1) {
        float roll = n3(vec3(p.x * 2.5, p.y * 110.0, p.z * 110.0));
        float band = n3(vec3(p.x * 6.0, p.y * 42.0, p.z * 42.0));
        col = base_linear * (0.90 + 0.14 * tone + 0.10 * (roll - 0.5)) * (0.96 + 0.08 * band);
        rough = rough_level + (m_lo - 0.5) * 0.10 + (roll - 0.5) * 0.08;
    } else if (finish_id == 2) {
        vec3 paint_a = base_linear * vec3(0.83, 0.80, 0.95);
        vec3 paint_b = base_linear * vec3(1.05, 1.15, 1.32);
        col = mix(paint_a, paint_b, tone) * (0.96 + 0.08 * m_fine);
        rough = rough_level + 0.02 + (m_lo - 0.5) * 0.10 + (m_hi - 0.5) * 0.06;
    } else if (finish_id == 3) {
        col = mix(base_linear * 0.88, base_linear * 1.11, tone) * (0.96 + 0.08 * m_fine);
        rough = rough_level + (m_lo - 0.5) * 0.10 + (m_hi - 0.5) * 0.06;
    } else if (finish_id == 4) {
        vec2 sp = spangle(p * 52.0);
        col = base_linear * (0.88 + 0.24 * sp.x) * (0.95 + 0.10 * m_lo);
        rough = rough_level + (sp.y - 0.5) * 0.18 + (m_lo - 0.5) * 0.08;
        met = metal_level * (0.90 + 0.15 * sp.x);
    } else if (finish_id == 5) {
        float sheen = n3(p * 28.0) - 0.5;
        vec3 passiv = vec3(1.0 - 0.025 * sheen, 1.0 + 0.010 * sheen, 1.0 + 0.030 * sheen);
        col = base_linear * passiv * (0.96 + 0.08 * m_lo) * (0.98 + 0.04 * m_fine);
        rough = rough_level + (m_lo - 0.5) * 0.06 + (m_fine - 0.5) * 0.04;
    } else {
        col = base_linear * (0.94 + 0.12 * tone) * (0.98 + 0.04 * m_fine);
        rough = rough_level + (m_lo - 0.5) * 0.07 + (m_fine - 0.5) * 0.04;
    }

    col *= 1.0 + v_var * 0.06;
    rough += v_var * 0.04;

    float cut_grain = n3(vec3(p.x * 20.0, p.y * 220.0, p.z * 42.0));
    vec3 steel_col = vec3(0.66, 0.68, 0.71) * (0.93 + 0.14 * cut_grain);

    float w_lvl = 0.0;
    if (wear_id == 1) w_lvl = 0.45;
    else if (wear_id == 2) w_lvl = 1.0;
    else if (wear_id == 3) w_lvl = 1.65;
    else if (wear_id == 4) w_lvl = 0.85;
    else if (wear_id == 5) w_lvl = 0.55;
    else if (wear_id == 6) w_lvl = 0.50;

    if (w_lvl > 0.0 && is_cut < 0.5) {
        float fade = smoothstep(0.35, 0.85, m_lo * 0.65 + m_hi * 0.35 + up * 0.12) * clamp(w_lvl * 0.16, 0.0, 0.28);
        if (is_paint) {
            float luma = dot(col, vec3(0.30, 0.59, 0.11));
            col = mix(col, vec3(luma) * 1.12 + vec3(0.022), fade);
            rough += fade * 0.14;
        } else {
            col *= 1.0 - fade * 0.16;
            rough += fade * 0.16;
            met *= 1.0 - fade * 0.16;
        }

        vec3 sp1 = vec3(p.x * 5.0 + p.y * 18.0, p.y * 165.0 - p.z * 90.0, p.z * 145.0);
        vec3 sp2 = vec3(p.x * 7.0 - p.z * 16.0, p.y * 135.0 + p.x * 38.0, p.z * 175.0);
        float thr = clamp(0.020 * (w_lvl - 1.0), -0.012, 0.018);
        float s1 = smoothstep(0.958 - thr, 0.992 - thr * 0.5, n3(sp1)) * smoothstep(0.63 - thr * 2.0, 0.78, n3(p * 3.4 + vec3(1.7)));
        float s2 = smoothstep(0.962 - thr, 0.994 - thr * 0.5, n3(sp2)) * smoothstep(0.66 - thr * 2.0, 0.80, n3(p * 4.1 + vec3(8.3)));
        float scratch = clamp((s1 + s2) * 0.65 * clamp(w_lvl, 0.4, 1.35), 0.0, 1.0);

        float rub_n = fbm(p * 14.0 + vec3(4.1, 2.3, 9.7));
        float rub = smoothstep(0.70 - 0.07 * w_lvl, 0.88 - 0.04 * w_lvl, rub_n) * smoothstep(0.42, 0.74, m_lo) * clamp(w_lvl * 0.42, 0.0, 0.78);

        if (is_paint) {
            vec3 scuff_col = mix(col * 1.18 + vec3(0.035, 0.015, 0.010), steel_col * 0.78, 0.55);
            float w_mix = clamp(rub * 0.75 + scratch * 0.55, 0.0, 1.0);
            col = mix(col, scuff_col, w_mix);
            met = max(met, clamp(rub * 0.38 + scratch * 0.22, 0.0, 0.55));
            rough = mix(rough, 0.42, clamp(rub * 0.60 + scratch * 0.40, 0.0, 1.0));
        } else {
            col = mix(col, steel_col * 0.88, clamp(scratch * 0.45, 0.0, 0.6));
            col = mix(col, col * 0.84, rub * 0.45);
            rough = mix(rough, clamp(rough + 0.12, 0.15, 0.85), rub * 0.55);
            rough = mix(rough, 0.30, scratch * 0.35);
        }
    }

    if (wear_id == 4 && is_cut < 0.5) {
        float r_lo = fbm(p * 2.8 + vec3(2.3, 5.1, 1.7));
        float r_md = fbm(p * 14.0 + vec3(7.1, 1.9, 4.3));
        float r_gr = n3(p * 125.0);
        float r_m = smoothstep(0.39, 0.74, r_lo * 0.55 + r_md * 0.35 + r_gr * 0.22 + up * 0.08);
        vec3 rust_col = mix(vec3(0.10, 0.030, 0.014), mix(vec3(0.24, 0.068, 0.020), vec3(0.39, 0.125, 0.028), smoothstep(0.25, 0.80, r_gr)), smoothstep(0.20, 0.85, r_md));
        col = mix(col, rust_col, r_m);
        met = mix(met, 0.02, r_m);
        rough = mix(rough, 0.86 + 0.09 * r_gr, r_m);
        spec = mix(spec, 0.22, r_m);
    } else if (wear_id == 5 && is_cut < 0.5) {
        float d_lo = fbm(p * 3.2 + vec3(9.2, 3.4, 6.1));
        float d_sp = fbm(p * 16.0 + vec3(1.5, 8.7, 2.9));
        float d_dt = n3(p * 52.0 + vec3(4.0));
        float mud_up = smoothstep(0.38, 0.73, d_lo * 0.65 + d_sp * 0.35 + up * 0.28);
        float mud_sp = smoothstep(0.64, 0.82, d_sp * 0.60 + d_dt * 0.40) * smoothstep(0.35, 0.65, d_lo);
        float mud_m = clamp(max(mud_up * 0.85, mud_sp), 0.0, 1.0);
        vec3 mud_col = mix(vec3(0.11, 0.078, 0.045), vec3(0.24, 0.185, 0.115), d_sp) * (0.90 + 0.20 * m_fine);
        col = mix(col, mud_col, mud_m);
        met = mix(met, 0.0, mud_m);
        rough = mix(rough, 0.85 + 0.10 * d_dt, mud_m);
        spec = mix(spec, 0.24, mud_m);
    } else if (wear_id == 6 && is_cut < 0.5) {
        float c_dr = fbm(vec3(p.x * 5.0, p.y * 1.9, p.z * 5.0) + vec3(3.7, 6.2, 1.4));
        float c_cr = fbm(p * 18.0 + vec3(5.3, 2.1, 8.8));
        float c_gr = n3(p * 95.0);
        float c_veil = smoothstep(0.42, 0.78, c_dr * 0.65 + up * 0.22 + c_cr * 0.20) * 0.55;
        float c_thk = smoothstep(0.54, 0.78, c_dr * 0.55 + c_cr * 0.45 + up * 0.15);
        float cem_m = clamp(max(c_veil, c_thk), 0.0, 1.0);
        vec3 cem_col = mix(vec3(0.44, 0.45, 0.43), vec3(0.63, 0.63, 0.60), c_cr) * (0.92 + 0.16 * c_gr);
        col = mix(col, cem_col, cem_m);
        met = mix(met, 0.0, cem_m);
        rough = mix(rough, 0.88 + 0.08 * c_gr, cem_m);
        spec = mix(spec, 0.22, cem_m);
    }

    col = mix(col, steel_col, is_cut);
    met = mix(met, 0.90, is_cut);
    rough = mix(rough, 0.28 + 0.08 * cut_grain, is_cut);
    spec = mix(spec, 0.65, is_cut);

    ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
    METALLIC = clamp(met, 0.0, 1.0);
    ROUGHNESS = clamp(rough, 0.06, 0.98);
    SPECULAR = spec;
    float lift = (0.014 + 0.008 * up + 0.008 * abs(n.z)) * (1.0 - is_cut);
    EMISSION = ALBEDO * lift;
}
