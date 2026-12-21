class_name Ribbon
## A soft streak through a row of points, for the tails behind shots
## (fx_layer.gd, shot_looks.gd): clear and narrow at its first point (its
## old end), `width` pixels wide and `head` colored at its last. Four
## vertices across (clear edge, color, color, clear edge), so its sides
## fade out instead of ending on a hard line; one batch of triangles.
## (Strikes have their own, lit by how fast the limb goes: swing_trails.gd.)


## `core`: the share of its width that is full color (0-1); `taper`: how
## it narrows toward its old end (1: evenly; under 1: it stays wide longer).
static func draw(canvas: CanvasItem, path: PackedVector2Array, width: float, head: Color, tail: Color, core := 0.5, taper := 1.0) -> void:
	var built := build(path, width, head, tail, core, taper)
	if (built[0] as PackedInt32Array).is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), built[0], built[1], built[2])


## The streak's triangles: [indices, points, colors] (nothing for under
## two points or no width).
static func build(path: PackedVector2Array, width: float, head: Color, tail: Color, core := 0.5, taper := 1.0) -> Array:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var n := path.size()
	if n < 2 or width <= 0.0:
		return [indices, points, colors]
	core = clampf(core, 0.05, 0.95)
	var side := Vector2.UP
	for i in n:
		var k := float(i) / float(n - 1)
		var along := path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]
		if along.length_squared() > 0.0001:
			side = along.normalized().orthogonal()
		var half := width * 0.5 * pow(k, taper)
		var color := tail.lerp(head, k)
		var clear := Color(color, 0.0)
		points.append(path[i] + side * half)
		points.append(path[i] + side * half * core)
		points.append(path[i] - side * half * core)
		points.append(path[i] - side * half)
		colors.append(clear)
		colors.append(color)
		colors.append(color)
		colors.append(clear)
		if i == 0:
			continue
		var b := (i - 1) * 4
		for j in 3:
			indices.append_array([b + j, b + j + 1, b + j + 4, b + j + 1, b + j + 5, b + j + 4])
	return [indices, points, colors]
