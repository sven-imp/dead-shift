class_name Defs
## Shared constants and tuning tables. Tweak the game here.

const L_WORLD := 1
const L_PLAYER := 2
const L_ZOMBIE := 4
const L_PROP := 8
const L_BLOCKER := 16   # stops the player but not bullets (windows)
const L_HITBOX := 32
const L_RAGDOLL := 64

const WEAPONS := {
	"pistol": {"name": "Service Pistol", "model": "pistol", "sound": "pistol", "damage": 40.0, "delay": 0.17,
		"mag": 10, "reserve": 80, "start_reserve": 50, "auto": false, "pellets": 1, "spread": 0.010, "reload": 1.4},
	"shotgun": {"name": "Pump Shotgun", "model": "shotgun", "sound": "shotgun", "damage": 34.0, "delay": 0.80,
		"mag": 6, "reserve": 48, "start_reserve": 36, "auto": false, "pellets": 8, "spread": 0.065, "reload": 0.5, "shells": true},
	"ssg": {"name": "Super Shotgun", "model": "ssg", "sound": "ssg", "damage": 30.0, "delay": 0.95,
		"mag": 2, "reserve": 32, "start_reserve": 22, "auto": false, "pellets": 20, "spread": 0.085, "reload": 2.1},
	"smg": {"name": "Militia SMG", "model": "smg", "sound": "smg", "damage": 34.0, "delay": 0.085,
		"mag": 32, "reserve": 224, "start_reserve": 160, "auto": true, "pellets": 1, "spread": 0.025, "reload": 2.0},
	"hk433": {"name": "HK433", "model": "hk433", "sound": "rifle", "damage": 55.0, "delay": 0.086,
		"mag": 30, "reserve": 210, "start_reserve": 150, "auto": true, "pellets": 1, "spread": 0.014, "reload": 2.3},
	"arc": {"name": "Arc Rifle", "model": "arcrifle", "sound": "arc", "damage": 600.0, "delay": 0.45,
		"mag": 12, "reserve": 60, "start_reserve": 48, "auto": true, "pellets": 1, "spread": 0.006, "reload": 2.2},
}

const PERKS := {
	"vest": {"name": "Plated Vest", "cost": 2500, "color": Color(0.9, 0.15, 0.1), "desc": "double health", "power": true},
	"hands": {"name": "Quick Hands", "cost": 3000, "color": Color(0.1, 0.85, 0.3), "desc": "reload twice as fast", "power": true},
	"wind": {"name": "Second Wind", "cost": 500, "color": Color(0.15, 0.55, 1.0), "desc": "get back up once", "power": false},
}

static func zombie_health(r: int) -> float:
	if r <= 9:
		return 100.0 + 90.0 * (r - 1)
	return 820.0 * pow(1.1, r - 9)

static func zombie_count(r: int) -> int:
	return mini(6 + (r - 1) * 3, 60)
