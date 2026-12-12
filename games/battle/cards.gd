extends RefCounted
## The cards in the battle. Spells have no health. What the effects do is in battle.gd.

const ALL: Dictionary[String, Dictionary] = {
	"owl": {"cost": 1, "attack": 1, "health": 3, "count": 3, "text": "Played: draw a card"},
	"spider": {"cost": 2, "attack": 2, "health": 3, "count": 3, "text": "Poisons what it hits"},
	"turtle":
	{"cost": 2, "attack": 1, "health": 6, "count": 3, "text": "Guard: enemies must hit it"},
	"devil": {"cost": 3, "attack": 4, "health": 2, "count": 3, "text": "Rush: attacks at once"},
	"dragon":
	{"cost": 5, "attack": 4, "health": 6, "count": 2, "text": "Played: 2 damage to all enemies"},
	"fireball": {"cost": 2, "attack": 4, "health": 0, "count": 3, "text": "4 damage to one enemy"},
	"ghost": {"cost": 0, "attack": 5, "health": 16, "count": 0, "text": ""},
	"wisp":
	{"cost": 0, "attack": 2, "health": 3, "count": 0, "text": "Hits back. Spells cannot hit it"},
}
