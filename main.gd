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
const SUP := {"0":"⁰","1":"¹","2":"²","3":"³","4":"⁴","5":"⁵","6":"⁶","7":"⁷","8":"⁸","9":"⁹",
	"+":"⁺","-":"⁻","=":"⁼","(":"⁽",")":"⁾","n":"ⁿ","i":"ⁱ","x":"ˣ"}
const SUB := {"0":"₀","1":"₁","2":"₂","3":"₃","4":"₄","5":"₅","6":"₆","7":"₇","8":"₈","9":"₉",
	"+":"₊","-":"₋","=":"₌","(":"₍",")":"₎","a":"ₐ","e":"ₑ","o":"ₒ","x":"ₓ","i":"ᵢ","j":"ⱼ","n":"ₙ","m":"ₘ","k":"ₖ"}
const TEX_SYMBOLS := {
	"alpha":"α","beta":"β","gamma":"γ","delta":"δ","epsilon":"ε","theta":"θ","lambda":"λ","mu":"μ",
	"pi":"π","rho":"ρ","sigma":"σ","tau":"τ","phi":"φ","omega":"ω",
	"Delta":"Δ","Sigma":"Σ","Omega":"Ω","Pi":"Π","Gamma":"Γ","Phi":"Φ",
	"cdot":"·","times":"×","div":"÷","pm":"±","leq":"≤","le":"≤","geq":"≥","ge":"≥","neq":"≠","ne":"≠",
	"approx":"≈","infty":"∞","sum":"∑","int":"∫","partial":"∂","nabla":"∇","to":"→","rightarrow":"→",
	"Rightarrow":"⇒","in":"∈","dots":"…","ldots":"…","cdots":"⋯",
	"left":"","right":"","text":"","mathrm":"","mathbf":"","operatorname":"","quad":" ","qquad":"  ",
}
const TEX_FRACTIONS := {"1/2":"½","1/3":"⅓","2/3":"⅔","1/4":"¼","3/4":"¾"}
const AFFINITY_FILE := "user://affinity.cfg"
const PET_LINES_LOW := ["Hey! Pfoten weg!", "Was soll das werden?", "...lass das."]
const PET_LINES_MID := ["Na gut... das geht klar.", "Hm. Nicht schlecht.", "Du bist heute anhänglich, was?"]
const PET_LINES_HIGH := ["Mehr davon...", "Das darfst du öfter machen.", "...nicht aufhören."]
const WAKE_LINES := ["Hm? ...bin wach.", "Wuah! Was?", "Ich hab nur kurz die Augen zugemacht."]

const AFFINITY_TICK := 30.0                # Sekunden zwischen Speichern/Verlust-Prüfung
const IDLE_BEFORE_LOSS_MIN := 10.0         # so lange ohne Chat/Streicheln, bevor sie Zuneigung verliert
const AFFINITY_LOSS_PER_MIN := 0.1         # danach: Verlust pro Minute
const AWAY_GRACE_HOURS := 12.0             # so lange darfst du weg sein
const AWAY_LOSS_PER_HOUR := 0.5
const AWAY_LOSS_MAX := 25.0
const POKE_WINDOW_MS := 4000
const POKE_LIMIT := 6
const AUTO_HIDE_SECONDS := 15.0

const AFFINITY_PER_PET_SECOND := 0.6
const START_MIN := 30.0
const START_MAX := 50.0
const NEGLECT_FLOOR := 25.0           # unter diesen Wert sinkt sie nur durch dein Verhalten

const PET_FATIGUE_OK := 5.0          # so viele Streichel-Sekunden gibt es Zuneigung
const PET_FATIGUE_MAX := 8.0         # danach: Verlust und Pause
const PET_FATIGUE_RECOVER := 0.15     # Abbau pro Sekunde
const PET_OVERLOAD_LOSS := 10.0
const PET_COOLDOWN_SECONDS := 120.0
const CHAT_BUDGET_MAX := 25.0          # mehr als das gibt es durch Chat nicht in kurzer Zeit
const CHAT_BUDGET_REGEN := 0.07       # pro Sekunde (= 6 pro 5 Minuten)

const BOND_MIN := -10
const BOND_MAX := 10

const LEVEL_NAMES := ["Abweisend", "Distanziert", "Neutral", "Vertraut", "Nah"]
const LEVEL_LIMITS := [15.0, 35.0, 55.0, 80.0]
const LEVEL_PROMPTS := [
	"Du bist gerade genervt vom Nutzer: kühl, knapp, kaum Zuneigung.",
	"Ihr kennt euch kaum: höflich-frech und etwas reserviert, noch kein Flirten.",
	"Ihr kennt euch ein bisschen: freundlich, neugierig, neckisch.",
	"Ihr seid vertraut: warm und herzlich, ab und zu darfst du flirty sein.",
	"Ihr steht euch sehr nah: zeig offen Zuneigung, du darfst verlegen und flirty sein.",
]
const PET_FACTORS := [0.2, 0.4, 0.7, 1.0, 1.0]
const PET_MOODS := [["annoyed", "surprised"], ["surprised"], ["surprised", "happy"],
	["happy", "embarrassed"], ["flirty", "embarrassed"]]
const PET_LINES := [PET_LINES_LOW, PET_LINES_LOW, PET_LINES_MID, PET_LINES_HIGH, PET_LINES_HIGH]
const PET_ENOUGH_LINES := ["Okay, das reicht jetzt.", "Hey, nicht übertreiben.", "Mach mal Pause."]
const PET_OVERLOAD_LINES := ["Stopp! Das war zu viel.", "Jetzt reicht's wirklich!", "Hände weg, ich brauch Luft."]

const TIMER_FILE := "user://timers.cfg"

@onready var input: LineEdit = $CanvasLayer/InputBubble/Input
@onready var bubble: PanelContainer = $CanvasLayer/CapriOutputBubble/Bubble
@onready var scroll: ScrollContainer = $CanvasLayer/CapriOutputBubble/Bubble/ScrollContainer
@onready var bubble_text: Label = $CanvasLayer/CapriOutputBubble/Bubble/ScrollContainer/BubbleText
@onready var handle: Control = $CanvasLayer/ResizeHandle
@onready var sprite: Sprite2D = $Screen/CapriNeutral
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

var reminders: Array = []          # [{"end": Unix-Sekunden, "text": "..."}]
var pending_reminders: Array = []  # im Sparmodus aufgelaufene Erinnerungen
var reminder_timer: Timer
var restore_text := ""

var pet_fatigue := 0.0
var pet_fatigue_stamp := 0
var pet_warned := false
var chat_budget := CHAT_BUDGET_MAX
var chat_budget_stamp := 0

var last_bond_activity := 0
var poke_times: Array = []
var last_annoy_line := -100000
var reply_id := 0

var affinity := 70.0
var relationship_on := true
var affinity_dirty := false
var last_pet_line := -100000
var affinity_save_timer: Timer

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
	relation_button.pressed.connect(_toggle_relationship)
	affinity_reset_button.pressed.connect(_reset_affinity)
	last_bond_activity = Time.get_ticks_msec()
	_load_affinity()
	_update_relation_ui()
	sprite.petting_started.connect(_on_pet_started)
	sprite.pet_tick.connect(_on_pet_tick)
	sprite.fell_asleep.connect(_on_fell_asleep)
	sprite.woke_up.connect(_on_woke_up)
	sprite.poked.connect(_on_poked)
	input.text_changed.connect(_on_input_changed)
	affinity_save_timer = Timer.new()
	affinity_save_timer.wait_time = AFFINITY_TICK
	affinity_save_timer.autostart = true
	affinity_save_timer.timeout.connect(_affinity_tick)
	add_child(affinity_save_timer)
	pet_fatigue_stamp = Time.get_ticks_msec()
	chat_budget_stamp = Time.get_ticks_msec()
	sprite.got_drowsy.connect(_on_got_drowsy)
	reminder_timer = Timer.new()
	reminder_timer.wait_time = 1.0
	reminder_timer.timeout.connect(_check_reminders)
	add_child(reminder_timer)
	_load_timers()
# ---------- Chat ----------

func _on_submitted(text: String):
	text = text.strip_edges()
	if text.is_empty() and not pending_image_b64.is_empty():
		text = DEFAULT_LOOK_PROMPT
	if text.is_empty() or waiting:
		return
	input.clear()
	if text.begins_with("/key "):
		_save_key(text.substr(5).strip_edges())
		await _show_reply("Key saved. You can start chatting.")
		return
	var key := _get_api_key()
	if key.is_empty():
		await _show_reply("No API key found. Type /key YOUR_KEY once, or set the GEMINI_API_KEY environment variable.")
		return
	if text.begins_with("/timer"):
		await _handle_timer_command(text)
		return
	if text.begins_with("/clear"):
		bubble.hide()
		handle.hide()
		sprite._update_passthrough()
		return
	history.append({"role": "user", "parts": [{"text": text}]})
	sprite.register_activity(true)
	last_bond_activity = Time.get_ticks_msec()
	waiting = true
	input.editable = false
	await _show_reply("...")
	model_index = 0
	current_key = key
	_send_request()

func _send_request():
	var url := "https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent" % MODELS[model_index]
	var contents: Array = history.duplicate(true)
	if not pending_image_b64.is_empty():
		contents[-1]["parts"].append({"inline_data": {"mime_type": "image/jpeg", "data": pending_image_b64}})
	var body := {
		"system_instruction": {"parts": [{"text": SYSTEM_PROMPT + _relationship_prompt() + _timer_prompt()}]},
		"contents": contents,
	}
	var headers := ["Content-Type: application/json", "x-goog-api-key: " + current_key]
	var err := http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		_finish_error("Could not send the request (error %d)." % err)

func _on_request_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray):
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
	input.grab_focus()
	var bond_info := _extract_bond(reply)
	var timer_info := _extract_timer(bond_info["text"])
	var cmd_info := _extract_timer_commands(timer_info["text"])
	var parsed := _split_mood(cmd_info["text"])
	if not parsed["moods"].is_empty():
		sprite.set_mood(parsed["moods"])
	_apply_chat_bond(bond_info["bond"])
	if timer_info["minutes"] > 0.0:
		_add_reminder(timer_info["minutes"] * 60.0, timer_info["label"])
	var shown := _format_math(parsed["text"])
	if cmd_info["extra"] != "":
		shown += "\n\n" + cmd_info["extra"]
	sprite.talk(clampf(shown.length() * 0.045, 0.8, 6.0))
	await _show_reply(shown)

func _finish_error(message: String):
	# Remove the unanswered user message so the history stays consistent
	if not history.is_empty() and history[-1]["role"] == "user":
		history.pop_back()
	waiting = false
	input.editable = true
	input.grab_focus()
	_show_reply(message)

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
	if affinity_dirty:
		_save_affinity()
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

# Findet $...$, $$...$$, \( ... \) und \[ ... \] und wandelt nur deren Inhalt um
func _format_math(text: String) -> String:
	var re := RegEx.create_from_string("(?s)\\$\\$(.+?)\\$\\$|\\$(.+?)\\$|\\\\\\((.+?)\\\\\\)|\\\\\\[(.+?)\\\\\\]")
	var out := ""
	var last := 0
	for m in re.search_all(text):
		out += text.substr(last, m.get_start() - last)
		var inner := ""
		for i in range(1, 5):
			if m.get_string(i) != "":
				inner = m.get_string(i)
				break
		out += _tex_to_unicode(inner.strip_edges())
		last = m.get_end()
	out += text.substr(last)
	return out

func _tex_to_unicode(s: String) -> String:
	s = s.replace("\\,", " ").replace("\\;", " ").replace("\\!", "")
	s = _tex_frac(s)
	s = _tex_sqrt(s)
	# Befehle wie \alpha oder \cdot ersetzen, unbekannte (\sin) behalten ihren Namen
	var cmd := RegEx.create_from_string("\\\\([a-zA-Z]+)")
	var out := ""
	var last := 0
	for m in cmd.search_all(s):
		out += s.substr(last, m.get_start() - last)
		var cmd_name := m.get_string(1)
		out += TEX_SYMBOLS.get(cmd_name, cmd_name)
		last = m.get_end()
	out += s.substr(last)
	s = _tex_script(out, "^", SUP)
	s = _tex_script(s, "_", SUB)
	return s.replace("{", "").replace("}", "")

# Liest {...} ab Position i (i zeigt auf "{"). Ergebnis: [Inhalt, Position nach "}"]
func _tex_group(s: String, i: int) -> Array:
	var depth := 0
	var start := i + 1
	while i < s.length():
		var c := s[i]
		if c == "{":
			depth += 1
		elif c == "}":
			depth -= 1
			if depth == 0:
				return [s.substr(start, i - start), i + 1]
		i += 1
	return [s.substr(start), s.length()]

func _is_simple(t: String) -> bool:
	return RegEx.create_from_string("^[\\w.,]+$").search(t) != null

func _tex_frac(s: String) -> String:
	var p := s.find("\\frac")
	while p != -1:
		var i := p + 5
		if i >= s.length() or s[i] != "{":
			s = s.substr(0, p) + s.substr(p + 5)
		else:
			var a := _tex_group(s, i)
			var j: int = a[1]
			if j >= s.length() or s[j] != "{":
				s = s.substr(0, p) + s.substr(j)
			else:
				var b := _tex_group(s, j)
				var num := _tex_to_unicode(a[0])
				var den := _tex_to_unicode(b[0])
				var key := num + "/" + den
				var rep: String
				if TEX_FRACTIONS.has(key):
					rep = TEX_FRACTIONS[key]
				else:
					rep = (num if _is_simple(num) else "(" + num + ")") + "/" \
						+ (den if _is_simple(den) else "(" + den + ")")
				s = s.substr(0, p) + rep + s.substr(b[1])
		p = s.find("\\frac")
	return s

func _tex_sqrt(s: String) -> String:
	var p := s.find("\\sqrt")
	while p != -1:
		var i := p + 5
		if i < s.length() and s[i] == "{":
			var g := _tex_group(s, i)
			var inner := _tex_to_unicode(g[0])
			s = s.substr(0, p) + "√" + (inner if _is_simple(inner) else "(" + inner + ")") + s.substr(g[1])
		else:
			s = s.substr(0, p) + "√" + s.substr(i)
		p = s.find("\\sqrt")
	return s

# Hoch-/Tiefgestellt: ^2 -> ², _{ij} -> ᵢⱼ. Geht es nicht, bleibt ^(…) bzw. _(…)
func _tex_script(s: String, marker: String, table: Dictionary) -> String:
	var p := s.find(marker)
	while p != -1:
		var i := p + 1
		var t := ""
		var stop := i
		if i < s.length() and s[i] == "{":
			var g := _tex_group(s, i)
			t = g[0]
			stop = g[1]
		elif i < s.length():
			t = s[i]
			stop = i + 1
		var mapped := ""
		var ok := true
		for ch in t:
			if table.has(ch):
				mapped += table[ch]
			else:
				ok = false
				break
		var rep: String
		if ok:
			rep = mapped
		elif t.length() <= 1:
			rep = marker + t
		else:
			rep = marker + "(" + t + ")"
		s = s.substr(0, p) + rep + s.substr(stop)
		p = s.find(marker, p + maxi(rep.length(), 1))
	return s

# ---------- Beziehung ----------


func _update_relation_ui():
	relation_button.text = "Beziehung: AN" if relationship_on else "Beziehung: AUS"
	affinity_bar.visible = relationship_on
	affinity_reset_button.visible = relationship_on
	affinity_bar.value = affinity
	affinity_bar.tooltip_text = "%s (%d)" % [_level_name(), int(affinity)]
	await get_tree().process_frame
	sprite._update_passthrough()

func _add_affinity(amount: float):
	if not relationship_on:
		return
	affinity = clampf(affinity + amount, 0.0, 100.0)
	affinity_dirty = true
	affinity_bar.value = affinity
	affinity_bar.tooltip_text = "%s (%d)" % [_level_name(), int(affinity)]

func _level_index() -> int:
	for i in LEVEL_LIMITS.size():
		if affinity < LEVEL_LIMITS[i]:
			return i
	return LEVEL_LIMITS.size()

func _level_name() -> String:
	return LEVEL_NAMES[_level_index()]

func _relationship_prompt() -> String:
	if not relationship_on:
		return ""
	return (" Beziehung zum Nutzer (%d von 100): %s Erwähne die Zahl nicht."
		% [int(affinity), LEVEL_PROMPTS[_level_index()]]) \
		+ _bond_scale_text() \
		+ " Beispiel: [happy] {bond:+1} Das freut mich!"

func _bond_scale_text() -> String:
	var pos_a := maxi(1, roundi(BOND_MAX * 0.3))            # Obergrenze "freundlich"
	var pos_b := maxi(pos_a + 1, roundi(BOND_MAX * 0.7))    # Obergrenze "besonders nett"
	var neg_a := maxi(1, roundi(-BOND_MIN * 0.4))           # Obergrenze "unhöflich"
	return (" Schreibe nach dem Stimmungs-Tag zusätzlich {bond:N} mit N von %d bis +%d und bewerte damit die letzte Nachricht des Nutzers:"
		+ " +1 bis +%d bei freundlichen, interessanten oder lustigen Nachrichten,"
		+ " +%d bis +%d bei besonders netten, persönlichen oder aufmerksamen,"
		+ " +%d bis +%d nur bei außergewöhnlich herzlichen oder bedeutsamen Momenten;"
		+ " -1 bis -%d bei unhöflichen Nachrichten, -%d bis %d bei Beleidigungen oder deutlicher Respektlosigkeit;"
		+ " 0 bei Neutralem.") % [BOND_MIN, BOND_MAX, pos_a, pos_a + 1, pos_b, pos_b + 1, BOND_MAX, neg_a, neg_a + 1, BOND_MIN]

func _reset_affinity():
	affinity = randf_range(START_MIN, START_MAX)
	poke_times.clear()
	pet_fatigue = 0.0
	_save_affinity()
	_update_relation_ui()
	sprite.set_mood(PackedStringArray(["surprised"]))
	await _show_reply("...wer bist du nochmal?", AUTO_HIDE_SECONDS)

func _load_affinity():
	affinity = randf_range(START_MIN, START_MAX)
	var cfg := ConfigFile.new()
	if cfg.load(AFFINITY_FILE) == OK:
		affinity = float(cfg.get_value("relationship", "affinity", affinity))
		relationship_on = bool(cfg.get_value("relationship", "enabled", true))
		var last_seen := float(cfg.get_value("relationship", "last_seen", 0.0))
		if relationship_on and last_seen > 0.0:
			var hours_away := (Time.get_unix_time_from_system() - last_seen) / 3600.0
			if hours_away > AWAY_GRACE_HOURS:
				var loss := minf((hours_away - AWAY_GRACE_HOURS) * AWAY_LOSS_PER_HOUR, AWAY_LOSS_MAX)
				affinity = maxf(minf(affinity, NEGLECT_FLOOR), affinity - loss)
	sprite.set_relationship(relationship_on)

func _affinity_tick():
	var idle_min := (Time.get_ticks_msec() - last_bond_activity) / 60000.0
	if relationship_on and idle_min > IDLE_BEFORE_LOSS_MIN and affinity > NEGLECT_FLOOR:
		_add_affinity(-AFFINITY_LOSS_PER_MIN * AFFINITY_TICK / 60.0)
	_save_affinity()

# Müdigkeit baut sich mit der Zeit ab (wird bei jedem Zugriff nachgerechnet)
func _fatigue_now() -> float:
	var now := Time.get_ticks_msec()
	pet_fatigue = maxf(0.0, pet_fatigue - PET_FATIGUE_RECOVER * (now - pet_fatigue_stamp) / 1000.0)
	pet_fatigue_stamp = now
	return pet_fatigue

func _on_pet_started():
	var lvl := _level_index()
	if _fatigue_now() < PET_FATIGUE_OK:
		pet_warned = false
	sprite.set_mood(PackedStringArray(PET_MOODS[lvl]))
	var now := Time.get_ticks_msec()
	if not waiting and now - last_pet_line > 20000:
		last_pet_line = now
		var lines: Array = PET_LINES[lvl]
		await _show_reply(lines.pick_random(), AUTO_HIDE_SECONDS)

func _on_pet_tick(delta: float):
	last_bond_activity = Time.get_ticks_msec()
	_fatigue_now()
	pet_fatigue += delta
	if pet_fatigue < PET_FATIGUE_OK:
		_add_affinity(AFFINITY_PER_PET_SECOND * PET_FACTORS[_level_index()] * delta)
	elif pet_fatigue < PET_FATIGUE_MAX:
		if not pet_warned:
			pet_warned = true
			sprite.set_mood(PackedStringArray(["annoyed", "embarrassed"]))
			await _show_reply(PET_ENOUGH_LINES.pick_random(), AUTO_HIDE_SECONDS)
	else:
		_add_affinity(-PET_OVERLOAD_LOSS)
		pet_fatigue = PET_FATIGUE_OK
		sprite.pet_cooldown(PET_COOLDOWN_SECONDS)
		sprite.set_mood(PackedStringArray(["annoyed"]))
		await _show_reply(PET_OVERLOAD_LINES.pick_random(), AUTO_HIDE_SECONDS)

func _save_affinity():
	var cfg := ConfigFile.new()
	cfg.set_value("relationship", "affinity", affinity)
	cfg.set_value("relationship", "enabled", relationship_on)
	cfg.set_value("relationship", "last_seen", Time.get_unix_time_from_system())
	cfg.save(AFFINITY_FILE)
	affinity_dirty = false

func _on_poked():
	if not relationship_on:
		return
	var now := Time.get_ticks_msec()
	poke_times.append(now)
	while not poke_times.is_empty() and now - int(poke_times[0]) > POKE_WINDOW_MS:
		poke_times.pop_front()
	if poke_times.size() >= POKE_LIMIT:
		_add_affinity(-1.0)
		sprite.set_mood(PackedStringArray(["annoyed"]))
		if not waiting and now - last_annoy_line > 10000:
			last_annoy_line = now
			await _show_reply("Klick-Spam? Echt jetzt?", AUTO_HIDE_SECONDS)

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


func _toggle_relationship():
	relationship_on = not relationship_on
	sprite.set_relationship(relationship_on)
	_save_affinity()
	_update_relation_ui()


func _on_input_changed(_text: String):
	sprite.register_activity(true)
	last_bond_activity = Time.get_ticks_msec()
	
func _chat_budget_now() -> float:
	var now := Time.get_ticks_msec()
	chat_budget = minf(CHAT_BUDGET_MAX, chat_budget + CHAT_BUDGET_REGEN * (now - chat_budget_stamp) / 1000.0)
	chat_budget_stamp = now
	return chat_budget

# Schneidet {bond:N} aus der Antwort heraus und gibt die Zahl (-3..+3) zurück
func _extract_bond(text: String) -> Dictionary:
	var re := RegEx.create_from_string("\\{\\s*bond\\s*:\\s*([+-]?\\d+)\\s*\\}")
	var m := re.search(text)
	if m == null:
		return {"bond": 0, "text": text}
	return {"bond": clampi(m.get_string(1).to_int(), BOND_MIN, BOND_MAX), "text": re.sub(text, "", true).strip_edges()}

func _apply_chat_bond(n: int):
	if not relationship_on or n == 0:
		return
	var amount := float(n)
	if amount > 0.0:
		if _level_index() <= 1:          # Abweisend oder Distanziert: nur die Hälfte
			amount *= 0.5
		amount = minf(amount, _chat_budget_now())
		chat_budget -= amount
	_add_affinity(amount)


# ---------- Timer ----------

func _parse_duration(s: String) -> float:
	var m := RegEx.create_from_string("^(\\d+(?:[.,]\\d+)?)([smh]?)$").search(s.to_lower())
	if m == null:
		return -1.0
	var value := m.get_string(1).replace(",", ".").to_float()
	match m.get_string(2):
		"s":
			return value
		"h":
			return value * 3600.0
		_:
			return value * 60.0

func _handle_timer_command(text: String):
	var parts := text.split(" ", false, 2)      # "/timer", "stop", "Pizza holen"
	if parts[0] == "/timers":
		await _show_reply(_timer_list_text(), AUTO_HIDE_SECONDS)
		return
	if parts.size() < 2:
		await _show_reply("Benutzung: /timer 25 Pizza (auch 30s, 1.5h), /timers, /timer stop [Nr | alle | 25m | Text]", AUTO_HIDE_SECONDS)
		return
	if parts[1] in ["stop", "del", "delete", "lösche", "loesche"]:
		var selector := parts[2] if parts.size() > 2 else ""
		await _show_reply(_delete_timers(selector), AUTO_HIDE_SECONDS)
		return
	var seconds := _parse_duration(parts[1])
	if seconds <= 0.0:
		await _show_reply("Die Zeit verstehe ich nicht. Beispiel: /timer 25 Pizza", AUTO_HIDE_SECONDS)
		return
	var label := parts[2] if parts.size() > 2 else ""
	_add_reminder(seconds, label)
	await _show_reply("Okay, Timer läuft: %s %s" % [parts[1], label], AUTO_HIDE_SECONDS)

func _fmt_left(left: float) -> String:
	var s := int(left)
	if s >= 3600:
		return "%d:%02d:%02d" % [s / 3600, (s % 3600) / 60, s % 60]
	return "%d:%02d" % [s / 60, s % 60]

func _timer_line(i: int) -> String:
	var r: Dictionary = reminders[i]
	var left := maxf(0.0, float(r["end"]) - Time.get_unix_time_from_system())
	var label := str(r["text"]) if str(r["text"]) != "" else "(ohne Text)"
	return "%d) %s  %s" % [i + 1, _fmt_left(left), label]

func _timer_list_text() -> String:
	if reminders.is_empty():
		return "Keine Timer aktiv."
	var lines: Array = []
	for i in reminders.size():
		lines.append(_timer_line(i))
	return "\n".join(lines)

# Gibt die (0-basierten) Positionen der Timer zurück, auf die der Selektor passt
func _find_timers(selector: String) -> Array:
	var s := selector.strip_edges().to_lower()
	var result: Array = []
	if reminders.is_empty():
		return result
	if s == "" or s == "last" or s == "letzter" or s == "letzten":
		return [reminders.size() - 1]
	if s == "all" or s == "alle":
		for i in reminders.size():
			result.append(i)
		return result
	if s.is_valid_int():                       # reine Zahl = Nummer aus der Liste
		var idx := s.to_int() - 1
		if idx >= 0 and idx < reminders.size():
			result.append(idx)
		return result
	var secs := _parse_duration(s)             # z. B. 25m, 30s, 1.5h
	if secs > 0.0:
		for i in reminders.size():
			if absf(float(reminders[i].get("secs", -1.0)) - secs) < 1.0:
				result.append(i)
		if not result.is_empty():
			return result
	for i in reminders.size():                 # sonst: Stichwort im Text
		if str(reminders[i]["text"]).to_lower().find(s) != -1:
			result.append(i)
	return result

# Löscht Timer nach Selektor und gibt einen Ergebnistext zurück
func _delete_timers(selector: String) -> String:
	if reminders.is_empty():
		return "Es läuft kein Timer."
	var found := _find_timers(selector)
	if found.is_empty():
		return "Dazu habe ich keinen Timer gefunden.\n" + _timer_list_text()
	var s := selector.strip_edges().to_lower()
	if found.size() > 1 and not (s == "all" or s == "alle"):
		var lines: Array = []
		for i in found:
			lines.append(_timer_line(i))
		return "Mehrere passen, nenn mir die Nummer (/timer stop <Nr>):\n" + "\n".join(lines)
	found.sort()
	found.reverse()                            # von hinten löschen, damit die Positionen stimmen
	var names: Array = []
	for i in found:
		var label := str(reminders[i]["text"])
		names.append(label if label != "" else "Timer %d" % (i + 1))
		reminders.remove_at(i)
	_save_timers()
	if reminders.is_empty():
		reminder_timer.stop()
	return "Gelöscht: " + ", ".join(names)

func _add_reminder(seconds: float, label: String):
	reminders.append({"end": Time.get_unix_time_from_system() + seconds, "text": label, "secs": seconds})
	_save_timers()
	reminder_timer.start()

func _check_reminders():
	if reminders.is_empty():
		reminder_timer.stop()
		return
	var now := Time.get_unix_time_from_system()
	var due: Array = []
	for r in reminders:
		if float(r["end"]) <= now:
			due.append(r)
	if due.is_empty():
		return
	for r in due:
		reminders.erase(r)
	_save_timers()
	if reminders.is_empty():
		reminder_timer.stop()
	for r in due:
		await _fire_reminder(str(r["text"]))

func _fire_reminder(text: String):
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

func _save_timers():
	var cfg := ConfigFile.new()
	cfg.set_value("timers", "list", reminders)
	cfg.save(TIMER_FILE)

func _load_timers():
	var cfg := ConfigFile.new()
	if cfg.load(TIMER_FILE) == OK:
		reminders = cfg.get_value("timers", "list", [])
	if not reminders.is_empty():
		reminder_timer.start()
# {timer_del:AUSWAHL} und {timers} aus der Antwort holen und ausführen
func _extract_timer_commands(text: String) -> Dictionary:
	var del_re := RegEx.create_from_string("\\{\\s*timer_del\\s*(?::\\s*([^}]*))?\\}")
	var list_re := RegEx.create_from_string("\\{\\s*timers\\s*\\}")
	var results: Array = []
	for m in del_re.search_all(text):
		results.append(_delete_timers(m.get_string(1)))
	if list_re.search(text) != null:
		results.append(_timer_list_text())
	text = list_re.sub(del_re.sub(text, "", true), "", true).strip_edges()
	return {"text": text, "extra": "\n".join(results)}
	
# Timer-Tag der KI: {timer:25|Pizza holen}
func _extract_timer(text: String) -> Dictionary:
	var re := RegEx.create_from_string("\\{\\s*timer\\s*:\\s*([\\d.,]+)\\s*(?:\\|([^}]*))?\\}")
	var m := re.search(text)
	if m == null:
		return {"minutes": 0.0, "label": "", "text": text}
	return {
		"minutes": minf(m.get_string(1).replace(",", ".").to_float(), 1440.0),
		"label": m.get_string(2).strip_edges(),
		"text": re.sub(text, "", true).strip_edges(),
	}

func _timer_prompt() -> String:
	return (" Wenn der Nutzer dich bittet, ihn nach einer Zeit zu erinnern oder einen Timer zu stellen, schreibe zusätzlich {timer:MINUTEN|Erinnerungstext},"
		+ " z. B. {timer:25|Pizza aus dem Ofen holen}, und bestätige es kurz."
		+ " Du siehst die laufenden Timer nicht selbst. Fragt der Nutzer, welche Timer laufen, schreibe {timers}: die Liste wird automatisch angehängt, du kommentierst nur kurz."
		+ " Will der Nutzer einen Timer löschen, schreibe {timer_del:AUSWAHL}. AUSWAHL ist leer für den zuletzt erstellten Timer, 'alle' für alle,"
		+ " eine Nummer aus der Liste, eine Dauer mit Einheit (z. B. 25m) oder ein Stichwort aus dem Erinnerungstext."
		+ " Behaupte nicht selbst, dass etwas gelöscht wurde: das Ergebnis wird automatisch angehängt. Verwende diese Tags sonst nie.")
