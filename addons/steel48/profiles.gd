@tool
extends RefCounted
## Read-only, validated Blender catalogue. All mesh coordinates in metres.
const DATA = preload("profiles_data.gd")
static var _data: Dictionary = {}
static var _meshes: Dictionary = {}

static func catalog() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string("".join(DATA.CHUNKS))
	return _data.families

static func sources() -> Dictionary:
	catalog()
	return _data.sources

static func build(product: Dictionary, length_mm: float, width_mm: float, anchor: int) -> ArrayMesh:
	if not is_finite(length_mm) or length_mm < 0.001 or length_mm > 1e9 or anchor < 0 or anchor > 4:
		return null
	var plate: bool = product.family == "plate"
	if plate and (not is_finite(width_mm) or width_mm < 0.001 or width_mm > 1e9):
		return null
	var key := var_to_str([product.id, length_mm, width_mm if plate else 0.0, anchor])
	if _meshes.has(key):
		var existing: ArrayMesh = _meshes[key].get_ref()
		if existing != null:
			return existing
	if _meshes.size() >= 128:
		for old in _meshes.keys():
			if _meshes[old].get_ref() == null:
				_meshes.erase(old)
	var length_m := length_mm * 0.001
	var start := -length_m * (0.5 if anchor == 1 else (1.0 if anchor == 2 else 0.0))
	var across := width_mm / 1000.0 if plate else 1.0
	var points: Array = product.points_mm
	var count := points.size()
	var outer := int(product.outer_count)
	var origin_y := 0.0
	for pair in points:
		if anchor == 3:
			origin_y = minf(origin_y, pair[1])
		elif anchor == 4:
			origin_y = maxf(origin_y, pair[1])
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	# Blender (width, length, height) → Godot (length, height, width).
	for end in [false, true]:
		for pair in points:
			vertices.append(Vector3(start + (length_m if end else 0.0),
				(pair[1] - origin_y) * 0.001, pair[0] * across * 0.001))
			normals.append(Vector3.RIGHT if end else Vector3.LEFT)
	# Godot front faces wind clockwise. Flip the near, keep the far.
	for triangle in product.cap:
		var a := int(triangle[0])
		var b := int(triangle[1])
		var c := int(triangle[2])
		indices.append_array(PackedInt32Array([c,b,a, a+count,b+count,c+count]))
	# Independent wall normals preserve sharp edges. Traverse inner loops backwards.
	for k in count:
		var a := k
		var b := (k + 1) % outer
		if k >= outer:
			a = outer + b
			b = k
		var edge := vertices[b] - vertices[a]
		var normal := Vector3.RIGHT.cross(edge).normalized()
		var j := vertices.size()
		for i in [a,b,b+count,a+count]:
			vertices.append(vertices[i])
			normals.append(normal)
		indices.append_array(PackedInt32Array([j,j+1,j+2, j,j+2,j+3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.resource_name = product.label
	_meshes[key] = weakref(mesh)
	return mesh
