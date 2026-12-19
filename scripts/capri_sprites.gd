extends Sprite2D

signal petting_started
signal petting_stopped
signal pet_tick(delta: float)
signal fell_asleep
signal woke_up
signal poked
signal got_drowsy
signal undocked

const MOOD_FILES := {
	"neutral":     ["capri-neutral", "capri-idle-attentive"],
	"happy":       ["capri-idle-happy", "capri-idle-smirk"],
	"excited":     ["capri-idle-excited", "capri-idle-laughing"],
	"sad":         ["capri-idle-sad", "capri-idle-concerned"],
	"annoyed":     ["capri-idle-annoyed"],
	"skeptical":   ["capri-idle-skeptical"],
	"surprised":   ["capri-idle-surprised", "capri-idle-surprised_closed"],
	"thinking":    ["capri-idle-thinking", "capri-idle-focused"],
	"sleepy":      ["capri-idle-sleepy"],
	"embarrassed": ["capri-idle-embarrassed"],
	"flirty":      ["capri-idle-flirty", "capri-idle-smirk"],
}
# Optional: eigene Bilder für bestimmte Kombis. Schlüssel = Namen alphabetisch sortiert, mit +
const COMBO_FILES := {
	"embarrassed+flirty": ["capri-idle-embarrassed", "capri-idle-flirty", "capri-idle-smirk"],
}
const MICRO_FILES := {
	"blink": ["capri-idle-blink_half", "capri-idle-blink_closed", "capri-idle-blink_half"],
	"wink":  ["capri-idle-wink_half", "capri-idle-wink_closed", "capri-idle-wink_half"],
	"look":  ["capri-idle-look_left", "capri-idle-look_right", "capri-idle-look_up", "capri-idle-look_down"],
	"mouth": ["capri-idle-mouth_round", "capri-idle-mouth_wide"],
}#capri-idle-mouth_small", 

const DOCK_ANCHOR_LEFT := Vector2(239, 555)
const POSE_SIZE := Vector2(1254, 1254)

@export var mood_hold_seconds := 30.0
@export var interval_seconds: float = 3.0
@export var sprite_folder: String = "res://capri/sprites/v1"
@export var console: Sprite2D
@export var zoom_to_cursor := true
@export var face_point := Vector2.ZERO
@export var ui_margin := 24.0
@onready var home_parent: Control = get_parent()
@export var head_radius := 220.0         # Streichelbereich um face_point (in Bildpunkten)
@export var pet_threshold := 200.0       # wie viel Hin- und Herbewegen nötig ist
@export var pet_decay := 300.0           # wie schnell der Fortschritt zerfällt
@export var sleep_after_seconds := 240.0 # 0 = nie schlafen
@export var show_head_debug := false     # zeigt den Streichelbereich als Kreis
@export var sleep_pose_path := "res://capri/sprites/poses-v2/PNG/capri-sleep.png"
@export var deep_sleep_factor := 0.5   # Tiefschlaf nach weiteren (Faktor × sleep_after_seconds)
@export var dock_left_path := "res://capri/sprites/poses-v2/PNG/capri-dock-left.png"
@export var dock_right_path := "res://capri/sprites/poses-v2/PNG/capri-dock-right.png"
@export_range(0.2, 0.6) var dock_capri_share := 0.34   # Anteil der Screen-Breite für Capri

var pre_dock_pos := Vector2.ZERO
var pre_dock_scale := Vector2.ONE
var docked := false
var pre_dock_texture: Texture2D

var sleep_pose: Texture2D
var drowsy := false

var pet_block_until := 0

var relationship_on := true
var pet_progress := 0.0
var petting := false
var sleeping := false
var last_activity := 0
var headpat: Sprite2D
var headpat_home := Vector2.ZERO

var mood_textures := {}
var combo_textures := {}
var micro_textures := {}
var current_moods: Array = ["neutral"]
var current_pool: Array = []
var base_texture: Texture2D
var mood_set_at := 0
var busy := false          # true, solange eine Mini-Animation läuft
var life_timer: Timer

var textures: Array[Texture2D] = []
var index := -1
var timer: Timer
var hull_cache := {}

var dragging := false
var drag_moved := false
var drag_offset := Vector2i.ZERO
var press_mouse := Vector2i.ZERO

var home_position: Vector2
var home_scale: Vector2
var attached_position: Vector2
var attached_scale: Vector2
var detached := false
var sprite_window: Window

var saving := false

func _ready():
	get_tree().root.gui_embed_subwindows = false
	var w := get_window()
	last_activity = Time.get_ticks_msec()
	headpat = get_node_or_null("Headpat")
	if headpat:
		headpat_home = headpat.position
		headpat.hide()
	queue_redraw()
	w.borderless = true
	w.transparent = true
	w.always_on_top = true
	home_position = position
	home_scale = scale
	_load_textures()
	if textures.is_empty():
		push_warning("Keine Bilder in " + sprite_folder + " gefunden.")
		return
	_rebuild_pool()
	_next_sprite()
	timer = Timer.new()
	timer.wait_time = interval_seconds
	timer.autostart = true
	timer.timeout.connect(_next_sprite)
	add_child(timer)
	life_timer = Timer.new()
	life_timer.one_shot = true
	life_timer.timeout.connect(_life_tick)
	add_child(life_timer)
	life_timer.start(3.0)
	await get_tree().process_frame
	_update_passthrough()

func _unhandled_input(event):
	if docked: return
	if saving:
		return
	if event is InputEventMouseButton:
		register_activity(true)
	elif event is InputEventMouseMotion:
		register_activity(false)
		if not dragging:
			_pet_motion(event)
	if event is InputEventMouseButton and event.pressed and _over_target(event.position):
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(1.1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(1.0 / 1.1)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _over_target(event.position):
				dragging = true
				drag_moved = false
				press_mouse = DisplayServer.mouse_get_position()
				drag_offset = press_mouse - get_window().position
		else:
			if dragging and not drag_moved:
				_next_sprite()
				timer.start()
				poked.emit()
			dragging = false
	elif event is InputEventMouseMotion and dragging:
		var mouse := DisplayServer.mouse_get_position()
		if not drag_moved and Vector2(mouse).distance_to(Vector2(press_mouse)) > 5.0:
			drag_moved = true
		if drag_moved:
			get_window().position = mouse - drag_offset

# Auf welchem Bild darf geklickt, gezogen und gezoomt werden?
func _over_target(pos: Vector2) -> bool:
	var t: Sprite2D = self if detached else console
	return t.get_rect().has_point(t.to_local(pos))

func _load_list(names: Array) -> Array[Texture2D]:
	var list: Array[Texture2D] = []
	for n in names:
		var tex = load(sprite_folder + "/" + n + ".png")
		if tex is Texture2D:
			list.append(tex)
			if not textures.has(tex):
				textures.append(tex)
	return list

func _load_textures():
	textures.clear()
	mood_textures.clear()
	combo_textures.clear()
	micro_textures.clear()
	for k in MOOD_FILES:
		mood_textures[k] = _load_list(MOOD_FILES[k])
	for k in COMBO_FILES:
		combo_textures[k] = _load_list(COMBO_FILES[k])
	for k in MICRO_FILES:
		micro_textures[k] = _load_list(MICRO_FILES[k])
	sleep_pose = null
	if ResourceLoader.exists(sleep_pose_path):
		sleep_pose = load(sleep_pose_path) as Texture2D

func _rebuild_pool():
	var key := "+".join(current_moods)
	if combo_textures.has(key):
		current_pool = combo_textures[key]
	else:
		current_pool = []
		for m in current_moods:
			current_pool.append_array(mood_textures.get(m, []))
	if current_pool.is_empty():
		current_pool = mood_textures.get("neutral", [])

func _next_sprite():
	if docked: return
	if sleeping and sleep_pose:
		base_texture = sleep_pose
		if not busy:
			texture = sleep_pose
		return
	var is_neutral: bool = current_moods.size() == 1 and current_moods[0] == "neutral"
	if not is_neutral and not sleeping and not drowsy and Time.get_ticks_msec() - mood_set_at > mood_hold_seconds * 1000.0:	
		current_moods = ["neutral"]
		_rebuild_pool()
	if current_pool.is_empty():
		return
	var tex: Texture2D = current_pool.pick_random()
	if current_pool.size() > 1:
		while tex == base_texture:
			tex = current_pool.pick_random()
	base_texture = tex
	if not busy:
		texture = tex
	if detached:
		_fit_sprite_window()
	_update_passthrough()

func set_mood(moods: PackedStringArray):
	if docked: return
	var valid: Array = []
	for m in moods:
		var k := m.strip_edges()
		if mood_textures.has(k) and not valid.has(k):
			valid.append(k)
		if valid.size() == 2:
			break
	if valid.is_empty():
		valid = ["neutral"]
	valid.sort()
	current_moods = valid
	mood_set_at = Time.get_ticks_msec()
	_rebuild_pool()
	base_texture = null          # damit sicher ein neues Bild gewählt wird
	_next_sprite()
	if timer:
		timer.start()

# ---------- Mini-Animationen ----------

func _play(frames: Array, step := 0.07):
	if docked: return
	if frames.is_empty() or busy or saving:
		return
	busy = true
	for tex in frames:
		if saving:
			break
		texture = tex
		await get_tree().create_timer(step).timeout
	if not saving:
		texture = base_texture
	busy = false

func _life_tick():
	if docked: return
	life_timer.start(randf_range(2.5, 6.0))
	if busy or saving or petting or sleeping or current_moods.has("sleepy"):
		return
	var r := randf()
	if current_moods.has("flirty") and r < 0.25:
		_play(micro_textures.get("wink", []), 0.09)
	elif r < 0.75:
		_play(micro_textures.get("blink", []), 0.07)
	else:
		var looks: Array = micro_textures.get("look", [])
		if looks.size() >= 4:
			var f = looks[2] if current_moods.has("thinking") else looks.pick_random()
			_play([f], 0.9)

# Mund bewegen, solange sie "spricht"
func talk(duration: float):
	if docked: return
	while busy:
		await get_tree().process_frame
	var frames: Array = micro_textures.get("mouth", [])
	if frames.is_empty() or saving:
		return
	busy = true
	var end := Time.get_ticks_msec() + int(duration * 1000.0)
	var i := 0
	while Time.get_ticks_msec() < end and not saving:
		texture = base_texture if i % 2 == 0 else frames.pick_random()
		i += 1
		await get_tree().create_timer(0.14).timeout
	if not saving:
		texture = base_texture
	busy = false

#------------Screenshot auf Display--------------


func dock() -> Dictionary:
	if sleeping or saving or detached:
		return {}
	var area_node := get_parent() as Control      # der "Screen"
	if area_node == null:
		return {}
	var area := area_node.get_global_rect()
	if not docked:
		pre_dock_texture = texture
		pre_dock_pos = position
		pre_dock_scale = scale
		docked = true
	var cw := area.size.x * dock_capri_share
	# 795 = Breite von der Hand bis zum rechten Rand der Pose, 1101 = Höhe der Pose (Pixel im Original)
	var s := minf(pre_dock_scale.x, minf(cw / 795.0, (area.size.y - 20.0) / 1101.0))
	scale = Vector2(s, s)
	texture = load(dock_left_path)
	var edge_x := area.end.x - cw
	global_position = Vector2(edge_x + (627.0 - DOCK_ANCHOR_LEFT.x) * s, area.get_center().y)
	_update_passthrough()
	return {"side": -1, "hand": Vector2(edge_x, area.get_center().y), "area": area}

func undock() -> void:
	if not docked:
		return
	docked = false
	if pre_dock_texture != null:
		texture = pre_dock_texture
	position = pre_dock_pos
	scale = pre_dock_scale
	undocked.emit()
	_update_passthrough()

# ---------- Streicheln, Schlafen ----------

func _draw():
	if show_head_debug:
		draw_arc(face_point, head_radius, 0.0, TAU, 48, Color.CYAN, 4.0)

func set_relationship(on: bool):
	relationship_on = on
	if not on:
		pet_progress = 0.0
		if petting:
			_stop_petting()

func register_activity(wake: bool):
	last_activity = Time.get_ticks_msec()
	if sleeping and wake:
		_wake_up()
	elif drowsy and not sleeping:
		_clear_drowsy()

func _get_drowsy():
	drowsy = true
	set_mood(PackedStringArray(["sleepy"]))
	got_drowsy.emit()

func _clear_drowsy():
	drowsy = false
	if current_moods.size() == 1 and current_moods[0] == "sleepy":
		set_mood(PackedStringArray(["neutral"]))

func _pet_motion(event: InputEventMouseMotion):
	if not relationship_on or Time.get_ticks_msec() < pet_block_until:
		return
	if to_local(event.position).distance_to(face_point) <= head_radius:
		pet_progress = minf(pet_progress + event.relative.length(), pet_threshold * 3.0)

func pet_cooldown(seconds: float):
	pet_block_until = Time.get_ticks_msec() + int(seconds * 1000.0)
	pet_progress = 0.0
	if petting:
		_stop_petting()

func _process(delta: float):
	if saving:
		return
	var now := Time.get_ticks_msec()
	pet_progress = maxf(0.0, pet_progress - pet_decay * delta)
	if relationship_on:
		if not petting and pet_progress >= pet_threshold:
			_start_petting()
		elif petting and pet_progress < 60.0:
			_stop_petting()
		if petting:
			pet_tick.emit(delta)
	if sleep_after_seconds > 0.0 and not sleeping and not petting and not busy:
		var idle_s := (now - last_activity) / 1000.0
		if not drowsy and idle_s > sleep_after_seconds:
			_get_drowsy()
		elif drowsy and idle_s > sleep_after_seconds * (1.0 + deep_sleep_factor):
			_fall_asleep()

func _start_petting():
	petting = true
	register_activity(true)
	if headpat:
		headpat.position = headpat_home
		headpat.show()
	petting_started.emit()

func _stop_petting():
	petting = false
	pet_progress = 0.0
	if headpat:
		headpat.hide()
	petting_stopped.emit()

func _fall_asleep():
	if docked: undock()
	sleeping = true
	set_mood(PackedStringArray(["sleepy"]))
	fell_asleep.emit()

func _wake_up():
	sleeping = false
	drowsy = false
	last_activity = Time.get_ticks_msec()
	set_mood(PackedStringArray(["surprised"]))
	woke_up.emit()
	await get_tree().create_timer(2.5).timeout
	if not sleeping and current_moods.size() == 1 and current_moods[0] == "surprised":
		set_mood(PackedStringArray(["neutral"]))
		
		
# ---------- Zoom ----------

func _zoom_at(factor: float):
	var old_scale := scale.x
	var new_scale := clampf(old_scale * factor, 0.05, 5.0)
	var ratio := new_scale / old_scale
	if detached:
		scale = Vector2(new_scale, new_scale)
		_fit_sprite_window()
		_update_passthrough()
		return
	var m: Vector2
	if zoom_to_cursor:
		m = get_parent().get_local_mouse_position()
	else:
		m = position + scale * face_point
	position = m + (position - m) * ratio
	scale = Vector2(new_scale, new_scale)

func reset_view():
	scale = home_scale
	if detached:
		_fit_sprite_window()
		_update_passthrough()
	else:
		position = home_position

# ---------- Lösen / Einrasten ----------

func toggle_detached() -> bool:
	if detached:
		_attach()
	else:
		_detach()
	return detached

func _detach():
	attached_position = position
	attached_scale = scale
	dragging = false
	var screen_pos := Vector2(get_window().position) + get_global_transform_with_canvas().origin
	sprite_window = Window.new()
	sprite_window.borderless = true
	sprite_window.transparent = true
	sprite_window.transparent_bg = true
	sprite_window.always_on_top = true
	sprite_window.unresizable = true
	sprite_window.size = Vector2i(64, 64)
	sprite_window.position = Vector2i(screen_pos) - Vector2i(32, 32)
	scale = Vector2(0.4, 0.4)
	get_tree().root.add_child(sprite_window)
	reparent(sprite_window, false)
	detached = true
	position = Vector2(32, 32)
	_fit_sprite_window()
	_update_passthrough()

func _attach():
	dragging = false
	var w := sprite_window
	reparent(home_parent, false)
	position = attached_position
	scale = attached_scale
	detached = false
	sprite_window = null
	w.queue_free()
	_update_passthrough()

# Fenster so groß wie die gezoomte Figur machen, Figur bleibt an derselben Bildschirmstelle
func _fit_sprite_window():
	var w := get_window()
	var s := (Vector2(texture.get_size()) * scale.abs()).ceil() + Vector2(8, 8)
	s = s.min(Vector2(8000, 8000))
	var center_screen := Vector2(w.position) + position
	w.size = Vector2i(s)
	position = s / 2.0
	w.position = Vector2i(center_screen - position)

# ---------- Umriss / Durchklick-Bereich ----------

func _get_hull(tex: Texture2D) -> PackedVector2Array:
	if hull_cache.has(tex):
		return hull_cache[tex]
	var image := tex.get_image()
	if image.is_compressed():
		image.decompress()
	var bitmap := BitMap.new()
	bitmap.create_from_image_alpha(image, 0.1)
	var polygons := bitmap.opaque_to_polygons(Rect2i(Vector2i.ZERO, image.get_size()), 4.0)
	var points := PackedVector2Array()
	for polygon in polygons:
		points.append_array(polygon)
	var hull := Geometry2D.convex_hull(points)
	hull_cache[tex] = hull
	return hull

func _hull_points(target: Sprite2D) -> PackedVector2Array:
	var points := PackedVector2Array()
	var hull := _get_hull(target.texture)
	if hull.size() < 3:
		return points
	var shift := target.offset
	if target.centered:
		shift -= Vector2(target.texture.get_size()) / 2.0
	var xform := target.get_global_transform_with_canvas()
	for p in hull:
		points.append(xform * (p + shift))
	return points

func _update_passthrough():
	if saving:
		return
	# Hauptfenster: Konsole + Textfeld + Blase + Knöpfe
	var main_points := _hull_points(console)
	if main_points.size() >= 3:
		for node in get_tree().get_nodes_in_group("clickable_ui"):
			if not (node is CanvasItem) or not node.is_visible_in_tree():
				continue
			if node is Control:
				var r: Rect2 = node.get_global_rect().grow(ui_margin)
				main_points.append_array(PackedVector2Array([
				r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]))
			elif node is Sprite2D:
				var r: Rect2 = node.get_rect().grow(ui_margin)
				var xf: Transform2D = node.get_global_transform_with_canvas()
				for c in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
					main_points.append(xf * c)
		DisplayServer.window_set_mouse_passthrough(Geometry2D.convex_hull(main_points))
	# Figuren-Fenster: nur die Figur selbst
	if detached and sprite_window:
		var sprite_points := _hull_points(self)
		if sprite_points.size() >= 3:
			sprite_window.mouse_passthrough_polygon = Geometry2D.convex_hull(sprite_points)
			
func enter_saving():
	saving = true
	dragging = false
	if timer:
		timer.stop()
	if life_timer:
		life_timer.stop()
	if petting:
		_stop_petting()
	sleeping = false
	drowsy = false
	texture = null
	textures.clear()
	hull_cache.clear()
	mood_textures.clear()
	combo_textures.clear()
	micro_textures.clear()
	current_pool = []
	base_texture = null
	sleep_pose = null
	

func exit_saving():
	saving = false
	_load_textures()
	current_moods = ["neutral"]
	_rebuild_pool()
	index = -1
	_next_sprite()
	if timer:
		timer.start()
	if life_timer:
		life_timer.start(3.0)
	last_activity = Time.get_ticks_msec()
