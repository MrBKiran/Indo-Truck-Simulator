extends RefCounted
# Money is always an integer number of paise (1 INR = 100 paise). Never use float balances.

const PER_RUPEE := 100
const MAX_ABS := 9000000000000000  # below 2^53 so a JSON round trip stays exact

static func from_rupees(rupees: int) -> int:
	return rupees * PER_RUPEE

# True for an int, or a float that is a whole number (JSON gives floats back).
static func is_whole(v: Variant) -> bool:
	match typeof(v):
		TYPE_INT:
			return absi(v) <= MAX_ABS
		TYPE_FLOAT:
			return is_finite(v) and v == floorf(v) and absf(v) <= float(MAX_ABS)
	return false

# num / den rounded half away from zero. den must be positive.
static func round_div(num: int, den: int) -> int:
	assert(den > 0)
	var q: int = (absi(num) * 2 + den) / (2 * den)
	return -q if num < 0 else q

# Indian digit grouping: 1234567 -> "12,34,567".
static func group_indian(n: int) -> String:
	var s := str(absi(n))
	if s.length() <= 3:
		return s
	var tail := s.substr(s.length() - 3)
	var head := s.substr(0, s.length() - 3)
	var parts: Array[String] = []
	while head.length() > 2:
		parts.push_front(head.substr(head.length() - 2))
		head = head.substr(0, head.length() - 2)
	if head.length() > 0:
		parts.push_front(head)
	return ",".join(parts) + "," + tail

# "INR 900", "INR 1,80,000.50", "-INR 180". Plain ASCII so any font draws it.
static func to_text(paise: int) -> String:
	var a := absi(paise)
	var whole: int = a / PER_RUPEE
	var frac: int = a % PER_RUPEE
	var s := "INR " + group_indian(whole)
	if frac != 0:
		s += ".%02d" % frac
	return "-" + s if paise < 0 else s
