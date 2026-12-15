class_name MathFormat

# Wandelt LaTeX-Formeln ($...$, $$...$$, \( \), \[ \]) in Unicode-Text um.
# Aufruf: MathFormat.format(text)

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

static func format(text: String) -> String:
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

static func _tex_to_unicode(s: String) -> String:
	s = s.replace("\\,", " ").replace("\\;", " ").replace("\\!", "")
	s = _tex_frac(s)
	s = _tex_sqrt(s)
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

static func _tex_group(s: String, i: int) -> Array:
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

static func _is_simple(t: String) -> bool:
	return RegEx.create_from_string("^[\\w.,]+$").search(t) != null

static func _tex_frac(s: String) -> String:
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

static func _tex_sqrt(s: String) -> String:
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

static func _tex_script(s: String, marker: String, table: Dictionary) -> String:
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
