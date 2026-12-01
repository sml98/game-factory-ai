--!strict
local Collection = {}
Collection.order = {"fire", "ice", "storm"}
Collection.dragons = {
	fire = {name = "Ignivar", title = "Brasa ancestral", color = Color3.fromRGB(238, 111, 65), detail = "Correntes quentes e ataques de fogo"},
	ice = {name = "Nevárion", title = "Vigia da geada", color = Color3.fromRGB(121, 210, 232), detail = "Proteção e controle de espaço"},
	storm = {name = "Vorak", title = "Filho da tormenta", color = Color3.fromRGB(174, 154, 251), detail = "Descargas e aceleração"},
}
Collection.temperaments = {"Sereno", "Ousado", "Curioso"}
Collection.saddles = {
	{key = "couro", label = "Couro de sela", cost = 0, color = Color3.fromRGB(75, 42, 39)},
	{key = "bronze", label = "Bronze real", cost = 25, color = Color3.fromRGB(173, 113, 64)},
	{key = "prata", label = "Prata do Conclave", cost = 55, color = Color3.fromRGB(140, 162, 172)},
}
Collection.loadout = {
	fire = {
		{key = "fireball", label = "Bola de fogo", icon = "boom_bomb", kind = "shot", cooldown = 8, energy = 19, strength = 1.05},
		{key = "fireboost", label = "Impulso flamejante", icon = "rocket_rush", kind = "boost", cooldown = 10, energy = 28, strength = 1.15},
		{key = "fireaura", label = "Aura térmica", icon = "golden_wings", kind = "aura", cooldown = 12, energy = 24, strength = 0.95},
	},
	ice = {
		{key = "iceshot", label = "Projétil congelante", icon = "frost_shot", kind = "shot", cooldown = 9, energy = 19, strength = 1.25},
		{key = "iceward", label = "Escudo glacial", icon = "bubble_guard", kind = "ward", cooldown = 11, energy = 25, strength = 2.35},
		{key = "iceburst", label = "Rajada de gelo", icon = "orbit_missiles", kind = "aura", cooldown = 12, energy = 24, strength = 1.2},
	},
	storm = {
		{key = "stormshot", label = "Descarga elétrica", icon = "storm_bolt", kind = "shot", cooldown = 8, energy = 19, strength = 0.9},
		{key = "stormboost", label = "Impulso elétrico", icon = "spring", kind = "boost", cooldown = 10, energy = 28, strength = 1.28},
		{key = "stormward", label = "Campo de energia", icon = "orbit_missiles", kind = "ward", cooldown = 11, energy = 25, strength = 2.1},
	},
}
return Collection
