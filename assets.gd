extends RefCounted
# Every thing in the world. Add or change an entry here.
# ground: what it grows on. near: where it clusters. physics: how it may behave.
# actions / gives are not used yet: they are what people will do with it.
const LIST = [
	{"id": "grass", "shape": "tuft", "count": 32000, "ground": ["grass"], "near": "any", "physics": "bends", "actions": ["gather"], "gives": "fibre"},
	{"id": "reeds", "shape": "reed", "count": 350, "ground": ["sand"], "near": "lake", "physics": "bends", "actions": ["gather"], "gives": "thatch"},
	{"id": "pine", "shape": "pine", "count": 340, "ground": ["grass"], "near": "forest", "physics": "rooted", "actions": ["cut", "plant"], "gives": "wood"},
	{"id": "oak", "shape": "oak", "count": 200, "ground": ["grass"], "near": "any", "physics": "rooted", "actions": ["cut", "plant"], "gives": "wood"},
	{"id": "flower", "shape": "flower", "count": 1500, "ground": ["grass"], "near": "any", "physics": "bends", "actions": ["pick"], "gives": "petals"},
	{"id": "boulder", "shape": "rock", "count": 220, "ground": ["rock", "grass"], "near": "mountain", "physics": "rooted", "actions": ["mine"], "gives": "stone"},
	{"id": "pebble", "shape": "pebble", "count": 300, "ground": ["sand", "soil"], "near": "any", "physics": "loose", "actions": ["carry"], "gives": "pebble"},
	{"id": "sheep", "shape": "animal", "count": 18, "body": Color(0.95, 0.92, 0.85), "face": Color(0.2, 0.17, 0.15), "size": 1.0, "speed": 0.7, "physics": "walks"},
	{"id": "rabbit", "shape": "animal", "count": 24, "body": Color(0.6, 0.45, 0.32), "face": Color(0.7, 0.55, 0.4), "size": 0.45, "speed": 1.4, "physics": "walks"},
	{"id": "lake", "shape": "terrain", "physics": "water", "actions": ["swim", "drink", "fish"], "gives": "water"},
]
