class_name Games
## Every game in the hub. To add a game: put its files in res://games/<id>/,
## register its game + net scripts as autoloads, and add an entry here.

const LIST := [
	{
		"id": "pigs",
		"name": "Pass the Pigs",
		"blurb": "Roll the pigs, bank your points, first to 100 wins.",
		"players": "2 players",
		"color": Color("#f08aa8"),
		"net": "PigsNet",
		"ready": true,
	},
	{
		"id": "rook",
		"name": "Rook Over the Top",
		"blurb": "Bid, name trump and take tricks.",
		"players": "2 players",
		"color": Color("#e2b04a"),
		"net": "RookNet",
		"ready": true,
		"single": false,   # hands are secret, so no one-phone mode
	},
	{
		"id": "sequence",
		"name": "Sequence",
		"blurb": "Play a card, claim a space, make five in a row.",
		"players": "2 players",
		"color": Color("#5fb3e8"),
		"net": "SeqNet",
		"ready": true,
		"single": false,   # hands are secret, so no one-phone mode
	},
]

static func find(id: String) -> Dictionary:
	for g in LIST:
		if g.id == id:
			return g
	return {}
