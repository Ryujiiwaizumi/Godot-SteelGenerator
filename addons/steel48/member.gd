@tool
class_name 主要鋼材生成ジェネレーター
extends Node3D
## 規格の実寸を保つため Node3D のスケールは 1 のまま使用する。
const Profiles = preload("profiles.gd")
const Finish = preload("finish.gd")
const Grid = preload("res://addons/array_placer/array_placer_core.gd")
const Config = preload("res://addons/array_placer/array_placer_config.gd")
const DIR = [Vector3.RIGHT,Vector3.UP,Vector3.BACK,Vector3.LEFT,Vector3.DOWN,Vector3.FORWARD]
const DEFAULTS = {
 "鋼材種類":"h","部材長mm":6000.0,"切断幅mm":1000.0,"材質":"未指定",
 "配置方向":0,"位置mm":Vector3.ZERO,"回転度":Vector3.ZERO,"基準点":1,
 "表面処理":0,"使用状態":0,"色":Color.WHITE,"金属度":-1.0,"粗さ":-1.0,
 "配列軸":2,"本数":1,"間隔mm":1500.0,"h":"h_h_300x300x10x15"
}
@export_storage var settings: Dictionary = DEFAULTS.duplicate(true):
 set(v):
  settings = DEFAULTS.merged(v,true).duplicate(true)
  notify_property_list_changed()
  refresh()
@export_storage var generated := false:
 set(v):
  generated = v
  refresh()
@export_storage var preset: Dictionary = {}
@export_storage var preview := true:
 set(v):
  preview = v
  refresh()
var holder: Node3D
var queued := false

@export_tool_button("プレビュー 切替") var toggle_action = toggle
@export_tool_button("鋼材生成・更新") var generate_action = generate
@export_tool_button("生成物を削除") var remove_action = erase
@export_tool_button("設定を保存") var save_action = save_settings
@export_tool_button("設定を復元") var restore_action = restore_settings
@export_tool_button("複製（同じ位置）") var copy_action = copy_member

func _ready():
 rebuild()

func refresh():
 if is_inside_tree() and not queued:
  queued = true
  rebuild.call_deferred()

func product() -> Dictionary:
 var key: String = settings["鋼材種類"]
 var rows: Array = Profiles.catalog()[key].products
 var id: String = settings.get(key,rows[0].id)
 for row in rows:
  if row.id == id: return row
 push_error("規格IDがありません: " + id)
 return {}

func unit_mass() -> float:
 var row := product()
 if row.is_empty(): return NAN
 return row.unit * (settings["切断幅mm"] * 0.001 if settings["鋼材種類"] == "plate" else 1.0)

func total_mass() -> float:
 return unit_mass() * settings["部材長mm"] * 0.001 * settings["本数"]

func _get_property_list() -> Array[Dictionary]:
 var items: Array[Dictionary] = []
 if not Engine.is_editor_hint(): return items
 var families: Dictionary = Profiles.catalog()
 var labels := PackedStringArray()
 for k in families: labels.append("丸形鋼管" if k == "round_tube" else families[k].label)
 var specs := PackedStringArray()
 var kind: String = settings["鋼材種類"]
 for row in families[kind].products: specs.append(row.label.replace(",","，"))
 items.append(field("状態",TYPE_STRING,"",true))
 items.append(field("鋼材種類",TYPE_INT,",".join(labels)))
 items.append(field("規格寸法",TYPE_INT,",".join(specs)))
 items.append(field("規格出典",TYPE_STRING,"",true))
 items.append(field("部材長mm",TYPE_FLOAT,"1,1000000,0.1,suffix:mm"))
 if kind == "plate": items.append(field("切断幅mm",TYPE_FLOAT,"1,100000,0.1,suffix:mm"))
 items.append({"name":"材質","type":TYPE_STRING,"hint":PROPERTY_HINT_ENUM_SUGGESTION,"hint_string":"未指定,SS400,SM490A,SN400B,STKR400,STK400","usage":PROPERTY_USAGE_EDITOR})
 items.append(field("単位質量",TYPE_STRING,"",true))
 items.append(field("総質量",TYPE_STRING,"",true))
 items.append(field("配置方向",TYPE_INT,"＋X,＋Y,＋Z,－X,－Y,－Z"))
 items.append(field("基準点",TYPE_INT,"始端中央,部材中央,終端中央,始端下端,始端上端"))
 items.append(field("位置mm",TYPE_VECTOR3))
 items.append(field("回転度",TYPE_VECTOR3))
 items.append(field("配列軸",TYPE_INT,"X,Y,Z"))
 items.append({"name":"本数","type":TYPE_INT,"hint":PROPERTY_HINT_RANGE,"hint_string":"1,1000,1","usage":PROPERTY_USAGE_EDITOR})
 items.append(field("間隔mm",TYPE_FLOAT,"0,1000000,0.1,suffix:mm"))
 items.append(field("表面処理",TYPE_INT,",".join(Finish.FINISHES)))
 items.append(field("使用状態",TYPE_INT,",".join(Finish.STATES)))
 items.append(field("色",TYPE_COLOR))
 for k in ["金属度","粗さ"]: items.append(field(k,TYPE_FLOAT,"-1,1,0.01"))
 return items

func field(key:String,t:int,options:String="",locked:bool=false)->Dictionary:
 var hint := PROPERTY_HINT_NONE
 if not options.is_empty(): hint = PROPERTY_HINT_RANGE if t == TYPE_FLOAT else PROPERTY_HINT_ENUM
 return {"name":key,"type":t,"hint":hint,"hint_string":options,"usage":PROPERTY_USAGE_EDITOR | (PROPERTY_USAGE_READ_ONLY if locked else 0)}

func _get(key:StringName):
 var k := String(key)
 match k:
  "鋼材種類": return Profiles.catalog().keys().find(settings[k])
  "規格寸法": return Profiles.catalog()[settings["鋼材種類"]].products.find(product())
  "規格出典": return "参考寸法 / NOTICE.md 参照"
  "状態": return "生成済み" if generated else ("プレビュー" if preview else "非表示")
  "単位質量": return "%.4f kg/m" % unit_mass()
  "総質量": return "%.4f kg" % total_mass()
 return settings.get(k)

func _set(key:StringName,value)->bool:
 var k := String(key)
 if k == "鋼材種類":
  if value < 0 or value >= Profiles.catalog().size(): return false
  settings[k] = Profiles.catalog().keys()[value]
  notify_property_list_changed()
 elif k == "規格寸法":
  var kind:String = settings["鋼材種類"]
  if value < 0 or value >= Profiles.catalog()[kind].products.size(): return false
  settings[kind] = Profiles.catalog()[kind].products[value].id
 elif DEFAULTS.has(k):
  match k:
   "本数": value = clampi(value,1,1000)
   "配置方向": value = clampi(value,0,5)
   "配列軸": value = clampi(value,0,2)
   "基準点": value = clampi(value,0,4)
   "部材長mm","切断幅mm": value = maxf(value,1.0)
  settings[k] = value
 else: return false
 refresh()
 return true

func rebuild():
 queued = false
 if not is_inside_tree(): return
 if is_instance_valid(holder):
  remove_child(holder)
  holder.queue_free()
  holder = null
 if not generated and not (Engine.is_editor_hint() and preview): return
 var row := product()
 if row.is_empty(): return
 var s := settings
 var shape = Profiles.build(row,s["部材長mm"],s["切断幅mm"],s["基準点"])
 if not shape: return
 var mat := Finish.get_material(s["表面処理"],s["使用状態"],s["色"],s["金属度"],s["粗さ"])
 var cfg := Config.new()
 cfg.start_position_mm = s["位置mm"]
 cfg.array_rotation_deg = s["回転度"]
 var axis: int = s["配列軸"]
 cfg.set(["count_x","count_y","count_z"][axis],s["本数"])
 cfg.set(["pitch_x_mm","pitch_y_mm","pitch_z_mm"][axis],s["間隔mm"])
 holder = Node3D.new()
 holder.name = "SteelBatch"
 add_child(holder,false,Node.INTERNAL_MODE_BACK)
 holder.transform = Grid.compute_container_transform(cfg)
 var orient := Basis(Quaternion(Vector3.RIGHT,DIR[s["配置方向"]]))
 for slot in Grid.compute_slot_transforms(cfg):
  var item := MeshInstance3D.new()
  item.name = slot.name
  item.mesh = shape
  item.material_override = mat
  holder.add_child(item)
  item.transform = slot.local_transform * Transform3D(orient,Vector3.ZERO)

func toggle():
 if generated:
  push_warning("生成済みの部材は常時表示されます。")
  return
 change("プレビュー","preview",not preview)
 refresh()
 notify_property_list_changed()

func change(title:String,prop:String,value):
 var history = Engine.get_singleton("EditorInterface").get_editor_undo_redo()
 history.create_action(title,UndoRedo.MERGE_DISABLE,self)
 history.add_do_property(self,prop,value)
 history.add_undo_property(self,prop,get(prop))
 history.add_do_method(self,"notify_property_list_changed")
 history.add_undo_method(self,"notify_property_list_changed")
 history.commit_action()

func generate():
 if not generated: change("鋼材生成","generated",true)
 else: refresh()

func erase():
 if not generated and not preview: return
 var history = Engine.get_singleton("EditorInterface").get_editor_undo_redo()
 history.create_action("鋼材削除",UndoRedo.MERGE_DISABLE,self)
 for prop in ["generated","preview"]:
  history.add_do_property(self,prop,false)
  history.add_undo_property(self,prop,get(prop))
 history.commit_action()

func save_settings():
 change("鋼材設定保存","preset",settings.duplicate(true))

func restore_settings():
 if not preset.is_empty(): change("鋼材設定復元","settings",preset.duplicate(true))
 else: push_warning("保存された設定がありません。")

func copy_member():
 var root = Engine.get_singleton("EditorInterface").get_edited_scene_root()
 if not owner or owner != root:
  push_warning("編集中のシーン直下またはその子の鋼材を選択してください。")
  return
 var other = get_script().new()
 other.settings = settings.duplicate(true)
 other.generated = generated
 other.preview = preview
 other.visible = visible
 other.preset = preset.duplicate(true)
 other.name = name
 other.transform = transform
 var history = Engine.get_singleton("EditorInterface").get_editor_undo_redo()
 history.create_action("鋼材複製",UndoRedo.MERGE_DISABLE,self)
 history.add_do_method(get_parent(),"add_child",other,true)
 history.add_do_method(other,"set_owner",root)
 history.add_do_reference(other)
 history.add_undo_method(get_parent(),"remove_child",other)
 history.commit_action()


