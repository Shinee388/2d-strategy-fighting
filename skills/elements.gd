class_name Elements
const CLASH := {
	"fire>water": &"die",   "water>fire": &"pass",
	"fire>earth": &"die",   "earth>fire": &"pass",
	"fire>air": &"boost",   "air>fire": &"spread",
	"fire>lightning": &"pass", "lightning>fire": &"pass",
	"water>earth": &"die",  "earth>water": &"pass",
	"water>air": &"pass",   "air>water": &"pass",
	"water>lightning": &"conduct", "lightning>water": &"conduct",
	"earth>air": &"pass",   "air>earth": &"die",
	"earth>lightning": &"pass", "lightning>earth": &"die",
	"air>lightning": &"pass", "lightning>air": &"pass",
}
static func clash(mine: StringName, other: StringName) -> StringName:
	return CLASH.get("%s>%s" % [mine, other], &"pass")
