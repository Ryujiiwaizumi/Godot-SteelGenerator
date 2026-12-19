@tool
class_name ArrayPlacerConfig
extends Resource
## 汎用配列配置ツールの設定データモデル。
## UI（インスペクター）や将来の自然言語インターフェースから共通利用できるよう、
## すべての寸法を mm、回転を度（degrees）で保持し、辞書・JSON への相互変換を提供する。

enum AlignmentMode {
	HEAD = 0,   ## 先頭基準（インデックス0を開始位置に配置）
	CENTER = 1, ## 中央基準（配列全体の中央を開始位置に配置）
	TAIL = 2,   ## 末尾基準（最終インデックスを開始位置に配置）
}

const MM_TO_M: float = 0.001

@export var asset_path: String = ""
@export var count_x: int = 1
@export var count_y: int = 1
@export var count_z: int = 1
@export var pitch_x_mm: float = 1000.0
@export var pitch_y_mm: float = 1000.0
@export var pitch_z_mm: float = 1000.0
@export var start_position_mm: Vector3 = Vector3.ZERO
@export var item_rotation_deg: Vector3 = Vector3.ZERO
@export var array_rotation_deg: Vector3 = Vector3.ZERO
@export var alignment: AlignmentMode = AlignmentMode.HEAD


func get_total_count() -> int:
	return maxi(1, count_x) * maxi(1, count_y) * maxi(1, count_z)


func get_pitch_meters() -> Vector3:
	return Vector3(pitch_x_mm, pitch_y_mm, pitch_z_mm) * MM_TO_M


func get_start_position_meters() -> Vector3:
	return start_position_mm * MM_TO_M


func get_alignment_offset_meters() -> Vector3:
	var cx := maxi(1, count_x)
	var cy := maxi(1, count_y)
	var cz := maxi(1, count_z)
	var pitch_m := get_pitch_meters()
	var span := Vector3(
		float(cx - 1) * pitch_m.x,
		float(cy - 1) * pitch_m.y,
		float(cz - 1) * pitch_m.z
	)
	match alignment:
		AlignmentMode.CENTER:
			return -span * 0.5
		AlignmentMode.TAIL:
			return -span
		_:
			return Vector3.ZERO


func validate() -> Dictionary:
	var errors: Array[String] = []
	if asset_path.strip_edges().is_empty():
		errors.append("配置対象アセットが指定されていません。")
	else:
		var lower := asset_path.to_lower()
		var ok_ext := lower.ends_with(".glb") or lower.ends_with(".gltf") or lower.ends_with(".tscn") or lower.ends_with(".scn")
		if not ok_ext:
			errors.append("未対応の拡張子です（GLB / GLTF / TSCN / SCN に対応）: " + asset_path)
		if not FileAccess.file_exists(asset_path) and not ResourceLoader.exists(asset_path):
			errors.append("配置対象ファイルが見つかりません: " + asset_path)
	if count_x < 1 or count_y < 1 or count_z < 1:
		errors.append("X/Y/Z方向配置数はすべて1以上である必要があります。")
	return {
		"ok": errors.is_empty(),
		"errors": errors,
	}


func to_dict() -> Dictionary:
	return {
		"schema_version": 1,
		"asset_path": asset_path,
		"count_x": maxi(1, count_x),
		"count_y": maxi(1, count_y),
		"count_z": maxi(1, count_z),
		"pitch_x_mm": pitch_x_mm,
		"pitch_y_mm": pitch_y_mm,
		"pitch_z_mm": pitch_z_mm,
		"start_position_mm": [start_position_mm.x, start_position_mm.y, start_position_mm.z],
		"item_rotation_deg": [item_rotation_deg.x, item_rotation_deg.y, item_rotation_deg.z],
		"array_rotation_deg": [array_rotation_deg.x, array_rotation_deg.y, array_rotation_deg.z],
		"alignment": int(alignment),
	}


static func from_dict(data: Dictionary) -> ArrayPlacerConfig:
	var cfg := ArrayPlacerConfig.new()
	cfg.asset_path = str(data.get("asset_path", ""))
	cfg.count_x = maxi(1, int(data.get("count_x", 1)))
	cfg.count_y = maxi(1, int(data.get("count_y", 1)))
	cfg.count_z = maxi(1, int(data.get("count_z", 1)))
	cfg.pitch_x_mm = float(data.get("pitch_x_mm", 1000.0))
	cfg.pitch_y_mm = float(data.get("pitch_y_mm", 1000.0))
	cfg.pitch_z_mm = float(data.get("pitch_z_mm", 1000.0))
	cfg.start_position_mm = _parse_vec3(data.get("start_position_mm", [0.0, 0.0, 0.0]))
	cfg.item_rotation_deg = _parse_vec3(data.get("item_rotation_deg", [0.0, 0.0, 0.0]))
	cfg.array_rotation_deg = _parse_vec3(data.get("array_rotation_deg", [0.0, 0.0, 0.0]))
	var align_val = data.get("alignment", 0)
	if align_val is String:
		match align_val:
			"先頭", "HEAD", "head", "start":
				cfg.alignment = AlignmentMode.HEAD
			"中央", "CENTER", "center":
				cfg.alignment = AlignmentMode.CENTER
			"末尾", "TAIL", "tail", "end":
				cfg.alignment = AlignmentMode.TAIL
			_:
				cfg.alignment = AlignmentMode.HEAD
	else:
		cfg.alignment = clampi(int(align_val), 0, 2) as AlignmentMode
	return cfg


func save_to_json(file_path: String) -> Error:
	var dir_path := file_path.get_base_dir()
	if not dir_path.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var f := FileAccess.open(file_path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(to_dict(), "\t"))
	f.close()
	return OK


static func load_from_json(file_path: String) -> ArrayPlacerConfig:
	if not FileAccess.file_exists(file_path):
		return null
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return null
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return null
	return from_dict(parsed)


static func _parse_vec3(val) -> Vector3:
	if val is Vector3:
		return val
	if val is Array and val.size() >= 3:
		return Vector3(float(val[0]), float(val[1]), float(val[2]))
	if val is Dictionary:
		return Vector3(float(val.get("x", 0.0)), float(val.get("y", 0.0)), float(val.get("z", 0.0)))
	return Vector3.ZERO
