@tool
extends RefCounted
## 共通鋼材。色は線形 RGB。無処理の初期値は Blender 版 materials.py v2 と同じ。
const SHADER := preload("res://addons/steel48/finish.gdshader")
const FINISHES := ["黒皮鋼材", "無処理鋼材", "防錆塗装（赤さび色）", "防錆塗装（グレー）", "溶融亜鉛めっき", "電気亜鉛めっき", "任意色塗装"]
const STATES := ["新品", "使用済み（軽度）", "使用済み（中度）", "使用済み（重度）", "発錆", "泥汚れ", "セメントノロ付着"]
const BASE := [
    Vector3(0.061, 0.082, 0.109), Vector3(0.23, 0.27, 0.30),
    Vector3(0.405, 0.076, 0.036), Vector3(0.245, 0.271, 0.294),
    Vector3(0.54, 0.60, 0.65), Vector3(0.62, 0.68, 0.73), Vector3.ONE
]
const METAL := [0.62, 0.8, 0.0, 0.0, 0.77, 0.87, 0.0]
const ROUGH := [0.54, 0.38, 0.65, 0.6, 0.43, 0.3, 0.47]
static var _pool: Dictionary = {}

static func get_material(finish: int, wear: int, tint: Color = Color.WHITE, metallic: float = -1.0, roughness: float = -1.0) -> Material:
    finish = clampi(finish, 0, FINISHES.size() - 1)
    wear = clampi(wear, 0, STATES.size() - 1)
    var m: float = METAL[finish] if metallic < 0 else clampf(metallic, 0.0, 1.0)
    var r: float = ROUGH[finish] if roughness < 0 else clampf(roughness, 0.0, 1.0)
    var c := tint.srgb_to_linear()
    var base: Vector3 = BASE[finish] * Vector3(c.r, c.g, c.b)
    var key := [finish, wear, base, m, r]
    if _pool.has(key):
        var existing: Material = _pool[key].get_ref()
        if existing != null:
            return existing
    # スライダー操作で生じた古い組合せを保持しない。
    if _pool.size() >= 128:
        for old in _pool.keys():
            if _pool[old].get_ref() == null:
                _pool.erase(old)
    var mat := ShaderMaterial.new()
    mat.resource_name = "%s / %s" % [FINISHES[finish], STATES[wear]]
    mat.shader = SHADER
    mat.set_shader_parameter("finish_id", finish)
    mat.set_shader_parameter("wear_id", wear)
    mat.set_shader_parameter("base_linear", base)
    mat.set_shader_parameter("metal_level", m)
    mat.set_shader_parameter("rough_level", r)
    _pool[key] = weakref(mat)
    return mat
