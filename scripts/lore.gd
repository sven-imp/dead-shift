class_name Lore
## The archive: what happened to the city, found out a piece at a time while you play.
## Entries unlock from play and are remembered between runs (settings file), then read from the menu's ARCHIVE.

# [id, title, text, how to find it]
const ENTRIES := [
	["city", "THE CITY",
		"For six years the city was held by an authority nobody voted for and everybody called the Administration. Curfews, checkpoints, sealed districts. Then, one night, it simply left. The trucks went first, the officers last, and nobody was told why.\n\nWhat the Administration did not take with it, it locked in. The district around the Depot was closed from the outside.",
		"Clock in."],
	["shift", "THE SHIFT",
		"You are the night maintenance worker at the municipal Depot, and you stayed because the shift was not over. Keys, a wrench and a cargo tool are all you were issued.\n\nThe tool is a mag-tether, built by the Administration's engineers to haul crates without hands. It grabs anything loose and throws it just as hard. It was never meant to be a weapon. Nobody has told the zombies.",
		"Clock in."],
	["infected", "THE INFECTED",
		"Citizens, mostly. They were taken one at a time, from the apartments above the Depot, through the ventilation, in the quiet weeks before the Administration left.\n\nThey are not empty. Listen to them when they stop: the person is still there, losing an argument with something in their head. Whatever you decide to do about that, decide it quickly.",
		"Put down your first infected."],
	["parasite", "THE PARASITE",
		"A mite. Small, quick and loud, and the actual problem. The hosts are only the way it travels.\n\nIf a host is destroyed below the neck, the mite survives and comes looking for a new one. A shot to the head ends it for both of them. The Administration's own notes call this 'a clean outcome', which says a great deal about the Administration.",
		"Meet a mite."],
	["windows", "WINDOW DISCIPLINE",
		"The Depot has too many windows and the infected know every one of them. Boards buy seconds. A wrench and steady hands buy boards.\n\nThey tear the planks off one by one and climb through, so a repaired window is a vote for another few minutes alive. The Depot's old safety manual describes this under 'Routine Maintenance'.",
		"Survive to round 3."],
	["brute", "THE ARMOURED",
		"The garrison did not all leave. Some of the Administration's riot troopers were infected in their armour, and the plates were welded shut for transport.\n\nThey charge in a straight line and do not stop for anything, including the wall behind you. Go around. Shoot them in the back, or in the face when they are not looking at you. The front plates were designed to stop exactly what you are carrying.",
		"Face an armoured infected."],
	["tung", "TUNG TUNG TUNG SAHUR",
		"During Ramadan, a drummer walks the streets before dawn to wake the households for the pre-fast meal, the sahur. It is a kindness.\n\nThis one is made of wood, carries a bat and has seen you. It will not stay in reach, it will not stop drumming, and it will bonk whoever is nearest. Whether this is the parasite, a local legend, or a joke the world is telling at your expense is not established. The archive's recommendation is to not be near it.",
		"Meet him."],
	["broadcast", "THE BROADCAST",
		"A loop on the Depot's emergency band, repeating since the first night: 'Remain at your post. Remain at your post. Remain at your post.'\n\nIt is a recording. It was made by the Administration before it left, for a night exactly like this one, and it does not tell you what to do once you have stayed at your post. Nobody was asked.",
		"Survive to round 5."],
	["dawn", "DAWN",
		"Shifts are supposed to end. The Depot clock says it is a little before six, and has said so since the night the lights flickered.\n\nIf there is a dawn out there, it is further off than a hundred rounds of this. The only sensible way to find out is to still be standing when it arrives.",
		"Survive to round 10."]]

static var unlocked: Array = ["city", "shift"]

static func is_unlocked(id: String) -> bool:
	return unlocked.has(id)

static func entry(id: String) -> Array:
	for e in ENTRIES:
		if e[0] == id:
			return e
	return []

## Unlocks an entry. Tells the player (when playing) the first time, and remembers it.
static func unlock(game, id: String) -> void:
	if unlocked.has(id) or entry(id).is_empty():
		return
	unlocked.append(id)
	GameMenu.save_settings()
	if game and game.hud:
		game.hud.subtitle("ARCHIVE UPDATED: %s" % entry(id)[1], 4.0)
