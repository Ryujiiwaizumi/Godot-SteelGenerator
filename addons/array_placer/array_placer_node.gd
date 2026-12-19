@tool
class_name ArrayPlacer
extends Node3D
## Godot 4.8 Stable用 汎用配列配置ツール（インスペクターUI層）。
## 実処理はすべて ArrayPlacerCore / ArrayPlacerConfig へ委譲し、
## 本クラスは日本語インスペクター表示・ボタン操作・Undo/Redo連携・再読込時の状態維持を担当する。

## EditorPlugin から注入される Undo/Redo マネージャー（プラグイン有効時に自動設定）
static var editor_undo_redo: EditorUndoRedoManager = null

# 内部設定状態（_get_property_list / _get / _set 経由で日本語名としてインスペクター公開＆保存）
var _asset_path: String = ""
var _count_x: int = 1
var _count_y: int = 1
var _count_z: int = 1
var _pitch_x_mm: float = 1000.0
var _pitch_y_mm: float = 0.0
var _pitch_z_mm: float = 1000.0
var _start_position_mm: Vector3 = Vector3.ZERO
var _item_rotation_deg: Vector3 = Vector3.ZERO
var _array_rotation_deg: Vector3 = Vector3.ZERO
var _alignment: int = ArrayPlacerConfig.AlignmentMode.HEAD
var _preview_enabled: bool = false
var _preset_file_path: String = "user://array_placer_preset.json"
var _is_generated: bool = false
var _last_generated_config_dict: Dictionary = {}
var _last_status_message: String = "待機中"
var _suppress_live_refresh: bool = false
var _pending_live_refresh: bool = false


func _ready() -> void:
	# シーンを保存して再度開いた際に、外部GLB由来の生成済み配列を自動復元する（重複防止付き）
	if _is_generated and get_node_or_null(ArrayPlacerCore.CONTAINER_NAME) == null:
		var cfg := get_config()
		if cfg.validate()["ok"]:
			var res := ArrayPlacerCore.build_array_container(self, cfg, _get_scene_root(), false)
			if res["ok"]:
				_last_generated_config_dict = cfg.to_dict()
				_last_status_message = "再読込時に復元完了（%d個）" % res["count"]
	elif _is_generated:
		_last_generated_config_dict = get_config().to_dict()
	if _preview_enabled and Engine.is_editor_hint():
		_refresh_preview()


# ==============================================================================
# インスペクター日本語プロパティ定義（_get_property_list / _get / _set）
# ==============================================================================

func _get_property_list() -> Array[Dictionary]:
	var props: Array[Dictionary] = []

	props.append({
		"name": "汎用配列配置ツール",
		"type": TYPE_NIL,
		"usage": PROPERTY_USAGE_CATEGORY,
	})

	# --- 1. アセット設定 ---
	props.append({"name": "アセット設定", "type": TYPE_NIL, "usage": PROPERTY_USAGE_GROUP})
	props.append({
		"name": "配置対象アセット",
		"type": TYPE_STRING,
		"hint": PROPERTY_HINT_GLOBAL_FILE,
		"hint_string": "*.glb,*.gltf,*.tscn,*.scn",
		"usage": PROPERTY_USAGE_DEFAULT,
	})

	# --- 2. 配列数量・ピッチ ---
	props.append({"name": "配列数量・ピッチ", "type": TYPE_NIL, "usage": PROPERTY_USAGE_GROUP})
	props.append({
		"name": "X方向配置数",
		"type": TYPE_INT,
		"hint": PROPERTY_HINT_RANGE,
		"hint_string": "1,500,1,or_greater",
		"usage": PROPERTY_USAGE_DEFAULT,
	})
	props.append({
		"name": "Y方向配置数",
		"type": TYPE_INT,
		"hint": PROPERTY_HINT_RANGE,
		"hint_string": "1,500,1,or_greater",
		"usage": PROPERTY_USAGE_DEFAULT,
	})
	props.append({
		"name": "Z方向配置数",
		"type": TYPE_INT,
		"hint": PROPERTY_HINT_RANGE,
		"hint_string": "1,500,1,or_greater",
		"usage": PROPERTY_USAGE_DEFAULT,
	})
	props.append({
		"name": "X方向配置ピッチ（mm）",
		"type": TYPE_FLOAT,
		"hint": PROPERTY_HINT_RANGE,
		"hint_string": "-100000,100000,1,or_greater,or_less",
		"usage": PROPERTY_USAGE_DEFAULT,
	})
	props.append({
		"name": "Y方向配置ピッチ（mm）",
		"type": TYPE_FLOAT,
		"hint": PROPERTY_HINT_RANGE,
		"hint_string": "-100000,100000,1,or_greater,or_less",
		"usage": PROPERTY_USAGE_DEFAULT,
	})
	props.append({
		"name": "Z方向配置ピッチ（mm）",
		"type": TYPE_FLOAT,
		"hint": PROPERTY_HINT_RANGE,
		"hint_string": "-100000,100000,1,or_greater,or_less",
		"usage": PROPERTY_USAGE_DEFAULT,
	})
	props.append({
		"name": "合計配置数",
		"type": TYPE_INT,
		"usage": PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY,
	})

	# --- 3. 位置・回転・基準 ---
	props.append({"name": "位置・回転・基準", "type": TYPE_NIL, "usage": PROPERTY_USAGE_GROUP})
	props.append({
		"name": "配置開始位置（mm）",
		"type": TYPE_VECTOR3,
		"usage": PROPERTY_USAGE_DEFAULT,
	})
	props.append({
		"name": "オブジェクトの回転角度（度）",
		"type": TYPE_VECTOR3,
		"usage": PROPERTY_USAGE_DEFAULT,
	})
	props.append({
		"name": "配列全体の回転角度（度）",
		"type": TYPE_VECTOR3,
		"usage": PROPERTY_USAGE_DEFAULT,
	})
	props.append({
		"name": "配置基準",
		"type": TYPE_INT,
		"hint": PROPERTY_HINT_ENUM,
		"hint_string": "先頭,中央,末尾",
		"usage": PROPERTY_USAGE_DEFAULT,
	})

	# --- 4. 操作 ---
	props.append({"name": "配列操作", "type": TYPE_NIL, "usage": PROPERTY_USAGE_GROUP})
	props.append({
		"name": "プレビュー表示",
		"type": TYPE_BOOL,
		"usage": PROPERTY_USAGE_EDITOR,
	})
	props.append({
		"name": "btn_generate",
		"type": TYPE_CALLABLE,
		"hint": PROPERTY_HINT_TOOL_BUTTON,
		"hint_string": "配列生成,Add",
		"usage": PROPERTY_USAGE_EDITOR,
	})
	props.append({
		"name": "btn_update",
		"type": TYPE_CALLABLE,
		"hint": PROPERTY_HINT_TOOL_BUTTON,
		"hint_string": "配列更新,Reload",
		"usage": PROPERTY_USAGE_EDITOR,
	})
	props.append({
		"name": "btn_release",
		"type": TYPE_CALLABLE,
		"hint": PROPERTY_HINT_TOOL_BUTTON,
		"hint_string": "配列解除（個別オブジェクト化）,Unlink",
		"usage": PROPERTY_USAGE_EDITOR,
	})
	props.append({
		"name": "btn_clear",
		"type": TYPE_CALLABLE,
		"hint": PROPERTY_HINT_TOOL_BUTTON,
		"hint_string": "一括削除,Remove",
		"usage": PROPERTY_USAGE_EDITOR,
	})
	props.append({
		"name": "実行ステータス",
		"type": TYPE_STRING,
		"usage": PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY,
	})

	# --- 5. 設定の保存・復元 ---
	props.append({"name": "設定の保存・復元", "type": TYPE_NIL, "usage": PROPERTY_USAGE_GROUP})
	props.append({
		"name": "設定ファイルパス",
		"type": TYPE_STRING,
		"hint": PROPERTY_HINT_GLOBAL_SAVE_FILE,
		"hint_string": "*.json",
		"usage": PROPERTY_USAGE_DEFAULT,
	})
	props.append({
		"name": "btn_save_config",
		"type": TYPE_CALLABLE,
		"hint": PROPERTY_HINT_TOOL_BUTTON,
		"hint_string": "設定を保存,Save",
		"usage": PROPERTY_USAGE_EDITOR,
	})
	props.append({
		"name": "btn_load_config",
		"type": TYPE_CALLABLE,
		"hint": PROPERTY_HINT_TOOL_BUTTON,
		"hint_string": "設定を復元,Load",
		"usage": PROPERTY_USAGE_EDITOR,
	})

	# --- 内部状態（シーン保存時に永続化・インスペクター非表示） ---
	props.append({
		"name": "_is_generated",
		"type": TYPE_BOOL,
		"usage": PROPERTY_USAGE_STORAGE,
	})

	return props


func _get(property: StringName):
	match String(property):
		"配置対象アセット": return _asset_path
		"X方向配置数": return _count_x
		"Y方向配置数": return _count_y
		"Z方向配置数": return _count_z
		"X方向配置ピッチ（mm）": return _pitch_x_mm
		"Y方向配置ピッチ（mm）": return _pitch_y_mm
		"Z方向配置ピッチ（mm）": return _pitch_z_mm
		"合計配置数": return maxi(1, _count_x) * maxi(1, _count_y) * maxi(1, _count_z)
		"配置開始位置（mm）": return _start_position_mm
		"オブジェクトの回転角度（度）": return _item_rotation_deg
		"配列全体の回転角度（度）": return _array_rotation_deg
		"配置基準": return _alignment
		"プレビュー表示": return _preview_enabled
		"実行ステータス": return _last_status_message
		"設定ファイルパス": return _preset_file_path
		"_is_generated": return _is_generated
		"btn_generate": return Callable(self, "generate_array")
		"btn_update": return Callable(self, "update_array")
		"btn_release": return Callable(self, "release_array")
		"btn_clear": return Callable(self, "clear_array")
		"btn_save_config": return Callable(self, "save_config_to_file")
		"btn_load_config": return Callable(self, "load_config_from_file")
	return null


func _set(property: StringName, value) -> bool:
	var changed_layout := false
	match String(property):
		"配置対象アセット":
			_asset_path = str(value)
			changed_layout = true
		"X方向配置数":
			_count_x = maxi(1, int(value))
			changed_layout = true
		"Y方向配置数":
			_count_y = maxi(1, int(value))
			changed_layout = true
		"Z方向配置数":
			_count_z = maxi(1, int(value))
			changed_layout = true
		"X方向配置ピッチ（mm）":
			_pitch_x_mm = float(value)
			changed_layout = true
		"Y方向配置ピッチ（mm）":
			_pitch_y_mm = float(value)
			changed_layout = true
		"Z方向配置ピッチ（mm）":
			_pitch_z_mm = float(value)
			changed_layout = true
		"配置開始位置（mm）":
			_start_position_mm = value as Vector3
			changed_layout = true
		"オブジェクトの回転角度（度）":
			_item_rotation_deg = value as Vector3
			changed_layout = true
		"配列全体の回転角度（度）":
			_array_rotation_deg = value as Vector3
			changed_layout = true
		"配置基準":
			_alignment = clampi(int(value), 0, 2)
			changed_layout = true
		"プレビュー表示":
			set_preview_enabled(bool(value))
			return true
		"設定ファイルパス":
			_preset_file_path = str(value)
			return true
		"_is_generated":
			_is_generated = bool(value)
			return true
		_:
			return false

	if changed_layout:
		notify_property_list_changed()
		if is_inside_tree():
			if _preview_enabled:
				_refresh_preview()
			if _is_generated and Engine.is_editor_hint() and not _suppress_live_refresh:
				_schedule_live_refresh()
	return true


# ==============================================================================
# 公開API（インスペクターボタン・スクリプト・将来の自然言語指示から共通利用）
# ==============================================================================

## 現在のインスペクター設定から ArrayPlacerConfig を生成して返す。
func get_config() -> ArrayPlacerConfig:
	var cfg := ArrayPlacerConfig.new()
	cfg.asset_path = _asset_path
	cfg.count_x = maxi(1, _count_x)
	cfg.count_y = maxi(1, _count_y)
	cfg.count_z = maxi(1, _count_z)
	cfg.pitch_x_mm = _pitch_x_mm
	cfg.pitch_y_mm = _pitch_y_mm
	cfg.pitch_z_mm = _pitch_z_mm
	cfg.start_position_mm = _start_position_mm
	cfg.item_rotation_deg = _item_rotation_deg
	cfg.array_rotation_deg = _array_rotation_deg
	cfg.alignment = _alignment as ArrayPlacerConfig.AlignmentMode
	return cfg


## ArrayPlacerConfig の内容をインスペクター状態へ反映する。
func set_config(cfg: ArrayPlacerConfig) -> void:
	if cfg == null:
		return
	_asset_path = cfg.asset_path
	_count_x = maxi(1, cfg.count_x)
	_count_y = maxi(1, cfg.count_y)
	_count_z = maxi(1, cfg.count_z)
	_pitch_x_mm = cfg.pitch_x_mm
	_pitch_y_mm = cfg.pitch_y_mm
	_pitch_z_mm = cfg.pitch_z_mm
	_start_position_mm = cfg.start_position_mm
	_item_rotation_deg = cfg.item_rotation_deg
	_array_rotation_deg = cfg.array_rotation_deg
	_alignment = int(cfg.alignment)
	notify_property_list_changed()
	if _preview_enabled and is_inside_tree():
		_refresh_preview()


## 自然言語パーサ等の外部システムから辞書形式で一括指定・生成するための入口API。
func apply_from_dict(data: Dictionary, auto_generate: bool = true) -> Dictionary:
	var cfg := ArrayPlacerConfig.from_dict(data)
	set_config(cfg)
	if auto_generate:
		return generate_array()
	return {"ok": true, "count": cfg.get_total_count()}


## プレビュー表示のON/OFFを切り替える。
func set_preview_enabled(enabled: bool) -> Dictionary:
	_preview_enabled = enabled
	if not is_inside_tree():
		return {"ok": true, "preview": enabled}
	if enabled:
		return _refresh_preview()
	ArrayPlacerCore.clear_preview(self)
	_set_status("プレビュー終了")
	return {"ok": true, "preview": false}


## 配列生成（重複防止付き・Undo/Redo対応）。
func generate_array() -> Dictionary:
	var cfg := get_config()
	var val := cfg.validate()
	if not val["ok"]:
		var msg := " / ".join(val["errors"])
		push_warning("[ArrayPlacer] " + msg)
		_set_status("エラー: " + msg)
		return {"ok": false, "errors": val["errors"], "count": 0}

	var prev_generated := _is_generated
	var prev_dict: Dictionary = _last_generated_config_dict.duplicate(true) if (prev_generated and not _last_generated_config_dict.is_empty()) else cfg.to_dict()
	var next_dict := cfg.to_dict()

	if _can_use_undo_redo():
		editor_undo_redo.create_action("配列生成 (%d個)" % cfg.get_total_count())
		editor_undo_redo.add_do_method(self, "_apply_state_internal", true, next_dict)
		editor_undo_redo.add_undo_method(self, "_apply_state_internal", prev_generated, prev_dict)
		editor_undo_redo.commit_action()
		return {"ok": true, "count": cfg.get_total_count()}

	return _apply_state_internal(true, next_dict)


## 配列更新（既存配列を最新設定で安全に再構築・Undo/Redo対応）。
func update_array() -> Dictionary:
	return generate_array()


## 配列解除（生成済みオブジェクトを親ノード直下へ個別オブジェクト化・Undo/Redo対応）。
func release_array() -> Dictionary:
	var container := get_node_or_null(ArrayPlacerCore.CONTAINER_NAME)
	if container == null:
		_set_status("解除対象の配列がありません")
		return {"ok": false, "error": "解除対象の配列がありません", "released_count": 0}
	var parent_node := get_parent()
	if parent_node == null:
		_set_status("エラー: 親ノードが存在しません")
		return {"ok": false, "error": "親ノードが存在しません", "released_count": 0}

	var prev_dict: Dictionary = _last_generated_config_dict.duplicate(true) if not _last_generated_config_dict.is_empty() else get_config().to_dict()

	if _can_use_undo_redo():
		# Do: 個別化 / Undo: 個別化ノードを削除して配列コンテナを再復元
		var res := ArrayPlacerCore.release_array_to_individual_nodes(self, parent_node, _get_scene_root())
		if not res["ok"]:
			_set_status("エラー: " + res["error"])
			return {"ok": false, "error": res["error"], "released_count": 0}
		var released_names: Array[String] = []
		for n: Node3D in res["released"]:
			released_names.append(n.name)
		_is_generated = false
		_set_status("配列解除完了（個別化 %d個）" % released_names.size())

		# 実行済み状態に対してUndo/Redo履歴を記録（execute=false）
		editor_undo_redo.create_action("配列解除 (%d個)" % released_names.size())
		editor_undo_redo.add_do_method(self, "_redo_release_internal", prev_dict)
		editor_undo_redo.add_undo_method(self, "_undo_release_internal", parent_node, released_names, prev_dict)
		editor_undo_redo.commit_action(false)
		return {"ok": true, "released_count": released_names.size(), "released": res["released"]}

	var res := ArrayPlacerCore.release_array_to_individual_nodes(self, parent_node, _get_scene_root())
	if not res["ok"]:
		_set_status("エラー: " + res["error"])
		return {"ok": false, "error": res["error"], "released_count": 0}
	_is_generated = false
	_set_status("配列解除完了（個別化 %d個）" % res["released"].size())
	return {"ok": true, "released_count": res["released"].size(), "released": res["released"]}


## 生成した配列のみを一括削除する（他オブジェクトには一切触れない・Undo/Redo対応）。
func clear_array() -> Dictionary:
	var prev_generated := _is_generated
	var prev_dict: Dictionary = _last_generated_config_dict.duplicate(true) if (prev_generated and not _last_generated_config_dict.is_empty()) else get_config().to_dict()

	if _can_use_undo_redo():
		editor_undo_redo.create_action("配列一括削除")
		editor_undo_redo.add_do_method(self, "_apply_state_internal", false, prev_dict)
		editor_undo_redo.add_undo_method(self, "_apply_state_internal", prev_generated, prev_dict)
		editor_undo_redo.commit_action()
		return {"ok": true}

	return _apply_state_internal(false, prev_dict)


## 現在の設定値をJSONファイルへ保存する。
func save_config_to_file(path_override: String = "") -> Error:
	var target := path_override if not path_override.is_empty() else _preset_file_path
	var err := get_config().save_to_json(target)
	if err == OK:
		_set_status("設定を保存しました: " + target)
	else:
		_set_status("設定保存失敗 (err=%d)" % err)
	return err


## JSONファイルから設定値を復元する。
func load_config_from_file(path_override: String = "") -> bool:
	var target := path_override if not path_override.is_empty() else _preset_file_path
	var cfg := ArrayPlacerConfig.load_from_json(target)
	if cfg == null:
		_set_status("設定復元失敗: " + target)
		return false
	set_config(cfg)
	_set_status("設定を復元しました: " + target)
	return true


# ==============================================================================
# 内部実行・Undo/Redoコールバック
# ==============================================================================

func _apply_state_internal(should_generate: bool, cfg_dict: Dictionary) -> Dictionary:
	var cfg := ArrayPlacerConfig.from_dict(cfg_dict)
	_suppress_live_refresh = true
	set_config(cfg)
	_suppress_live_refresh = false
	if not should_generate:
		var removed := ArrayPlacerCore.clear_array_container(self)
		_is_generated = false
		_set_status("配列を削除しました（%d個）" % removed)
		return {"ok": true, "removed": removed, "count": 0}

	ArrayPlacerCore.clear_preview(self)
	_preview_enabled = false
	var res := ArrayPlacerCore.build_array_container(self, cfg, _get_scene_root(), false)
	if res["ok"]:
		_is_generated = true
		_last_generated_config_dict = cfg.to_dict()
		_set_status("配列生成完了（%d個）" % res["count"])
	else:
		_set_status("配列生成失敗: " + " / ".join(res["errors"]))
	return res


func _redo_release_internal(cfg_dict: Dictionary) -> void:
	if get_node_or_null(ArrayPlacerCore.CONTAINER_NAME) == null:
		_apply_state_internal(true, cfg_dict)
	var parent_node := get_parent()
	if parent_node != null:
		ArrayPlacerCore.release_array_to_individual_nodes(self, parent_node, _get_scene_root())
		_is_generated = false
		_set_status("配列解除（Redo）")


func _undo_release_internal(parent_node: Node, released_names: Array[String], cfg_dict: Dictionary) -> void:
	if is_instance_valid(parent_node):
		for nname in released_names:
			var node := parent_node.get_node_or_null(nname)
			if node != null:
				parent_node.remove_child(node)
				node.free()
	_apply_state_internal(true, cfg_dict)
	_set_status("配列解除を取り消しました（Undo）")


func _schedule_live_refresh() -> void:
	if _pending_live_refresh:
		return
	_pending_live_refresh = true
	call_deferred("_execute_live_refresh")


func _execute_live_refresh() -> void:
	_pending_live_refresh = false
	if not is_inside_tree() or not _is_generated:
		return
	var cfg := get_config()
	var val := cfg.validate()
	if not val["ok"]:
		return
	var res := ArrayPlacerCore.build_array_container(self, cfg, _get_scene_root(), false)
	if res["ok"]:
		_last_generated_config_dict = cfg.to_dict()
		_set_status("配列自動更新完了（%d個）" % res["count"])


func _refresh_preview() -> Dictionary:
	var cfg := get_config()
	var res := ArrayPlacerCore.build_preview(self, cfg)
	if res["ok"]:
		_set_status("プレビュー表示中（%d個）" % res["count"])
	else:
		_set_status("プレビュー失敗: " + " / ".join(res["errors"]))
	return res


func _get_scene_root() -> Node:
	if Engine.is_editor_hint() and get_tree() != null:
		var edited := get_tree().edited_scene_root
		if edited != null:
			return edited
	return owner if owner != null else self


func _can_use_undo_redo() -> bool:
	return Engine.is_editor_hint() and editor_undo_redo != null


func _set_status(msg: String) -> void:
	_last_status_message = msg
	notify_property_list_changed()
