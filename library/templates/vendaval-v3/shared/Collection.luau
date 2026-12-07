--!strict
local Collection = {}
Collection.order = {"fire", "ice", "storm"}
Collection.dragons = {
	fire = {name = "Ignivar", title = "Brasa ancestral", color = Color3.fromRGB(238, 111, 65), detail = "Correntes quentes e ataques de fogo"},
	ice = {name = "Nevárion", title = "Vigia da geada", color = Color3.fromRGB(121, 210, 232), detail = "Proteção e controle de espaço"},
	storm = {name = "Vorak", title = "Filho da tormenta", color = Color3.fromRGB(174, 154, 251), detail = "Descargas e aceleração"},
}
Collection.temperaments = {"Sereno", "Ousado", "Curioso"}
Collection.seatOffsets = {fire = Vector3.new(0, 3.0, 0.72), ice = Vector3.new(0, 1.58, 0.35), storm = Vector3.new(0, 1.65, 0.51)}
Collection.flightSeatOffsets = {fire = Vector3.new(0, 5.45, -1.35), ice = Vector3.new(0, 1.75, 0.25), storm = Vector3.new(0, 1.85, 0.45)}
Collection.skins = {
	{key = "original", label = "Original", cost = 0, color = Color3.new(1, 1, 1)},
	{key = "crepusculo", label = "Crepúsculo", cost = 0, color = Color3.fromRGB(183, 173, 249)},
	{key = "aurora", label = "Aurora", cost = 30, color = Color3.fromRGB(146, 233, 194)},
}
Collection.outfits = {
	{key = "original", label = "Meu avatar", color = Color3.fromRGB(239, 224, 196)},
	{key = "ember", label = "Lenço Brasa", color = Color3.fromRGB(174, 82, 56)},
	{key = "tide", label = "Lenço Maré", color = Color3.fromRGB(57, 131, 142)},
}
Collection.powerDetails = {
	fireball = "Dispara brasas à frente e desacelera o rival atingido.",
	fireboost = "Consome energia para uma arrancada em chamas.",
	fireaura = "Uma onda de calor desacelera rivais próximos.",
	iceshot = "Lança gelo à frente e desacelera o alvo.",
	iceward = "Cria uma barreira temporária contra impactos rivais.",
	iceburst = "Uma rajada de gelo desacelera quem estiver por perto.",
	stormshot = "Dispara uma descarga que desacelera o alvo.",
	stormboost = "Dá uma arrancada curta com energia elétrica.",
	stormward = "Um campo temporário protege contra impactos rivais.",
}
function Collection.riderFrame(species: string, mount: CFrame, airborne: boolean?): CFrame
	local offset = if airborne then (Collection.flightSeatOffsets[species] or Collection.seatOffsets[species]) else Collection.seatOffsets[species]
	return mount * CFrame.new(offset + Vector3.new(0, 1.52, 0.06))
end
Collection.eggs = {
	{key = "fire_egg", species = "fire", label = "Ovo de Brasa", petName = "Ignivar Filhote", cost = 0, color = Color3.fromRGB(242, 114, 58), accent = Color3.fromRGB(255, 198, 92)},
	{key = "ice_egg", species = "ice", label = "Ovo Glacial", petName = "Nevárion Filhote", cost = 25, color = Color3.fromRGB(108, 212, 238), accent = Color3.fromRGB(214, 248, 255)},
	{key = "storm_egg", species = "storm", label = "Ovo da Tormenta", petName = "Vorak Filhote", cost = 40, color = Color3.fromRGB(168, 138, 252), accent = Color3.fromRGB(224, 210, 255)},
}
Collection.wings = {
	{key = "none", label = "Sem asas", arch = "none", cost = 0, primary = Color3.fromRGB(90, 96, 112), trim = Color3.fromRGB(180, 150, 100), detail = "Guarda suas asas pessoais."},
	{key = "ember_wings", label = "Asas de Brasa", arch = "draconic", cost = 0, primary = Color3.fromRGB(196, 62, 38), trim = Color3.fromRGB(238, 174, 82), detail = "Membrana dracônica curva em carmesim e ouro."},
	{key = "frost_wings", label = "Asas de Geada", arch = "feathered", cost = 20, primary = Color3.fromRGB(122, 206, 238), trim = Color3.fromRGB(224, 246, 255), detail = "Penas glaciais sobrepostas com acabamento prateado."},
	{key = "storm_wings", label = "Asas da Tormenta", arch = "draconic", cost = 35, primary = Color3.fromRGB(118, 86, 214), trim = Color3.fromRGB(196, 176, 255), membraneTransparency = 0.16, detail = "Membrana dracônica translúcida carregada de raios."},
	{key = "celestial_wings", label = "Asas do Alvorecer", arch = "feathered", cost = 50, passKey = "celestial_wings", primary = Color3.fromRGB(232, 214, 176), trim = Color3.fromRGB(214, 162, 74), detail = "Penas nobres em marfim com hastes douradas."},
	{key = "obsidian_wings", label = "Asas Reais", arch = "draconic", cost = 65, passKey = "obsidian_wings", primary = Color3.fromRGB(36, 40, 56), trim = Color3.fromRGB(228, 182, 92), detail = "Asas dracônicas de obsidiana e ouro do Conclave."},
}
Collection.wingPalettes = {
	{key = "default", label = "Padrão", cost = 0},
	{key = "twilight", label = "Crepúsculo", cost = 15, primary = Color3.fromRGB(108, 92, 186), trim = Color3.fromRGB(232, 188, 118)},
	{key = "dawn", label = "Aurora", cost = 20, primary = Color3.fromRGB(76, 188, 152), trim = Color3.fromRGB(238, 224, 156)},
	{key = "obsidian", label = "Obsidiana", cost = 25, primary = Color3.fromRGB(32, 36, 48), trim = Color3.fromRGB(238, 146, 72)},
	{key = "sapphire", label = "Safira", cost = 30, primary = Color3.fromRGB(58, 132, 214), trim = Color3.fromRGB(204, 236, 255)},
}
Collection.wingUpgrades = {
	{level = 1, label = "Nível 1 · Base", cost = 0, speed = 42, climb = 28, dive = 56, glideSink = 1.6, gain = "Voo inicial no santuário"},
	{level = 2, label = "Nível 2 · Corrente", cost = 30, speed = 52, climb = 34, dive = 66, glideSink = 1.1, gain = "+10 vel · +6 subida · -31% queda"},
	{level = 3, label = "Nível 3 · Vendaval", cost = 65, speed = 62, climb = 40, dive = 76, glideSink = 0.7, gain = "+20 vel · +12 subida · -56% queda"},
	{level = 4, label = "Nível 4 · Soberano", cost = 110, speed = 74, climb = 46, dive = 88, glideSink = 0.35, gain = "+32 vel · +18 subida · planagem longa"},
}
Collection.saddles = {
	{key = "couro", label = "Couro de sela", cost = 0, color = Color3.fromRGB(75, 42, 39)},
	{key = "bronze", label = "Bronze real", cost = 25, color = Color3.fromRGB(173, 113, 64)},
	{key = "prata", label = "Prata do Conclave", cost = 55, color = Color3.fromRGB(140, 162, 172)},
}
Collection.loadout = {
	fire = {
		{key = "fireball", label = "Bola de fogo", icon = "fire_orb", kind = "shot", cooldown = 8, energy = 19, strength = 1.05},
		{key = "fireboost", label = "Impulso flamejante", icon = "flame_surge", kind = "boost", cooldown = 10, energy = 28, strength = 1.15},
		{key = "fireaura", label = "Aura térmica", icon = "golden_wings", kind = "aura", cooldown = 12, energy = 24, strength = 0.95},
	},
	ice = {
		{key = "iceshot", label = "Projétil congelante", icon = "frost_shot", kind = "shot", cooldown = 9, energy = 19, strength = 1.25},
		{key = "iceward", label = "Escudo glacial", icon = "bubble_guard", kind = "ward", cooldown = 11, energy = 25, strength = 2.35},
		{key = "iceburst", label = "Rajada de gelo", icon = "frost_nova", kind = "aura", cooldown = 12, energy = 24, strength = 1.2},
	},
	storm = {
		{key = "stormshot", label = "Descarga elétrica", icon = "storm_bolt", kind = "shot", cooldown = 8, energy = 19, strength = 0.9},
		{key = "stormboost", label = "Impulso elétrico", icon = "volt_surge", kind = "boost", cooldown = 10, energy = 28, strength = 1.28},
		{key = "stormward", label = "Campo de energia", icon = "storm_ward", kind = "ward", cooldown = 11, energy = 25, strength = 2.1},
	},
}
return Collection
