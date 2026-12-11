class_name Games
## Every game in the hub. To add a game: put its files in res://games/<id>/,
## register its game + net scripts as autoloads, and add an entry here.
## "single": false hides "Two players, one phone" (net.start_single_phone);
## "computer": true shows "Play the computer" (net.start_vs_computer).

const LIST := [
	{
		"id": "pigs",
		"name": "Pass the Pigs",
		"blurb": "Roll the pigs, bank your points, first to 100 wins.",
		"players": "2 players, or you vs the computer",
		"color": Color("#f08aa8"),
		"net": "PigsNet",
		"ready": true,
		"computer": true,
	},
	{
		"id": "rook",
		"name": "Rook Over the Top",
		"blurb": "Bid, name trump and take tricks.",
		"players": "2 players, or you vs the computer",
		"color": Color("#e2b04a"),
		"net": "RookNet",
		"ready": true,
		"single": false,   # hands are secret, so no shared-phone mode
		"computer": true,
	},
	{
		"id": "sequence",
		"name": "Sequence",
		"blurb": "Play a card, claim a space, make five in a row.",
		"players": "2 players, or you vs the computer",
		"color": Color("#5fb3e8"),
		"net": "SeqNet",
		"ready": true,
		"single": false,   # hands are secret, so no shared-phone mode
		"computer": true,
	},
	{
		"id": "cribbage",
		"name": "Cribbage",
		"blurb": "Fifteen-two, fifteen-four: peg your way to 121.",
		"players": "2 players, or you vs the computer",
		"color": Color("#7fc58a"),
		"net": "CribNet",
		"ready": true,
		"single": false,   # hands are secret, so no shared-phone mode
		"computer": true,
	},
]

static func find(id: String) -> Dictionary:
	for g in LIST:
		if g.id == id:
			return g
	return {}
