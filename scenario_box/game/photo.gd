extends RefCounted
## Takes a picture of the whole battlefield from straight above, for the flat map: north at the top, `half` metres to every side of
## the middle. It is made of squares, one after the other, so that no single frame has much to do. Changes nothing in the game.

const ACROSS := 3                # squares side by side
const PIXELS := 1024             # of one square
const HIGH := 140.0
const DEEP := 400.0
const HIDDEN := ["snowfall"]     # what falls between the camera and the ground


## Null if there is nothing to take one of, or the battlefield went away meanwhile. `field`: field.gd.
func take(field) -> Image:
	if DisplayServer.get_name() == "headless" or not field.is_open():
		return null
	var g = field.game()
	var half: float = g.arena.half
	var window: Viewport = g.get_viewport()
	var side := SubViewport.new()
	side.size = Vector2i(PIXELS, PIXELS)
	side.world_3d = window.find_world_3d()
	side.msaa_3d = Viewport.MSAA_4X
	side.render_target_update_mode = SubViewport.UPDATE_DISABLED
	side.process_mode = Node.PROCESS_MODE_ALWAYS
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = half * 2.0 / ACROSS
	camera.near = 1.0
	camera.far = DEEP
	if is_instance_valid(g.camera):
		camera.cull_mask = g.camera.cull_mask
	camera.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	side.add_child(camera)
	window.add_child(side)
	camera.make_current()
	var away := []
	for n in HIDDEN:
		var x = g.get(n)
		if is_instance_valid(x) and x is Node3D and x.visible:
			x.visible = false
			away.append(x)
	var out := Image.create_empty(ACROSS * PIXELS, ACROSS * PIXELS, false, Image.FORMAT_RGB8)
	for i in ACROSS * ACROSS:
		var at := Vector2i(i % ACROSS, floori(float(i) / ACROSS))
		var middle := (Vector2(at) + Vector2(0.5, 0.5)) * camera.size - Vector2(half, half)
		camera.position = Vector3(middle.x, HIGH, middle.y)
		side.render_target_update_mode = SubViewport.UPDATE_ONCE
		# The first one waits longer, because the engine makes ready what it has never drawn from here.
		for wait in 3 if i == 0 else 1:
			await RenderingServer.frame_post_draw
			if not is_instance_valid(side) or not field.is_open():
				out = null
				break
			if i == 0 and wait < 2:
				side.render_target_update_mode = SubViewport.UPDATE_ONCE
		if out == null:
			break
		var square: Image = side.get_texture().get_image()
		if square == null or square.is_empty():
			out = null
			break
		square.convert(Image.FORMAT_RGB8)
		out.blit_rect(square, Rect2i(0, 0, PIXELS, PIXELS), at * PIXELS)
	for x in away:
		if is_instance_valid(x):
			x.visible = true
	if is_instance_valid(side):
		side.queue_free()
	return out
