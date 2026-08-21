extends Node2D

const W := 720.0
const H := 1280.0
const DOG_POS := Vector2(360, 785)
const DOG_RADIUS := 72.0
const HIVE_POS := Vector2(365, 255)
const ROUND_TIME := 10.0
const MAX_INK := 620.0

var line_points: PackedVector2Array = []
var bees: Array[Dictionary] = []
var drawing := false
var started := false
var finished := false
var won := false
var elapsed := 0.0
var ink_used := 0.0
var dog_health := 3
var bee_spawn_timer := 0.0
var hit_flash := 0.0
var hint_time := 0.0
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press(event.position)
		else:
			_release()
	elif event is InputEventMouseMotion and drawing:
		_drag(event.position)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_press(event.position)
		else:
			_release()
	elif event is InputEventScreenDrag and drawing:
		_drag(event.position)


func _press(pos: Vector2) -> void:
	if _restart_rect().has_point(pos):
		_reset_game()
		return
	if finished:
		return
	if not started and pos.y > 390.0 and pos.y < 1060.0:
		drawing = true
		line_points = PackedVector2Array([pos])
		ink_used = 0.0
		queue_redraw()


func _drag(pos: Vector2) -> void:
	if line_points.is_empty() or ink_used >= MAX_INK:
		return
	var clamped := Vector2(clampf(pos.x, 24.0, W - 24.0), clampf(pos.y, 390.0, 1060.0))
	var last := line_points[-1]
	var distance := last.distance_to(clamped)
	if distance < 8.0:
		return
	if ink_used + distance > MAX_INK:
		clamped = last + last.direction_to(clamped) * (MAX_INK - ink_used)
		distance = last.distance_to(clamped)
	line_points.append(clamped)
	ink_used += distance
	queue_redraw()


func _release() -> void:
	if not drawing:
		return
	drawing = false
	if line_points.size() >= 2 and ink_used > 35.0:
		started = true
		_spawn_initial_bees()
	else:
		line_points.clear()
		ink_used = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	hint_time += delta
	hit_flash = maxf(0.0, hit_flash - delta)
	if not started or finished:
		queue_redraw()
		return

	elapsed += delta
	bee_spawn_timer += delta
	if bee_spawn_timer > 1.45 and bees.size() < 9:
		bee_spawn_timer = 0.0
		_spawn_bee()

	for i in range(bees.size()):
		var bee := bees[i]
		var pos: Vector2 = bee.pos
		var velocity: Vector2 = bee.velocity
		bee.escape_time = maxf(0.0, float(bee.escape_time) - delta)

		if bool(bee.following):
			var path_index: int = int(bee.path_index)
			var side: Vector2 = bee.follow_side
			var target := line_points[path_index] + side * 34.0
			velocity = velocity.lerp(pos.direction_to(target) * 225.0, delta * 7.0)
			# 中间拐点允许稍早切换以保持移动流畅；最后一个端点必须真正到达，
			# 否则蜜蜂会看起来尚未走到线头就开始向狗狗转向。
			var next_index := path_index + int(bee.path_dir)
			var reach_distance := 7.0 if next_index < 0 or next_index >= line_points.size() else 20.0
			if pos.distance_to(target) < reach_distance:
				if next_index < 0 or next_index >= line_points.size():
					# 已经找到线段端点：绕过端点，再恢复直线追击。
					bee.following = false
					# 只留很短的防重复碰撞时间；34px 的沿线偏移已经足够绕开线头。
					bee.escape_time = 0.12
					velocity = pos.direction_to(DOG_POS) * 225.0
				else:
					bee.path_index = next_index
		else:
			var to_dog_before_move := DOG_POS - pos
			velocity = velocity.lerp(to_dog_before_move.normalized() * 210.0, delta * 1.4)
		pos += velocity * delta

		if pos.x < 24.0 or pos.x > W - 24.0:
			velocity.x *= -1.0
			pos.x = clampf(pos.x, 24.0, W - 24.0)
		if pos.y < 100.0 or pos.y > H - 155.0:
			velocity.y *= -1.0
			pos.y = clampf(pos.y, 100.0, H - 155.0)

		var collision := _line_collision(pos, velocity)
		if collision.hit and not bool(bee.following) and float(bee.escape_time) <= 0.0:
			pos = collision.position
			bee = _start_wall_follow(bee, collision)
			velocity = velocity.bounce(collision.normal) * 0.35

		var to_dog := DOG_POS - pos
		if pos.distance_to(DOG_POS) < DOG_RADIUS + 17.0 and float(bee.cooldown) <= 0.0:
			dog_health -= 1
			hit_flash = 0.28
			bee.cooldown = 1.0
			velocity = -to_dog.normalized() * 280.0
			if dog_health <= 0:
				_finish(false)
		bee.cooldown = maxf(0.0, float(bee.cooldown) - delta)
		bee.pos = pos
		bee.velocity = velocity
		bee.phase = float(bee.phase) + delta * 16.0
		bees[i] = bee

	if elapsed >= ROUND_TIME and dog_health > 0:
		_finish(true)
	queue_redraw()


func _line_collision(pos: Vector2, velocity: Vector2) -> Dictionary:
	if line_points.size() < 2:
		return {"hit": false}
	for i in range(line_points.size() - 1):
		var a := line_points[i]
		var b := line_points[i + 1]
		var closest := Geometry2D.get_closest_point_to_segment(pos, a, b)
		var delta := pos - closest
		if delta.length_squared() < 28.0 * 28.0:
			var normal := delta.normalized()
			if normal == Vector2.ZERO:
				normal = (b - a).orthogonal().normalized()
			if velocity.dot(normal) < 0.0:
				return {
					"hit": true,
					"position": closest + normal * 29.0,
					"normal": normal,
					"segment": i,
					"closest": closest
				}
	return {"hit": false}


func _start_wall_follow(bee: Dictionary, collision: Dictionary) -> Dictionary:
	var segment: int = collision.segment
	var closest: Vector2 = collision.closest
	var cost_to_start := closest.distance_to(line_points[segment])
	for i in range(segment - 1, -1, -1):
		cost_to_start += line_points[i + 1].distance_to(line_points[i])
	var cost_to_end := closest.distance_to(line_points[segment + 1])
	for i in range(segment + 1, line_points.size() - 1):
		cost_to_end += line_points[i].distance_to(line_points[i + 1])

	# 不只比较沿线距离，也考虑出口到狗狗的距离，选择更有希望的入口。
	cost_to_start += line_points[0].distance_to(DOG_POS) * 0.45
	cost_to_end += line_points[-1].distance_to(DOG_POS) * 0.45
	bee.following = true
	bee.follow_side = collision.normal
	if cost_to_start <= cost_to_end:
		bee.path_index = segment
		bee.path_dir = -1
	else:
		bee.path_index = segment + 1
		bee.path_dir = 1
	return bee


func _spawn_initial_bees() -> void:
	for i in range(4):
		_spawn_bee(i * 0.65)


func _spawn_bee(offset := 0.0) -> void:
	var angle := rng.randf_range(0.55, 2.55) + offset
	var pos := HIVE_POS + Vector2(cos(angle), sin(angle)) * rng.randf_range(28.0, 60.0)
	var direction := pos.direction_to(DOG_POS).rotated(rng.randf_range(-0.25, 0.25))
	bees.append({
		"pos": pos,
		"velocity": direction * rng.randf_range(165.0, 215.0),
		"phase": rng.randf_range(0.0, TAU),
		"cooldown": 0.0,
		"following": false,
		"path_index": 0,
		"path_dir": 1,
		"follow_side": Vector2.ZERO,
		"escape_time": 0.0
	})


func _finish(success: bool) -> void:
	finished = true
	won = success
	drawing = false


func _reset_game() -> void:
	line_points.clear()
	bees.clear()
	drawing = false
	started = false
	finished = false
	won = false
	elapsed = 0.0
	ink_used = 0.0
	dog_health = 3
	bee_spawn_timer = 0.0
	hit_flash = 0.0
	queue_redraw()


func _draw() -> void:
	# Background
	draw_rect(Rect2(0, 0, W, H), Color("#fff8dc"))
	for y in range(130, 1120, 80):
		draw_line(Vector2(0, y), Vector2(W, y), Color(1, 0.83, 0.45, 0.12), 2)
	_draw_header()
	_draw_hive()
	_draw_dog()
	_draw_barrier()
	for bee in bees:
		_draw_bee(bee)
	_draw_hud()
	if finished:
		_draw_result()


func _draw_header() -> void:
	draw_rect(Rect2(0, 0, W, 105), Color("#f7b733"))
	draw_string(ThemeDB.fallback_font, Vector2(34, 68), "保护狗狗", HORIZONTAL_ALIGNMENT_LEFT, -1, 42, Color("#4d3217"))
	draw_string(ThemeDB.fallback_font, Vector2(500, 62), "第 1 关", HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color("#6f4619"))


func _draw_hive() -> void:
	draw_circle(HIVE_POS, 73, Color("#9b5b24"))
	draw_circle(HIVE_POS, 64, Color("#e89b32"))
	for y in [-32.0, -8.0, 16.0, 40.0]:
		draw_arc(HIVE_POS + Vector2(0, y), 48.0 - abs(y) * 0.35, 0.1, PI - 0.1, 24, Color("#b86c24"), 7)
	draw_circle(HIVE_POS + Vector2(0, 37), 22, Color("#482817"))
	draw_string(ThemeDB.fallback_font, Vector2(305, 357), "危险！蜂巢", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("#a55a1f"))


func _draw_dog() -> void:
	var shake := Vector2.ZERO
	if hit_flash > 0.0:
		shake.x = sin(hit_flash * 120.0) * 9.0
	var p := DOG_POS + shake
	draw_circle(p + Vector2(0, 42), 58, Color("#d98d4f"))
	draw_circle(p, 76, Color("#f4b86f"))
	# Ears
	var left_ear := PackedVector2Array([p + Vector2(-61, -35), p + Vector2(-105, -78), p + Vector2(-78, 18)])
	var right_ear := PackedVector2Array([p + Vector2(61, -35), p + Vector2(105, -78), p + Vector2(78, 18)])
	draw_colored_polygon(left_ear, Color("#bd703f"))
	draw_colored_polygon(right_ear, Color("#bd703f"))
	# Muzzle and face
	draw_circle(p + Vector2(0, 24), 39, Color("#ffe1ad"))
	draw_circle(p + Vector2(-27, -12), 8, Color("#33261e"))
	draw_circle(p + Vector2(27, -12), 8, Color("#33261e"))
	draw_circle(p + Vector2(0, 16), 11, Color("#33261e"))
	draw_arc(p + Vector2(-11, 24), 13, 0.15, 1.45, 10, Color("#4a3124"), 4)
	draw_arc(p + Vector2(11, 24), 13, 1.7, 2.95, 10, Color("#4a3124"), 4)
	draw_string(ThemeDB.fallback_font, p + Vector2(-39, 140), "汪！", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("#8f512e"))


func _draw_barrier() -> void:
	if line_points.size() < 2:
		return
	draw_polyline(line_points, Color(0.24, 0.55, 0.95, 0.20), 34.0, true)
	draw_polyline(line_points, Color("#397dde"), 21.0, true)
	draw_polyline(line_points, Color("#8fc8ff"), 7.0, true)
	for p in line_points:
		if int(p.x + p.y) % 5 == 0:
			draw_circle(p, 3.0, Color.WHITE)


func _draw_bee(bee: Dictionary) -> void:
	var p: Vector2 = bee.pos
	var flap := sin(float(bee.phase)) * 5.0
	draw_circle(p + Vector2(-15, -12 + flap), 14, Color(0.75, 0.9, 1.0, 0.72))
	draw_circle(p + Vector2(15, -12 - flap), 14, Color(0.75, 0.9, 1.0, 0.72))
	draw_circle(p, 20, Color("#f7bd32"))
	draw_line(p + Vector2(-13, -12), p + Vector2(-13, 12), Color("#332719"), 7)
	draw_line(p + Vector2(4, -17), p + Vector2(4, 17), Color("#332719"), 7)
	draw_circle(p + Vector2(15, -5), 3.5, Color("#211a14"))
	draw_line(p + Vector2(-20, 0), p + Vector2(-31, 4), Color("#332719"), 3)


func _draw_hud() -> void:
	var remaining := ceili(maxf(0.0, ROUND_TIME - elapsed))
	draw_rect(Rect2(30, 1110, 660, 135), Color("#fff1bf"), true)
	draw_rect(Rect2(30, 1110, 660, 135), Color("#dcaa47"), false, 4)
	for i in range(3):
		var color := Color("#ef4d4d") if i < dog_health else Color("#d7c8ae")
		_draw_heart(Vector2(62 + i * 43, 1145), color)
	if started:
		draw_string(ThemeDB.fallback_font, Vector2(284, 1162), "坚持 %d 秒" % remaining, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color("#563c22"))
	else:
		var pulse := 0.75 + sin(hint_time * 3.0) * 0.15
		draw_string(ThemeDB.fallback_font, Vector2(190, 1162), "画一条线保护狗狗" , HORIZONTAL_ALIGNMENT_LEFT, -1, 31, Color("#2765b2", pulse))
	var ink_ratio := clampf(1.0 - ink_used / MAX_INK, 0.0, 1.0)
	draw_string(ThemeDB.fallback_font, Vector2(52, 1217), "墨水", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("#6b5538"))
	draw_rect(Rect2(120, 1197, 260, 19), Color("#ddcfad"))
	draw_rect(Rect2(120, 1197, 260 * ink_ratio, 19), Color("#397dde"))
	draw_rect(_restart_rect(), Color("#e09a31"), true)
	draw_string(ThemeDB.fallback_font, Vector2(526, 1218), "重来", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)


func _draw_heart(p: Vector2, color: Color) -> void:
	draw_circle(p + Vector2(-8, 0), 11, color)
	draw_circle(p + Vector2(8, 0), 11, color)
	var points := PackedVector2Array([p + Vector2(-19, 4), p + Vector2(19, 4), p + Vector2(0, 25)])
	draw_colored_polygon(points, color)


func _draw_result() -> void:
	draw_rect(Rect2(70, 430, 580, 360), Color(0.18, 0.12, 0.06, 0.32))
	draw_rect(Rect2(85, 415, 550, 350), Color("#fff9e8"))
	draw_rect(Rect2(85, 415, 550, 350), Color("#e3a73e"), false, 7)
	var title := "救援成功！" if won else "狗狗被蛰了"
	var subtitle := "你成功挡住了蜂群" if won else "换个形状，再试一次吧"
	var color := Color("#e39b22") if won else Color("#d9534f")
	draw_string(ThemeDB.fallback_font, Vector2(0, 525), title, HORIZONTAL_ALIGNMENT_CENTER, W, 48, color)
	draw_string(ThemeDB.fallback_font, Vector2(0, 590), subtitle, HORIZONTAL_ALIGNMENT_CENTER, W, 27, Color("#604b32"))
	draw_rect(Rect2(225, 640, 270, 70), Color("#e09a31"), true)
	draw_string(ThemeDB.fallback_font, Vector2(0, 687), "再玩一次", HORIZONTAL_ALIGNMENT_CENTER, W, 28, Color.WHITE)


func _restart_rect() -> Rect2:
	if finished:
		return Rect2(225, 640, 270, 70)
	return Rect2(500, 1180, 150, 52)
