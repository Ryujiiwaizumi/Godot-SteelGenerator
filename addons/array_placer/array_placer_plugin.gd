@tool
extends EditorPlugin
## 汎用配列配置ツールの EditorPlugin。
## Godot エディタの Undo/Redo マネージャーを ArrayPlacer ノードへ接続し、
## プラグイン無効化時に外部GLBテンプレートキャッシュを安全に解放する。


func _enter_tree() -> void:
	ArrayPlacer.editor_undo_redo = get_undo_redo()


func _exit_tree() -> void:
	if ArrayPlacer.editor_undo_redo == get_undo_redo():
		ArrayPlacer.editor_undo_redo = null
	ArrayPlacerCore.clear_template_cache()
