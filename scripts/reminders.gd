class_name Reminders
extends Node

# Verwaltet Timer: stellen, ändern, löschen, speichern, auslösen.
# Bei Ablauf wird das Signal "fired" gesendet.

signal fired(text: String)

const SAVE_FILE := "user://timers.cfg"
const USAGE := "Benutzung: /timer 25 Pizza | /timers | /timer stop [Nr | alle | alle Text | 25m | Text] | /timer change <Nr> <Zeit> [Text]"

var items: Array = []        # [{"end": Unix-Sekunden, "text": "...", "secs": Dauer}]
var _ticker: Timer

func _ready():
	_ticker = Timer.new()
	_ticker.wait_time = 1.0
	_ticker.timeout.connect(_check)
	add_child(_ticker)
	_load()

# ---------- Stellen und Auslösen ----------

func add(seconds: float, label: String):
	items.append({"end": Time.get_unix_time_from_system() + seconds, "text": label, "secs": seconds})
	_save()
	_ticker.start()

func _check():
	if items.is_empty():
		_ticker.stop()
		return
	var now := Time.get_unix_time_from_system()
	var due: Array = []
	for r in items:
		if float(r["end"]) <= now:
			due.append(r)
	if due.is_empty():
		return
	for r in due:
		items.erase(r)
	_save()
	if items.is_empty():
		_ticker.stop()
	for r in due:
		fired.emit(str(r["text"]))

# ---------- Anzeige ----------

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

func _fmt_left(left: float) -> String:
	var s := int(left)
	if s >= 3600:
		return "%d:%02d:%02d" % [s / 3600, (s % 3600) / 60, s % 60]
	return "%d:%02d" % [s / 60, s % 60]

func _line(i: int) -> String:
	var r: Dictionary = items[i]
	var left := maxf(0.0, float(r["end"]) - Time.get_unix_time_from_system())
	var label := str(r["text"]) if str(r["text"]) != "" else "(ohne Text)"
	return "%d) %s  %s" % [i + 1, _fmt_left(left), label]

func list_text() -> String:
	if items.is_empty():
		return "Keine Timer aktiv."
	var lines: Array = []
	for i in items.size():
		lines.append(_line(i))
	return "\n".join(lines)

func _ambiguous_text(found: Array) -> String:
	var lines: Array = []
	for i in found:
		lines.append(_line(i))
	return "Mehrere passen, nenn mir die Nummer:\n" + "\n".join(lines)

# ---------- Suchen, Löschen, Ändern ----------

# Gibt die (0-basierten) Positionen der Timer zurück, auf die der Selektor passt
func _find(selector: String) -> Array:
	var s := selector.strip_edges().to_lower()
	var result: Array = []
	if items.is_empty():
		return result
	if s == "" or s == "last" or s == "letzter" or s == "letzten":
		return [items.size() - 1]
	if s == "all" or s == "alle":
		for i in items.size():
			result.append(i)
		return result
	if s.is_valid_int():                       # reine Zahl = Nummer aus der Liste
		var idx := s.to_int() - 1
		if idx >= 0 and idx < items.size():
			result.append(idx)
		return result
	var secs := _parse_duration(s)             # z. B. 25m, 30s, 1.5h
	if secs > 0.0:
		for i in items.size():
			if absf(float(items[i].get("secs", -1.0)) - secs) < 1.0:
				result.append(i)
		if not result.is_empty():
			return result
	for i in items.size():                     # sonst: Stichwort im Text
		if str(items[i]["text"]).to_lower().find(s) != -1:
			result.append(i)
	return result

func delete(selector: String) -> String:
	if items.is_empty():
		return "Es läuft kein Timer."
	var s := selector.strip_edges().to_lower()
	var all_matches := false
	for prefix in ["alle ", "all "]:
		if s.begins_with(prefix):
			all_matches = true
			s = s.substr(prefix.length()).strip_edges()
			break
	var found: Array
	if s == "all" or s == "alle" or (all_matches and s == ""):
		all_matches = true
		found = _find("alle")
	else:
		found = _find(s)
	if found.is_empty():
		return "Dazu habe ich keinen Timer gefunden.\n" + list_text()
	if found.size() > 1 and not all_matches:
		return _ambiguous_text(found)
	found.sort()
	found.reverse()                            # von hinten löschen, damit die Positionen stimmen
	var names: Array = []
	for i in found:
		var label := str(items[i]["text"])
		names.append(label if label != "" else "Timer %d" % (i + 1))
		items.remove_at(i)
	_save()
	if items.is_empty():
		_ticker.stop()
	return "Gelöscht: " + ", ".join(names)

func change(selector: String, time_str: String, new_label: String) -> String:
	var found := _find(selector)
	if found.is_empty():
		return "Dazu habe ich keinen Timer gefunden.\n" + list_text()
	if found.size() > 1:
		return _ambiguous_text(found)
	var r: Dictionary = items[found[0]]
	var t := time_str.strip_edges().to_lower()
	var now := Time.get_unix_time_from_system()
	if t.begins_with("+") or t.begins_with("-"):
		var delta := _parse_duration(t.substr(1))
		if delta <= 0.0:
			return "Die Zeit verstehe ich nicht. Beispiel: +5m"
		var dir := 1.0 if t.begins_with("+") else -1.0
		r["end"] = maxf(float(r["end"]) + dir * delta, now + 1.0)
		r["secs"] = maxf(float(r.get("secs", 0.0)) + dir * delta, 1.0)
	else:
		var secs := _parse_duration(t)
		if secs <= 0.0:
			return "Die Zeit verstehe ich nicht. Beispiel: 2m"
		r["end"] = now + secs
		r["secs"] = secs
	if new_label != "":
		r["text"] = new_label
	_save()
	_ticker.start()
	return "Geändert: " + _line(found[0])

# ---------- Befehle und KI-Tags ----------

# Verarbeitet /timer ... und /timers, gibt den Text für die Sprechblase zurück
func handle_command(text: String) -> String:
	var parts := text.split(" ", false, 2)      # "/timer", "stop", "Pizza holen"
	if parts[0] == "/timers":
		return list_text()
	if parts.size() < 2:
		return USAGE
	if parts[1] in ["stop", "del", "delete", "lösche", "loesche"]:
		return delete(parts[2] if parts.size() > 2 else "")
	if parts[1] in ["change", "ändere", "aendere", "edit"]:
		var p := text.split(" ", false, 4)      # "/timer", "change", "1", "2m", "neuer Text"
		if p.size() < 4:
			return USAGE
		return change(p[2], p[3], p[4] if p.size() > 4 else "")
	var seconds := _parse_duration(parts[1])
	if seconds <= 0.0:
		return "Die Zeit verstehe ich nicht. Beispiel: /timer 25 Pizza"
	var label := parts[2] if parts.size() > 2 else ""
	add(seconds, label)
	return "Okay, Timer läuft: %s %s" % [parts[1], label]

# Führt alle Timer-Tags der KI aus und entfernt sie aus dem Text.
# Ergebnis: {"text": bereinigter Text, "extra": Ergebnisse zum Anhängen}
func process_ai_text(text: String) -> Dictionary:
	var add_re := RegEx.create_from_string("\\{\\s*timer\\s*:\\s*([\\d.,]+)\\s*(?:\\|([^}]*))?\\}")
	var del_re := RegEx.create_from_string("\\{\\s*timer_del\\s*(?::\\s*([^}]*))?\\}")
	var set_re := RegEx.create_from_string("\\{\\s*timer_set\\s*:\\s*([^|}]*)\\|\\s*([^|}]*)(?:\\|([^}]*))?\\}")
	var list_re := RegEx.create_from_string("\\{\\s*timers\\s*\\}")
	var results: Array = []
	for m in add_re.search_all(text):
		var minutes := minf(m.get_string(1).replace(",", ".").to_float(), 1440.0)
		if minutes > 0.0:
			add(minutes * 60.0, m.get_string(2).strip_edges())
	for m in del_re.search_all(text):
		results.append(delete(m.get_string(1)))
	for m in set_re.search_all(text):
		results.append(change(m.get_string(1), m.get_string(2), m.get_string(3).strip_edges()))
	if list_re.search(text) != null:
		results.append(list_text())
	for r in [add_re, del_re, set_re, list_re]:
		text = r.sub(text, "", true)
	return {"text": text.strip_edges(), "extra": "\n".join(results)}

func prompt() -> String:
	return (" Wenn der Nutzer dich bittet, ihn nach einer Zeit zu erinnern oder einen Timer zu stellen, schreibe zusätzlich {timer:MINUTEN|Erinnerungstext},"
		+ " z. B. {timer:25|Pizza aus dem Ofen holen}, und bestätige es kurz."
		+ " Du siehst die laufenden Timer nicht selbst. Fragt der Nutzer, welche Timer laufen, schreibe {timers}: die Liste wird automatisch angehängt, du kommentierst nur kurz."
		+ " Will der Nutzer einen Timer löschen, schreibe {timer_del:AUSWAHL}. AUSWAHL ist leer für den zuletzt erstellten Timer, 'alle' für alle,"
		+ " 'alle Stichwort' oder 'alle 25m' für alle Timer mit diesem Stichwort oder dieser Dauer, eine Nummer aus der Liste,"
		+ " eine Dauer mit Einheit (z. B. 25m) oder ein Stichwort aus dem Erinnerungstext (fragt nach, falls mehrere passen)."
		+ " Will der Nutzer einen Timer ändern, schreibe {timer_set:AUSWAHL|ZEIT} oder {timer_set:AUSWAHL|ZEIT|neuer Text}."
		+ " AUSWAHL wie beim Löschen (leer = letzter), ZEIT z. B. 2m (neu setzen), +5m (verlängern) oder -1m (verkürzen)."
		+ " Behaupte nicht selbst, dass etwas gelöscht oder geändert wurde: das Ergebnis wird automatisch angehängt. Verwende diese Tags sonst nie.")

# ---------- Speichern ----------

func _save():
	var cfg := ConfigFile.new()
	cfg.set_value("timers", "list", items)
	cfg.save(SAVE_FILE)

func _load():
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_FILE) == OK:
		items = cfg.get_value("timers", "list", [])
	if not items.is_empty():
		_ticker.start()
