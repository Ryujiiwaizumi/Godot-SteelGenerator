@tool
class_name ArrayPlacerCore
extends RefCounted
## UI非依存の汎用配列配置エンジン。
## インスペクターUI（ArrayPlacer）だけでなく、自然言語コマンド処理・自動スクリプトからも
## 直接呼び出し可能なステートレスAPIを提供する。
##
## 設計方針:
## - 入力寸法は mm（ArrayPlacerConfig）、Godot内部では m へ変換
## - 原本アセットのファイル複製を行わず、Mesh / Material / Texture リソースを全インスタンスで共有
## - 管理対象コンテナ（ArrayContainer / _ArrayPreview）のみ操作し、シーン内の他ノードには一切触れない
## - 大量配置時のプレビューは MultiMeshInstance3D による単一ドローコール描画で軽量化

const CONTAINER_NAME := "ArrayContainer"
const PREVIEW_NAME := "_ArrayPreview"
const META_MANAGED_BY_ARRAY_PLACER := &"array_placer_managed"
const META_SOURCE_PATH := &"array_placer_source_path"
const META_GRID_INDEX := &"array_placer_grid_index"

## 外部GLBの共有キャッシュ: path -> { "mtime": int, "template": Node3D, "aabb": AABB, "meshes": Array[Dictionary] }
static var _external_glb_cache: Dictionary = {}
## プレビュー用半透明マテリアル（共有）
static var _preview_material: StandardMaterial3D = null


## 全配置スロットのローカル変換行列リストを計算する（純粋関数・テスト容易）。
## 返却配列の各要素: { "index": Vector3i, "name": String, "local_transform": Transform3D }
static func compute_slot_transforms(config: ArrayPlacerConfig) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	var cx := maxi(1, config.count_x)
	var cy := maxi(1, config.count_y)
	var cz := maxi(1, config.count_z)
	var pitch_m := config.get_pitch_meters()
	var align_offset := config.get_alignment_offset_meters()
	var item_basis := Basis.from_euler(Vector3(
		deg_to_rad(config.item_rotation_deg.x),
		deg_to_rad(config.item_rotation_deg.y),
		deg_to_rad(config.item_rotation_deg.z)
	))

	for ix in range(cx):
		for iy in range(cy):
			for iz in range(cz):
				var local_pos := align_offset + Vector3(
					float(ix) * pitch_m.x,
					float(iy) * pitch_m.y,
					float(iz) * pitch_m.z
				)
				slots.append({
					"index": Vector3i(ix, iy, iz),
					"name": "Item_%02d_%02d_%02d" % [ix, iy, iz],
					"local_transform": Transform3D(item_basis, local_pos),
				})
	return slots


## 配列コンテナ自身のローカルトランスフォーム（開始位置 mm→m + 配列全体回転）を返す。
static func compute_container_transform(config: ArrayPlacerConfig) -> Transform3D:
	var arr_basis := Basis.from_euler(Vector3(
		deg_to_rad(config.array_rotation_deg.x),
		deg_to_rad(config.array_rotation_deg.y),
		deg_to_rad(config.array_rotation_deg.z)
	))
	return Transform3D(arr_basis, config.get_start_position_meters())


## 指定パスがプロジェクト内（res://）リソースか判定する。
static func is_res_asset(asset_path: String) -> bool:
	return asset_path.begins_with("res://") and ResourceLoader.exists(asset_path)


## 外部GLB/GLTF または res:// PackedScene から共有テンプレートを読み込む。
## 原本のファイル複製は一切行わず、Mesh/Material/Texture をメモリ上で共有する。
static func load_asset_template(asset_path: String) -> Dictionary:
	if is_res_asset(asset_path):
		var packed := ResourceLoader.load(asset_path) as PackedScene
		if packed == null:
			return {"ok": false, "error": "PackedSceneの読み込みに失敗しました: " + asset_path}
		var temp := packed.instantiate() as Node3D
		if temp == null:
			return {"ok": false, "error": "ルートノードがNode3Dではありません: " + asset_path}
		var mesh_entries := _extract_mesh_entries(temp)
		var aabb := _compute_entries_aabb(mesh_entries)
		temp.free()
		return {
			"ok": true,
			"kind": "packed_scene",
			"packed": packed,
			"aabb": aabb,
			"mesh_entries": mesh_entries,
		}

	# 外部GLB/GLTF（例: E:/AI共有/.../MD_1x2.glb）を複製せず直接ロード＆キャッシュ共有
	if not FileAccess.file_exists(asset_path):
		return {"ok": false, "error": "ファイルが存在しません: " + asset_path}

	var mtime := FileAccess.get_modified_time(asset_path)
	if _external_glb_cache.has(asset_path):
		var cached: Dictionary = _external_glb_cache[asset_path]
		if cached.get("mtime", -1) == mtime and is_instance_valid(cached.get("template")):
			return {
				"ok": true,
				"kind": "external_gltf",
				"template": cached["template"],
				"aabb": cached["aabb"],
				"mesh_entries": cached["mesh_entries"],
			}
		# 更新された場合は古いテンプレートを破棄
		var old_tpl = cached.get("template")
		if is_instance_valid(old_tpl):
			old_tpl.free()
		_external_glb_cache.erase(asset_path)

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	# エディタ実行時に外部GLBフォルダへPNGを書き出さないようメモリ上で埋め込み展開する
	state.handle_binary_image = GLTFState.HANDLE_BINARY_EMBED_AS_UNCOMPRESSED
	var err := doc.append_from_file(asset_path, state)
	if err != OK:
		return {"ok": false, "error": "GLTFDocument読み込み失敗 (err=%d): %s" % [err, asset_path]}
	var tpl := doc.generate_scene(state) as Node3D
	if tpl == null:
		return {"ok": false, "error": "GLTFシーン生成結果がNode3Dではありません: " + asset_path}

	# Godotエディタ内では GLTFDocument.generate_scene() が ImporterMeshInstance3D を生成するため、
	# テンプレート段階で MeshInstance3D（共有 ArrayMesh）へ正規化する。
	_normalize_importer_meshes(tpl)

	var entries := _extract_mesh_entries(tpl)
	var aabb := _compute_entries_aabb(entries)
	_external_glb_cache[asset_path] = {
		"mtime": mtime,
		"template": tpl,
		"aabb": aabb,
		"mesh_entries": entries,
	}
	return {
		"ok": true,
		"kind": "external_gltf",
		"template": tpl,
		"aabb": aabb,
		"mesh_entries": entries,
	}


## キャッシュされた外部GLBテンプレートを解放する（終了時・テスト後クリーンアップ用）。
static func clear_template_cache() -> void:
	for entry in _external_glb_cache.values():
		var tpl = entry.get("template")
		if is_instance_valid(tpl):
			tpl.free()
	_external_glb_cache.clear()


## 配列コンテナ（ArrayContainer）を生成または再構築する。
## 重複生成を防止するため、既存の ArrayContainer がある場合は先に安全に除去する。
## owner_root: シーン保存時の owner（外部GLBかつ配列管理中の場合は巨大シリアライズ防止のため null 可）
static func build_array_container(
	host: Node3D,
	config: ArrayPlacerConfig,
	scene_root: Node = null,
	persist_external_nodes: bool = false
) -> Dictionary:
	var val := config.validate()
	if not val["ok"]:
		return {"ok": false, "errors": val["errors"], "count": 0}

	var tpl_res := load_asset_template(config.asset_path)
	if not tpl_res["ok"]:
		return {"ok": false, "errors": [tpl_res["error"]], "count": 0}

	# 重複生成防止：管理下の既存コンテナのみ削除
	clear_array_container(host)

	var container := Node3D.new()
	container.name = CONTAINER_NAME
	container.transform = compute_container_transform(config)
	container.set_meta(META_MANAGED_BY_ARRAY_PLACER, true)
	container.set_meta(META_SOURCE_PATH, config.asset_path)
	host.add_child(container)

	var is_packed: bool = (str(tpl_res.get("kind", "")) == "packed_scene")
	var should_set_owner: bool = (scene_root != null) and (is_packed or persist_external_nodes)
	if should_set_owner:
		container.owner = scene_root

	var slots := compute_slot_transforms(config)
	for slot in slots:
		var item := _instantiate_shared_item(tpl_res, slot["name"])
		item.transform = slot["local_transform"]
		item.set_meta(META_MANAGED_BY_ARRAY_PLACER, true)
		item.set_meta(META_SOURCE_PATH, config.asset_path)
		item.set_meta(META_GRID_INDEX, slot["index"])
		container.add_child(item)
		if should_set_owner:
			if is_packed:
				# PackedSceneインスタンスはルートにのみ owner を設定（シーン参照を維持）
				item.owner = scene_root
			else:
				_set_owner_recursive(item, scene_root)

	return {
		"ok": true,
		"errors": [],
		"count": slots.size(),
		"container": container,
		"kind": tpl_res["kind"],
		"item_aabb": tpl_res["aabb"],
	}


## 管理下の配列コンテナのみを安全に削除する（シーン内の他ノードには一切触れない）。
static func clear_array_container(host: Node3D) -> int:
	var removed := 0
	var container := host.get_node_or_null(CONTAINER_NAME)
	if container != null and container.get_meta(META_MANAGED_BY_ARRAY_PLACER, false):
		removed = container.get_child_count()
		host.remove_child(container)
		container.free()
	return removed


## 軽量プレビュー（MultiMeshInstance3D によるバッチ描画）を構築・更新する。
## 大量配置（数十〜数千個）でもエディタ上で軽快に動作する。保存対象外（owner = null）。
static func build_preview(host: Node3D, config: ArrayPlacerConfig) -> Dictionary:
	clear_preview(host)
	var val := config.validate()
	if not val["ok"]:
		return {"ok": false, "errors": val["errors"]}

	var tpl_res := load_asset_template(config.asset_path)
	if not tpl_res["ok"]:
		return {"ok": false, "errors": [tpl_res["error"]]}

	var preview_root := Node3D.new()
	preview_root.name = PREVIEW_NAME
	preview_root.transform = compute_container_transform(config)
	preview_root.set_meta(META_MANAGED_BY_ARRAY_PLACER, true)
	host.add_child(preview_root)

	var slots := compute_slot_transforms(config)
	var entries: Array = tpl_res["mesh_entries"]
	var pmat := _get_preview_material()

	# パーツごとの共有 Mesh を MultiMeshInstance3D 化して1パーツ=1ドローコールで全配置を描画
	for ei in range(entries.size()):
		var entry: Dictionary = entries[ei]
		var mesh: Mesh = entry["mesh"]
		var local_xf: Transform3D = entry["transform"]
		if mesh == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = slots.size()
		for si in range(slots.size()):
			var slot_xf: Transform3D = slots[si]["local_transform"]
			mm.set_instance_transform(si, slot_xf * local_xf)

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "PreviewMM_%02d" % ei
		mmi.multimesh = mm
		mmi.material_override = pmat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		preview_root.add_child(mmi)

	return {"ok": true, "errors": [], "count": slots.size()}


## プレビューノードを除去する。
static func clear_preview(host: Node3D) -> void:
	var prev := host.get_node_or_null(PREVIEW_NAME)
	if prev != null:
		host.remove_child(prev)
		prev.free()


## 配列解除（個別オブジェクト化）：
## ArrayContainer 内の各配置アイテムをグローバル座標・回転を保持したまま
## target_parent（通常は host の親ノード）直下へ独立ノードとして移動する。
static func release_array_to_individual_nodes(
	host: Node3D,
	target_parent: Node,
	scene_root: Node = null
) -> Dictionary:
	var container := host.get_node_or_null(CONTAINER_NAME) as Node3D
	if container == null or not container.get_meta(META_MANAGED_BY_ARRAY_PLACER, false):
		return {"ok": false, "error": "解除対象の生成済み配列がありません。", "released": []}
	if target_parent == null:
		return {"ok": false, "error": "配置先の親ノードが存在しません。", "released": []}

	var released: Array[Node3D] = []
	var children := container.get_children()
	for child in children:
		if not (child is Node3D):
			continue
		var item := child as Node3D
		var xf_global := item.global_transform
		var is_packed_inst := not item.scene_file_path.is_empty()

		container.remove_child(item)
		item.name = _make_unique_name(target_parent, host.name + "_" + item.name)
		target_parent.add_child(item)
		item.global_transform = xf_global
		item.remove_meta(META_MANAGED_BY_ARRAY_PLACER)
		if scene_root != null:
			if is_packed_inst:
				item.owner = scene_root
			else:
				_set_owner_recursive(item, scene_root)
		released.append(item)

	host.remove_child(container)
	container.free()
	return {"ok": true, "error": "", "released": released}


## 配列配置済みアイテム間の実測最小隙間・全体外形・リソース共有数を計測する（検証・診断用）。
static func inspect_generated_array(host: Node3D) -> Dictionary:
	var container := host.get_node_or_null(CONTAINER_NAME) as Node3D
	if container == null:
		return {"exists": false, "count": 0}

	var items: Array[Node3D] = []
	for c in container.get_children():
		if c is Node3D:
			items.append(c as Node3D)

	var unique_meshes := {}
	var unique_materials := {}
	var total_mesh_instances := 0
	var grid_aabbs: Dictionary = {} # Vector3i -> AABB
	var overall_min := Vector3(1e9, 1e9, 1e9)
	var overall_max := Vector3(-1e9, -1e9, -1e9)

	for item in items:
		var item_min := Vector3(1e9, 1e9, 1e9)
		var item_max := Vector3(-1e9, -1e9, -1e9)
		var stack: Array[Node] = [item]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D:
				var mi := n as MeshInstance3D
				total_mesh_instances += 1
				if mi.mesh != null:
					unique_meshes[mi.mesh.get_instance_id()] = true
					for si in range(mi.mesh.get_surface_count()):
						var mat := mi.get_active_material(si)
						if mat != null:
							unique_materials[mat.get_instance_id()] = mat.resource_name
				var aabb: AABB = mi.global_transform * mi.get_aabb()
				item_min = item_min.min(aabb.position)
				item_max = item_max.max(aabb.end)
			for ch in n.get_children():
				stack.append(ch)
		overall_min = overall_min.min(item_min)
		overall_max = overall_max.max(item_max)
		if item.has_meta(META_GRID_INDEX):
			var gi: Vector3i = item.get_meta(META_GRID_INDEX)
			grid_aabbs[gi] = AABB(item_min, item_max - item_min)

	# 隣接隙間（X方向・Z方向）を全ペアで計測
	var gaps_x_mm: Array[float] = []
	var gaps_z_mm: Array[float] = []
	for gi: Vector3i in grid_aabbs.keys():
		var cur: AABB = grid_aabbs[gi]
		var nx := gi + Vector3i(1, 0, 0)
		if grid_aabbs.has(nx):
			var nxt: AABB = grid_aabbs[nx]
			gaps_x_mm.append((nxt.position.x - cur.end.x) * 1000.0)
		var nz := gi + Vector3i(0, 0, 1)
		if grid_aabbs.has(nz):
			var nzt: AABB = grid_aabbs[nz]
			gaps_z_mm.append((nzt.position.z - cur.end.z) * 1000.0)

	return {
		"exists": true,
		"count": items.size(),
		"total_mesh_instances": total_mesh_instances,
		"unique_mesh_count": unique_meshes.size(),
		"unique_material_count": unique_materials.size(),
		"overall_min_m": overall_min,
		"overall_max_m": overall_max,
		"overall_size_m": overall_max - overall_min,
		"gap_x_count": gaps_x_mm.size(),
		"gap_x_min_mm": gaps_x_mm.min() if not gaps_x_mm.is_empty() else 0.0,
		"gap_x_max_mm": gaps_x_mm.max() if not gaps_x_mm.is_empty() else 0.0,
		"gap_z_count": gaps_z_mm.size(),
		"gap_z_min_mm": gaps_z_mm.min() if not gaps_z_mm.is_empty() else 0.0,
		"gap_z_max_mm": gaps_z_mm.max() if not gaps_z_mm.is_empty() else 0.0,
	}


# ==============================================================================
# 内部ヘルパー
# ==============================================================================

static func _normalize_importer_meshes(root_node: Node) -> void:
	var children := root_node.get_children()
	for child in children:
		_normalize_importer_meshes(child)
		if child.is_class("ImporterMeshInstance3D"):
			var imp_mesh = child.get("mesh")
			var array_mesh: Mesh = null
			if imp_mesh != null and imp_mesh.has_method("get_mesh"):
				array_mesh = imp_mesh.call("get_mesh") as Mesh
			var mi := MeshInstance3D.new()
			var orig_name := child.name
			mi.transform = (child as Node3D).transform
			mi.visible = (child as Node3D).visible
			mi.mesh = array_mesh
			# 子ノードがあれば引き継ぐ
			for grand in child.get_children():
				child.remove_child(grand)
				mi.add_child(grand)
			var idx := child.get_index()
			root_node.remove_child(child)
			child.free()
			mi.name = orig_name
			root_node.add_child(mi)
			root_node.move_child(mi, idx)


static func _instantiate_shared_item(tpl_res: Dictionary, item_name: String) -> Node3D:
	if tpl_res["kind"] == "packed_scene":
		var packed: PackedScene = tpl_res["packed"]
		var inst := packed.instantiate() as Node3D
		inst.name = item_name
		return inst

	# 外部GLBテンプレートのノード構造・相対Transformを保ちつつ、
	# Mesh / Material / Texture 参照を複製せず100%共有する軽量クローンを構築
	var tpl_root: Node3D = tpl_res["template"]
	var root_copy := Node3D.new()
	root_copy.name = item_name
	_clone_shared_subtree(tpl_root, root_copy)
	return root_copy


static func _clone_shared_subtree(src: Node, dst_parent: Node) -> void:
	for child in src.get_children():
		var copy: Node
		if child is MeshInstance3D:
			var src_mi := child as MeshInstance3D
			var mi := MeshInstance3D.new()
			mi.name = src_mi.name
			mi.transform = src_mi.transform
			# 共有 Mesh リソース（内部のマテリアル・テクスチャ含む）をそのまま参照
			mi.mesh = src_mi.mesh
			mi.material_override = src_mi.material_override
			for si in range(src_mi.get_surface_override_material_count()):
				var ov := src_mi.get_surface_override_material(si)
				if ov != null:
					mi.set_surface_override_material(si, ov)
			copy = mi
		elif child is Node3D:
			var n3 := Node3D.new()
			n3.name = child.name
			n3.transform = (child as Node3D).transform
			copy = n3
		else:
			continue
		dst_parent.add_child(copy)
		_clone_shared_subtree(child, copy)


static func _extract_mesh_entries(root_node: Node3D) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	_walk_mesh_entries(root_node, Transform3D.IDENTITY, entries)
	return entries


static func _walk_mesh_entries(node: Node, acc_xf: Transform3D, entries: Array[Dictionary]) -> void:
	for child in node.get_children():
		if child is Node3D:
			var c3 := child as Node3D
			var cur_xf := acc_xf * c3.transform
			if c3 is MeshInstance3D:
				var mi := c3 as MeshInstance3D
				if mi.mesh != null:
					entries.append({"mesh": mi.mesh, "transform": cur_xf})
			_walk_mesh_entries(c3, cur_xf, entries)


static func _compute_entries_aabb(entries: Array[Dictionary]) -> AABB:
	if entries.is_empty():
		return AABB(Vector3.ZERO, Vector3.ZERO)
	var mins := Vector3(1e9, 1e9, 1e9)
	var maxs := Vector3(-1e9, -1e9, -1e9)
	for entry in entries:
		var mesh: Mesh = entry["mesh"]
		var xf: Transform3D = entry["transform"]
		var aabb: AABB = xf * mesh.get_aabb()
		mins = mins.min(aabb.position)
		maxs = maxs.max(aabb.end)
	return AABB(mins, maxs - mins)


static func _set_owner_recursive(node: Node, owner_node: Node) -> void:
	node.owner = owner_node
	for c in node.get_children():
		_set_owner_recursive(c, owner_node)


static func _make_unique_name(parent: Node, base_name: String) -> String:
	if parent.get_node_or_null(base_name) == null:
		return base_name
	var idx := 1
	while parent.get_node_or_null("%s_%d" % [base_name, idx]) != null:
		idx += 1
	return "%s_%d" % [base_name, idx]


static func _get_preview_material() -> StandardMaterial3D:
	if _preview_material == null:
		_preview_material = StandardMaterial3D.new()
		_preview_material.albedo_color = Color(0.15, 0.72, 1.0, 0.38)
		_preview_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_preview_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_preview_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _preview_material
