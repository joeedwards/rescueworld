class_name SpatialGrid
extends RefCounted
## Port of server/src/game/SpatialGrid.ts
## Spatial hash for proximity queries. Cell key is cy * 10000 + cx.

var cell_size: float = 200.0
var inv_cell_size: float = 0.005
var cells: Dictionary = {}


func _init(p_cell_size: float = 200.0) -> void:
	cell_size = p_cell_size
	inv_cell_size = 1.0 / p_cell_size


func clear() -> void:
	cells.clear()


func insert(entity: Dictionary) -> void:
	var cx := int(entity.x * inv_cell_size)
	var cy := int(entity.y * inv_cell_size)
	var k := cy * 10000 + cx
	if not cells.has(k):
		cells[k] = []
	(cells[k] as Array).append(entity)


func query_radius(x: float, y: float, radius: float, out: Array) -> void:
	var min_cx := int((x - radius) * inv_cell_size)
	var max_cx := int((x + radius) * inv_cell_size)
	var min_cy := int((y - radius) * inv_cell_size)
	var max_cy := int((y + radius) * inv_cell_size)
	var r2 := radius * radius
	for cy in range(min_cy, max_cy + 1):
		for cx in range(min_cx, max_cx + 1):
			var cell: Array = cells.get(cy * 10000 + cx, [])
			for e in cell:
				var dx: float = e.x - x
				var dy: float = e.y - y
				if dx * dx + dy * dy <= r2:
					out.append(e)


func query_nearest(x: float, y: float, radius: float) -> Dictionary:
	var min_cx := int((x - radius) * inv_cell_size)
	var max_cx := int((x + radius) * inv_cell_size)
	var min_cy := int((y - radius) * inv_cell_size)
	var max_cy := int((y + radius) * inv_cell_size)
	var best_d2 := radius * radius
	var best: Dictionary = {}
	for cy in range(min_cy, max_cy + 1):
		for cx in range(min_cx, max_cx + 1):
			var cell: Array = cells.get(cy * 10000 + cx, [])
			for e in cell:
				var dx: float = e.x - x
				var dy: float = e.y - y
				var d2 := dx * dx + dy * dy
				if d2 < best_d2:
					best_d2 = d2
					best = e
	return best
