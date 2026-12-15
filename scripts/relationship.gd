class_name Relationship
extends Node

# Zuneigungswert: Streicheln, Chat-Bewertung, Müdigkeit, Verlust, Speichern.
# Meldet sich über Signale; spricht das Sprite direkt an.

signal changed                 # Wert hat sich geändert (UI aktualisieren)
signal toggled                 # Beziehung wurde an-/ausgeschaltet (Layout aktualisieren)
signal say(text: String)       # kurzer Spruch für die Sprechblase

const SAVE_FILE := "user://affinity.cfg"
const PET_LINES_LOW := ["Hey! Pfoten weg!", "Was soll das werden?", "...lass das."]
const PET_LINES_MID := ["Na gut... das geht klar.", "Hm. Nicht schlecht.", "Du bist heute anhänglich, was?"]
const PET_LINES_HIGH := ["Mehr davon...", "Das darfst du öfter machen.", "...nicht aufhören."]
const PET_LINES := [PET_LINES_LOW, PET_LINES_LOW, PET_LINES_MID, PET_LINES_HIGH, PET_LINES_HIGH]
const PET_ENOUGH_LINES := ["Okay, das reicht jetzt.", "Hey, nicht übertreiben.", "Mach mal Pause."]
const PET_OVERLOAD_LINES := ["Stopp! Das war zu viel.", "Jetzt reicht's wirklich!", "Hände weg, ich brauch Luft."]

const AFFINITY_TICK := 30.0                # Sekunden zwischen Speichern/Verlust-Prüfung
const IDLE_BEFORE_LOSS_MIN := 10.0         # so lange ohne Chat/Streicheln, bevor sie Zuneigung verliert
const AFFINITY_LOSS_PER_MIN := 0.1         # danach: Verlust pro Minute
const AWAY_GRACE_HOURS := 12.0             # so lange darfst du weg sein
const AWAY_LOSS_PER_HOUR := 0.5
const AWAY_LOSS_MAX := 25.0
const POKE_WINDOW_MS := 4000
const POKE_LIMIT := 6

const AFFINITY_PER_PET_SECOND := 0.8
const START_MIN := 30.0
const START_MAX := 50.0
const NEGLECT_FLOOR := 25.0                # unter diesen Wert sinkt sie nur durch dein Verhalten

const PET_FATIGUE_OK := 5.0                # so viele Streichel-Sekunden gibt es Zuneigung
const PET_FATIGUE_MAX := 8.0               # danach: Verlust und Pause
const PET_FATIGUE_RECOVER := 0.15          # Abbau pro Sekunde
const PET_OVERLOAD_LOSS := 10.0
const PET_COOLDOWN_SECONDS := 120.0
const CHAT_BUDGET_MAX := 25.0              # mehr als das gibt es durch Chat nicht in kurzer Zeit
const CHAT_BUDGET_REGEN := 0.07            # pro Sekunde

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

var affinity := 40.0
var enabled := true

var _sprite: Sprite2D
var _dirty := false
var _last_activity := 0
var _fatigue := 0.0
var _fatigue_stamp := 0
var _pet_warned := false
var _chat_budget := CHAT_BUDGET_MAX
var _chat_budget_stamp := 0
var _poke_times: Array = []
var _last_annoy_line := -100000
var _last_pet_line := -100000
var _tick_timer: Timer

func _ready():
	var now := Time.get_ticks_msec()
	_last_activity = now
	_fatigue_stamp = now
	_chat_budget_stamp = now
	_load()
	_tick_timer = Timer.new()
	_tick_timer.wait_time = AFFINITY_TICK
	_tick_timer.autostart = true
	_tick_timer.timeout.connect(_tick)
	add_child(_tick_timer)

# Muss nach add_child() aufgerufen werden
func setup(sprite: Sprite2D):
	_sprite = sprite
	sprite.petting_started.connect(_on_pet_started)
	sprite.pet_tick.connect(_on_pet_tick)
	sprite.poked.connect(_on_poked)
	sprite.set_relationship(enabled)

func _exit_tree():
	if _dirty:
		_save()

# ---------- Schalter ----------

func toggle():
	enabled = not enabled
	_sprite.set_relationship(enabled)
	_save()
	changed.emit()
	toggled.emit()

func reset():
	affinity = randf_range(START_MIN, START_MAX)
	_poke_times.clear()
	_fatigue = 0.0
	_save()
	changed.emit()
	_sprite.set_mood(PackedStringArray(["surprised"]))
	say.emit("...wer bist du nochmal?")

# Chat oder Tippen zählt als Zuwendung
func touch():
	_last_activity = Time.get_ticks_msec()

# ---------- Wert und Stufen ----------

func _add(amount: float):
	if not enabled:
		return
	affinity = clampf(affinity + amount, 0.0, 100.0)
	_dirty = true
	changed.emit()

func level_index() -> int:
	for i in LEVEL_LIMITS.size():
		if affinity < LEVEL_LIMITS[i]:
			return i
	return LEVEL_LIMITS.size()

func level_name() -> String:
	return LEVEL_NAMES[level_index()]

# ---------- Prompt und Chat-Bewertung ----------

func prompt() -> String:
	if not enabled:
		return ""
	return (" Beziehung zum Nutzer (%d von 100): %s Erwähne die Zahl nicht."
		% [int(affinity), LEVEL_PROMPTS[level_index()]]) \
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

# Schneidet {bond:N} aus der Antwort heraus. Ergebnis: {"bond": N, "text": bereinigter Text}
func extract_bond(text: String) -> Dictionary:
	var re := RegEx.create_from_string("\\{\\s*bond\\s*:\\s*([+-]?\\d+)\\s*\\}")
	var m := re.search(text)
	if m == null:
		return {"bond": 0, "text": text}
	return {"bond": clampi(m.get_string(1).to_int(), BOND_MIN, BOND_MAX), "text": re.sub(text, "", true).strip_edges()}

func apply_chat_bond(n: int):
	if not enabled or n == 0:
		return
	var amount := float(n)
	if amount > 0.0:
		if level_index() <= 1:          # Abweisend oder Distanziert: nur die Hälfte
			amount *= 0.5
		amount = minf(amount, _chat_budget_now())
		_chat_budget -= amount
	_add(amount)

func _chat_budget_now() -> float:
	var now := Time.get_ticks_msec()
	_chat_budget = minf(CHAT_BUDGET_MAX, _chat_budget + CHAT_BUDGET_REGEN * (now - _chat_budget_stamp) / 1000.0)
	_chat_budget_stamp = now
	return _chat_budget

# ---------- Streicheln ----------

# Müdigkeit baut sich mit der Zeit ab (wird bei jedem Zugriff nachgerechnet)
func _fatigue_now() -> float:
	var now := Time.get_ticks_msec()
	_fatigue = maxf(0.0, _fatigue - PET_FATIGUE_RECOVER * (now - _fatigue_stamp) / 1000.0)
	_fatigue_stamp = now
	return _fatigue

func _on_pet_started():
	var lvl := level_index()
	if _fatigue_now() < PET_FATIGUE_OK:
		_pet_warned = false
	_sprite.set_mood(PackedStringArray(PET_MOODS[lvl]))
	var now := Time.get_ticks_msec()
	if now - _last_pet_line > 20000:
		_last_pet_line = now
		var lines: Array = PET_LINES[lvl]
		say.emit(lines.pick_random())

func _on_pet_tick(delta: float):
	touch()
	_fatigue_now()
	_fatigue += delta
	if _fatigue < PET_FATIGUE_OK:
		_add(AFFINITY_PER_PET_SECOND * PET_FACTORS[level_index()] * delta)
	elif _fatigue < PET_FATIGUE_MAX:
		if not _pet_warned:
			_pet_warned = true
			_sprite.set_mood(PackedStringArray(["annoyed", "embarrassed"]))
			say.emit(PET_ENOUGH_LINES.pick_random())
	else:
		_add(-PET_OVERLOAD_LOSS)
		_fatigue = PET_FATIGUE_OK
		_sprite.pet_cooldown(PET_COOLDOWN_SECONDS)
		_sprite.set_mood(PackedStringArray(["annoyed"]))
		say.emit(PET_OVERLOAD_LINES.pick_random())

func _on_poked():
	if not enabled:
		return
	var now := Time.get_ticks_msec()
	_poke_times.append(now)
	while not _poke_times.is_empty() and now - int(_poke_times[0]) > POKE_WINDOW_MS:
		_poke_times.pop_front()
	if _poke_times.size() >= POKE_LIMIT:
		_add(-1.0)
		_sprite.set_mood(PackedStringArray(["annoyed"]))
		if now - _last_annoy_line > 10000:
			_last_annoy_line = now
			say.emit("Klick-Spam? Echt jetzt?")

# ---------- Zeit, Speichern ----------

func _tick():
	var idle_min := (Time.get_ticks_msec() - _last_activity) / 60000.0
	if enabled and idle_min > IDLE_BEFORE_LOSS_MIN and affinity > NEGLECT_FLOOR:
		_add(-AFFINITY_LOSS_PER_MIN * AFFINITY_TICK / 60.0)
	_save()

func _save():
	var cfg := ConfigFile.new()
	cfg.set_value("relationship", "affinity", affinity)
	cfg.set_value("relationship", "enabled", enabled)
	cfg.set_value("relationship", "last_seen", Time.get_unix_time_from_system())
	cfg.save(SAVE_FILE)
	_dirty = false

func _load():
	affinity = randf_range(START_MIN, START_MAX)
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_FILE) == OK:
		affinity = float(cfg.get_value("relationship", "affinity", affinity))
		enabled = bool(cfg.get_value("relationship", "enabled", true))
		var last_seen := float(cfg.get_value("relationship", "last_seen", 0.0))
		if enabled and last_seen > 0.0:
			var hours_away := (Time.get_unix_time_from_system() - last_seen) / 3600.0
			if hours_away > AWAY_GRACE_HOURS:
				var loss := minf((hours_away - AWAY_GRACE_HOURS) * AWAY_LOSS_PER_HOUR, AWAY_LOSS_MAX)
				affinity = maxf(minf(affinity, NEGLECT_FLOOR), affinity - loss)
