extends Node2D
#"gemini-3.8-flash", "gemini-3.7-flash", 
const MODELS := ["gemini-3.6-flash", "gemini-3.5-flash-lite", "gemini-3.1-flash-lite"]
const FALLBACK_CODES := [404, 429, 500, 503, 504]
const KEY_FILE := "user://gemini_key.txt"
const MAX_HISTORY := 20
const DEFAULT_LOOK_PROMPT := "Look at my screen and comment briefly on what you see."
const SCREENSHOT_MAX_WIDTH := 1024
const MIN_BUBBLE_SIZE := Vector2(160, 80)
const SYSTEM_PROMPT := "Du bist Capri, eine Desktop-Begleiterin. Persönlichkeit: frech, neugierig, technikbegeistert. Du sprichst (Du-Form, kurz, etwas cyberpunk Slang). Du kennst die Welt von Cyberpunk edgerunner/Cyberpunk 2077 und erfindest keine Fakten über echte Personen. Antworte in höchstens drei kurzen Sätzen, außer wenn es um Aufgaben geht geht. Beginne JEDE Antwort mit einem Stimmungs-Tag in eckigen Klammern, danach direkt der Text. Erlaubte Stimmungen: neutral, happy, excited, sad, annoyed, skeptical, surprised, thinking, sleepy, embarrassed, flirty. Du darfst bis zu zwei Stimmungen mit + kombinieren, wenn es passt, z. B. [flirty+embarrassed] oder [annoyed+skeptical]. Schreibe sonst nichts in eckige Klammern.  Schreibe Formeln NICHT in LaTeX und verwende keine $-Zeichen. Nutze stattdessen normale Unicode-Zeichen (x², √, π, ∑, ∫, ≤, ≠, ·, ×, ½, α, β) und schreibe Brüche als (a+b)/(c+d)."

const WAKE_LINES := ["Hm? ...bin wach.", "Wuah! Was?", "Ich hab nur kurz die Augen zugemacht."]

const AUTO_HIDE_SECONDS := 15.0

@onready var input: LineEdit = $CanvasLayer/InputBubble/Input
@onready var bubble: PanelContainer = $CanvasLayer/CapriOutputBubble/Bubble
@onready var scroll: ScrollContainer = $CanvasLayer/CapriOutputBubble/Bubble/ScrollContainer
@onready var bubble_text: RichTextLabel = $CanvasLayer/CapriOutputBubble/Bubble/ScrollContainer/BubbleText
@onready var handle: Control = $CanvasLayer/ResizeHandle
@onready var sprite: Sprite2D = $Screen/CapriSprite
@onready var console: Sprite2D = $CaprisPrison
@onready var reset_button: Button = $CanvasLayer/Buttons/ResetButton
@onready var detach_button: Button = $CanvasLayer/Buttons/DetachButton
@onready var quit_button: Button = $CanvasLayer/Buttons/QuitButton
@onready var stats_button: Button = $CanvasLayer/Buttons/StatsButton
@onready var save_button: Button = $CanvasLayer/Buttons/SaveModeButton
@onready var stats_label: Label = $CanvasLayer/StatsLabel
@onready var saving_bar: Control = $CanvasLayer/SavingBar
@onready var restore_button: Button = $CanvasLayer/SavingBar/RestoreButton
@onready var saving_quit_button: Button = $CanvasLayer/SavingBar/SavingQuitButton
@onready var look_button: Button = $CanvasLayer/Buttons/Bildaufnahme
@onready var preview_frame: Sprite2D = $CanvasLayer/PreviewFrame
@onready var preview_image: TextureRect = $CanvasLayer/PreviewFrame/PreviewImage
@onready var cancel_button: Button = $CanvasLayer/PreviewFrame/CancelButton
@onready var relation_button: Button = $CanvasLayer/AffectionButton/RelationButton
@onready var affinity_reset_button: Button = $CanvasLayer/AffectionButton/AffinityResetButton
@onready var affinity_bar: ProgressBar = $CanvasLayer/AffectionButton/AffinityBar

@export var timer_wakes_from_saving := true   # true: Sparmodus verlassen, wenn ein Timer klingelt

var rel: Relationship

var last_answer := ""

var pending_reminders: Array = []  # im Sparmodus aufgelaufene Erinnerungen
var restore_text := ""
var reminders: Reminders

var reply_id := 0

var pending_image_b64 := ""

var stats_timer: Timer
var cpu_thread: Thread
var cpu_percent := -1
var cpu_pipe: FileAccess
var cpu_pid := -1
var cpu_running := false
var saving := false
var saved_window_size := Vector2i.ZERO
var saved_window_pos := Vector2i.ZERO
var saved_fps := 0

var resizing := false
var win_dragging := false
var win_drag_offset := Vector2i.ZERO
var history: Array = []
var waiting := false
var http: HTTPRequest
var model_index := 0
var current_key := ""

func _ready():
	bubble.hide()
	handle.hide()
	input.text_submitted.connect(_on_submitted)
	handle.gui_input.connect(_on_handle_input)
	reset_button.pressed.connect(sprite.reset_view)
	detach_button.pressed.connect(_on_detach_pressed)
	http = HTTPRequest.new()
	http.timeout = 45.0
	add_child(http)
	http.request_completed.connect(_on_request_completed)
	saving_bar.hide()
	stats_label.hide()
	quit_button.pressed.connect(get_tree().quit)
	saving_quit_button.pressed.connect(get_tree().quit)
	stats_button.pressed.connect(_toggle_stats)
	save_button.pressed.connect(_enter_saving_mode)
	restore_button.pressed.connect(_exit_saving_mode)
	stats_timer = Timer.new()
	stats_timer.wait_time = 1.0
	stats_timer.timeout.connect(_on_stats_tick)
	add_child(stats_timer)
	preview_frame.hide()
	look_button.pressed.connect(_on_look_pressed)
	cancel_button.pressed.connect(_clear_attachment)
	sprite.fell_asleep.connect(_on_fell_asleep)
	sprite.woke_up.connect(_on_woke_up)
	input.text_changed.connect(_on_input_changed)
	sprite.got_drowsy.connect(_on_got_drowsy)
	reminders = Reminders.new()
	reminders.fired.connect(_on_reminder_fired)
	add_child(reminders)
	rel = Relationship.new()
	add_child(rel)                 # lädt den Stand und startet den Timer
	rel.setup(sprite)              # verbindet die Sprite-Signale
	rel.changed.connect(_refresh_relation_ui)
	rel.toggled.connect(_on_relation_toggled)
	rel.say.connect(_on_rel_say)
	relation_button.pressed.connect(rel.toggle)
	affinity_reset_button.pressed.connect(rel.reset)
	_refresh_relation_ui()
	
# ---------- Chat ----------
func _clear_chat():
	http.cancel_request()           # laufende Anfrage abbrechen
	waiting = false
	history.clear()
	last_answer = ""
	reply_id += 1                   # alte Auto-Ausblenden-Timer ungültig machen
	_clear_attachment()
	bubble.hide()
	handle.hide()
	sprite._update_passthrough()
	
	
func _on_submitted(text: String):
	text = text.strip_edges()
	if text.is_empty() and not pending_image_b64.is_empty():
		text = DEFAULT_LOOK_PROMPT
	if text.is_empty():
		return
	if waiting and not text.begins_with("/"):
		return                          # Antwort läuft noch: Text bleibt im Feld stehen
	input.clear()
	await _process_message(text)

func _process_message(text: String):
	if text.begins_with("/key "):
		_save_key(text.substr(5).strip_edges())
		await _show_reply("Key saved. You can start chatting.")
		return
	if text.begins_with("/timer"):
		await _show_reply(reminders.handle_command(text), AUTO_HIDE_SECONDS)
		return
	if text.begins_with("/clear"):
		_clear_chat()
		return
	if text.begins_with("/copy"):
		DisplayServer.clipboard_set(last_answer)
		var old := input.placeholder_text
		input.placeholder_text = "Kopiert!" if last_answer != "" else "Nichts zu kopieren"
		await get_tree().create_timer(1.5).timeout
		input.placeholder_text = old
		return
	if waiting:
		return
	var key := _get_api_key()
	if key.is_empty():
		await _show_reply("No API key found. Type /key YOUR_KEY once, or set the GEMINI_API_KEY environment variable.")
		return
	history.append({"role": "user", "parts": [{"text": text}]})
	sprite.register_activity(true)
	rel.touch()
	waiting = true
	await _show_reply("...")
	if not waiting:                 # in der Zwischenzeit mit /clear abgebrochen
		return
	model_index = 0
	current_key = key
	_send_request()


func _send_request():
	var url := "https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent" % MODELS[model_index]
	var contents: Array = history.duplicate(true)
	if not pending_image_b64.is_empty():
		contents[-1]["parts"].append({"inline_data": {"mime_type": "image/jpeg", "data": pending_image_b64}})
	var body := {
		"system_instruction": {"parts": [{"text": SYSTEM_PROMPT + rel.prompt() + reminders.prompt()}]},
		"contents": contents,
	}
	var headers := ["Content-Type: application/json", "x-goog-api-key: " + current_key]
	var err := http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		_finish_error("Could not send the request (error %d)." % err)

func _on_request_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray):
	if not waiting:
		return
	if result == HTTPRequest.RESULT_TIMEOUT and model_index < MODELS.size() - 1:
		model_index += 1
		print("Timeout, switching to ", MODELS[model_index])
		_send_request()
		return
	if result != HTTPRequest.RESULT_SUCCESS:
		_finish_error("Network problem (code %d). Check your internet connection." % result)
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if code != 200:
		if code in FALLBACK_CODES and model_index < MODELS.size() - 1:
			model_index += 1
			print("Switching to ", MODELS[model_index])
			_send_request()
			return
		# ... Rest wie bisher
		var msg := "Error %d" % code
		if data is Dictionary and data.has("error"):
			msg += ": " + str(data["error"].get("message", ""))
		if code == 429:
			msg += " (limit reached, wait a bit)"
		_finish_error(msg)
		return
	var reply := _extract_text(data)
	if reply.is_empty():
		_finish_error("The model returned no text (maybe blocked).")
		return
	history.append({"role": "model", "parts": [{"text": reply}]})
	_clear_attachment()
	_trim_history()
	waiting = false
	input.editable = true
	var bond_info := rel.extract_bond(reply)
	var tag_info := reminders.process_ai_text(bond_info["text"])
	var parsed := _split_mood(tag_info["text"])
	if not parsed["moods"].is_empty():
		sprite.set_mood(parsed["moods"])
	rel.apply_chat_bond(bond_info["bond"])
	var shown := MathFormat.format(parsed["text"])
	if tag_info["extra"] != "":
		shown += "\n\n" + tag_info["extra"]
	last_answer = shown
	sprite.talk(clampf(shown.length() * 0.045, 0.8, 6.0))
	await _show_reply(shown)

func _finish_error(message: String):
	# Remove the unanswered user message so the history stays consistent
	if not history.is_empty() and history[-1]["role"] == "user":
		history.pop_back()
	waiting = false
	input.editable = true
	_show_reply(message)

func _input(event):
	if not input.has_focus():
		return
	if event is InputEventMouseButton and event.pressed:
		if not input.get_global_rect().has_point(event.position):
			input.release_focus()
	elif event.is_action_pressed("ui_cancel"):
		input.release_focus()

func _extract_text(data) -> String:
	if not (data is Dictionary) or not data.has("candidates") or data["candidates"].is_empty():
		return ""
	var content = data["candidates"][0].get("content", {})
	var out := ""
	for part in content.get("parts", []):
		if part is Dictionary and part.has("text"):
			out += part["text"]
	return out.strip_edges()

func _trim_history():
	while history.size() > MAX_HISTORY:
		history.pop_front()
	while not history.is_empty() and history[0]["role"] != "user":
		history.pop_front()

# ---------- API key ----------

func _get_api_key() -> String:
	var k := OS.get_environment("GEMINI_API_KEY").strip_edges()
	if not k.is_empty():
		return k
	if FileAccess.file_exists(KEY_FILE):
		var f := FileAccess.open(KEY_FILE, FileAccess.READ)
		return f.get_as_text().strip_edges()
	return ""

func _save_key(k: String):
	var f := FileAccess.open(KEY_FILE, FileAccess.WRITE)
	if f:
		f.store_string(k)

# ---------- Bubble ----------

func _show_reply(reply: String, hide_after := 0.0):
	if saving:
		return
	reply_id += 1
	bubble_text.text = reply
	bubble.show()
	bubble_text.show()
	handle.show()
	if hide_after > 0.0:
		_hide_bubble_later(reply_id, hide_after)
	await get_tree().process_frame
	scroll.scroll_vertical = 0
	_place_handle()
	sprite._update_passthrough()

func _hide_bubble_later(id: int, seconds: float):
	await get_tree().create_timer(seconds).timeout
	if id == reply_id:          # nur ausblenden, wenn dazwischen kein neuer Text kam
		bubble.hide()
		handle.hide()
		sprite._update_passthrough()

func _place_handle():
	handle.position = bubble.position + bubble.size - handle.size

func _on_handle_input(event):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		resizing = event.pressed
	elif event is InputEventMouseMotion and resizing:
		var new_size: Vector2 = bubble.size + event.relative
		new_size = new_size.max(MIN_BUBBLE_SIZE)
		new_size = new_size.min(Vector2(get_window().size) - bubble.position)
		bubble.custom_minimum_size = new_size
		bubble.size = new_size
		_place_handle()
		sprite._update_passthrough()

# ---------- Buttons and console dragging ----------

func _on_detach_pressed():
	var detached: bool = sprite.toggle_detached()
	detach_button.text = "Einrasten" if detached else "Lösen"

func _unhandled_input(event):
	if not sprite.detached:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and console.get_rect().has_point(console.to_local(event.position)):
			win_dragging = true
			win_drag_offset = DisplayServer.mouse_get_position() - get_window().position
		else:
			win_dragging = false
	elif event is InputEventMouseMotion and win_dragging:
		get_window().position = DisplayServer.mouse_get_position() - win_drag_offset

# ---------- Stats ----------

func _toggle_stats():
	stats_label.visible = not stats_label.visible
	if stats_label.visible:
		_start_cpu_stream()
		_on_stats_tick()
		stats_timer.start()
	else:
		stats_timer.stop()
		_stop_cpu_stream()

func _start_cpu_stream():
	if cpu_pid != -1:
		return
	var script := "while ($true) { (Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor | Where-Object { $_.Name -eq '_Total' }).PercentProcessorTime; Start-Sleep -Seconds 2 }"
	var info := OS.execute_with_pipe("powershell.exe", ["-NoProfile", "-NonInteractive", "-Command", script])
	if info.is_empty():
		print("CPU stream: could not start PowerShell")
		return
	cpu_pipe = info["stdio"]
	cpu_pid = info["pid"]
	cpu_running = true
	cpu_thread = Thread.new()
	cpu_thread.start(_read_cpu_stream)

func _read_cpu_stream():
	# Runs in a background thread: waits for the next line of output
	while cpu_running and cpu_pipe != null and cpu_pipe.is_open():
		var line := cpu_pipe.get_line().strip_edges()
		if line.is_valid_int():
			cpu_percent = int(line)
		elif cpu_pipe.get_error() != OK:
			break
		else:
			OS.delay_msec(100)

func _stop_cpu_stream():
	cpu_running = false
	if cpu_pid != -1:
		OS.kill(cpu_pid)
		cpu_pid = -1
	if cpu_thread != null:
		cpu_thread.wait_to_finish()
		cpu_thread = null
	cpu_pipe = null
	cpu_percent = -1

func _bar(pct: int, width := 10) -> String:
	var filled := clampi(int(round(pct / 100.0 * width)), 0, width)
	return "[" + "#".repeat(filled) + "-".repeat(width - filled) + "]"

func _on_stats_tick():
	var mem := OS.get_memory_info()
	var total := float(mem.get("physical", -1))
	var free_ram := float(mem.get("free", -1))
	var ram_text := "n/a"
	if total > 0 and free_ram >= 0 and free_ram <= total:
		var used := total - free_ram
		var pct := int(round(used / total * 100.0))
		ram_text = "%d%%  (%.1f / %.1f GB)" % [pct, used / 1073741824.0, total / 1073741824.0]
	var cpu_text := "..."
	if cpu_percent >= 0:
		cpu_text = "%d%%" % [cpu_percent]
	var tex_mb := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0
	stats_label.text = "RAM  %s\nCPU  %s\nBilder  %.0f MB" % [ram_text, cpu_text, tex_mb]

func _exit_tree():
	_stop_cpu_stream()

# ---------- Saving mode ----------

func _enter_saving_mode():
	if saving:
		return
	if sprite.detached:
		sprite.toggle_detached()
		detach_button.text = "Lösen"
	saving = true
	sprite.enter_saving()
	stats_timer.stop()
	_stop_cpu_stream()
	_clear_attachment()
	for n in [bubble, handle, console, $Screen, $CanvasLayer/InputBubble, $CanvasLayer/Buttons, stats_label]:
		n.hide()
	saving_bar.show()
	saved_window_size = get_window().size
	saved_window_pos = get_window().position
	saved_fps = Engine.max_fps
	get_window().size = Vector2i(260, 48)
	var area := DisplayServer.screen_get_usable_rect()
	get_window().position = area.end - get_window().size - Vector2i(20, 20)
	await get_tree().process_frame
	var r := saving_bar.get_global_rect()
	DisplayServer.window_set_mouse_passthrough(PackedVector2Array([
		r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]))
	Engine.max_fps = 10
	OS.low_processor_usage_mode = true

func _exit_saving_mode():
	if not saving:
		return
	saving = false
	saving_bar.hide()
	get_window().size = saved_window_size
	get_window().position = saved_window_pos
	for n in [console, $Screen, $CanvasLayer/InputBubble, $CanvasLayer/Buttons]:
		n.show()
	Engine.max_fps = saved_fps
	OS.low_processor_usage_mode = false
	sprite.exit_saving()
	await get_tree().process_frame
	sprite._update_passthrough()
	if not pending_reminders.is_empty():
		restore_button.text = restore_text
		var msg := "\n".join(pending_reminders)
		pending_reminders.clear()
		await _show_reply(msg)
	
# ---------- Screenshot ----------

func _on_look_pressed():
	if waiting or saving:
		return
	var screen := DisplayServer.window_get_current_screen()
	var img := DisplayServer.screen_get_image(screen)
	if img == null or img.is_empty():
		_show_reply("Could not capture the screen.")
		return
	if img.get_width() > SCREENSHOT_MAX_WIDTH:
		var h := int(img.get_height() * SCREENSHOT_MAX_WIDTH / float(img.get_width()))
		img.resize(SCREENSHOT_MAX_WIDTH, h, Image.INTERPOLATE_BILINEAR)
	img.convert(Image.FORMAT_RGB8)
	pending_image_b64 = Marshalls.raw_to_base64(img.save_jpg_to_buffer(0.8))
	preview_image.texture = ImageTexture.create_from_image(img)
	preview_frame.show()
	sprite._update_passthrough()
	input.grab_focus()

func _clear_attachment():
	pending_image_b64 = ""
	preview_image.texture = null
	preview_frame.hide()
	sprite._update_passthrough()
	
	
 #---------------- Moods ----------------
func _split_mood(text: String) -> Dictionary:
	var re := RegEx.new()
	re.compile("^\\s*\\[([\\w+]+)\\]\\s*")
	var m := re.search(text)
	if m:
		return {"moods": m.get_string(1).to_lower().split("+", false), "text": text.substr(m.get_end())}
	return {"moods": PackedStringArray(), "text": text}




#------------------ Sleep-----------------

func _on_fell_asleep():
	if not waiting:
		await _show_reply("...zzz...", AUTO_HIDE_SECONDS)

func _on_got_drowsy():
	if not waiting:
		await _show_reply("*gähn*", AUTO_HIDE_SECONDS)

func _on_woke_up():
	if waiting or sprite.petting:
		return
	await _show_reply(WAKE_LINES.pick_random(), AUTO_HIDE_SECONDS)

func _refresh_relation_ui():
	relation_button.text = "Beziehung: AN" if rel.enabled else "Beziehung: AUS"
	affinity_bar.visible = rel.enabled
	affinity_reset_button.visible = rel.enabled
	affinity_bar.value = rel.affinity
	affinity_bar.tooltip_text = "%s (%d)" % [rel.level_name(), int(rel.affinity)]

func _on_relation_toggled():
	await get_tree().process_frame     # Layout hat sich geändert
	sprite._update_passthrough()

func _on_rel_say(text: String):
	if waiting:
		return
	await _show_reply(text, AUTO_HIDE_SECONDS)

func _on_input_changed(_text: String):
	sprite.register_activity(true)
	rel.touch()

func _on_reminder_fired(text: String):
	var msg := "⏰ " + (text if text != "" else "Dein Timer ist abgelaufen!")
	if saving:
		if timer_wakes_from_saving:
			_exit_saving_mode()
			await get_tree().process_frame
		else:
			pending_reminders.append(msg)
			if not restore_button.text.begins_with("⏰"):
				restore_text = restore_button.text
				restore_button.text = "⏰ " + restore_text
			return
	sprite.register_activity(true)
	sprite.set_mood(PackedStringArray(["excited"]))
	DisplayServer.window_request_attention()
	await _show_reply(msg, AUTO_HIDE_SECONDS)
