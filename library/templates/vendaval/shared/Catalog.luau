--!strict
local Catalog = {}

Catalog.styles = {
	{id = "serpentino", label = "Serpentino"},
	{id = "colosso", label = "Colosso"},
	{id = "asa-larga", label = "Asa-Larga"},
}
Catalog.personalities = {
	{id = "ousado", label = "Ousado"},
	{id = "curioso", label = "Curioso"},
	{id = "sereno", label = "Sereno"},
	{id = "exibido", label = "Exibido"},
}
Catalog.colors = {
	{id = "indigo", label = "Índigo", rgb = {88, 93, 191}},
	{id = "jade", label = "Jade", rgb = {51, 174, 146}},
	{id = "rosa", label = "Rosa", rgb = {227, 115, 170}},
	{id = "ouro", label = "Ouro", rgb = {245, 178, 84}},
	{id = "marfim", label = "Marfim", rgb = {229, 231, 241}},
	{id = "grafite", label = "Grafite", rgb = {49, 50, 74}},
	{id = "ceu", label = "Azul-céu", rgb = {101, 197, 242}},
}

export type Item = { id: string, label: string, slot: string, cost: number, detail: string, grants: {string}? }
Catalog.items = {
	{id = "rasante", label = "Rasante", slot = "skill", cost = 0, detail = "Acelera mais ao mergulhar."},
	{id = "corrente", label = "Leitura do Vento", slot = "skill", cost = 65, detail = "Sobe mais rápido quando já está no alto."},
	{id = "firme", label = "Planagem Firme", slot = "skill", cost = 65, detail = "Entra em curvas com mais controle."},
	{id = "brasa", label = "Arrancada de Brasa", slot = "power", cost = 0, detail = "Impulso à frente com curvas mais abertas."},
	{id = "nuvem", label = "Passo de Nuvem", slot = "power", cost = 85, detail = "Desloca o dragão para o lado indicado."},
	{id = "vendaval", label = "Sopro de Vendaval", slot = "power", cost = 85, detail = "Ganha altura em troca de velocidade."},
	{id = "escamas-lisas", label = "Escamas lisas", slot = "skin", cost = 0, detail = "Sua combinação de cores em escamas lisas."},
	{id = "aurora", label = "Escamas de Aurora", slot = "skin", cost = 60, detail = "Listras luminosas ao longo do dorso."},
	{id = "obsidiana", label = "Escamas de Obsidiana", slot = "skin", cost = 65, detail = "Placas escuras com veios da cor secundária."},
	{id = "tempestade", label = "Escamas de Tempestade", slot = "skin", cost = -1, detail = "Conquista ao atingir 1.100 pontos na ranqueada."},
	{id = "chifres-classicos", label = "Chifres clássicos", slot = "horns", cost = 0, detail = "Par de chifres curtos."},
	{id = "chifres-coroa", label = "Chifres Coroa", slot = "horns", cost = 35, detail = "Chifres altos com uma segunda ponta."},
	{id = "asas-classicas", label = "Asas clássicas", slot = "wings", cost = 0, detail = "Membranas de voo angulares."},
	{id = "asas-prisma", label = "Asas Prisma", slot = "wings", cost = 45, detail = "Membranas longas e translúcidas."},
	{id = "cauda-classica", label = "Cauda clássica", slot = "tail", cost = 0, detail = "Cauda afunilada."},
	{id = "cauda-meteoro", label = "Cauda Meteoro", slot = "tail", cost = 35, detail = "Pluma de cristais na ponta da cauda."},
	{id = "rastro-natural", label = "Rastro sutil", slot = "trail", cost = 0, detail = "Um traço discreto da sua cor secundária."},
	{id = "rastro-brasa", label = "Rastro de Brasas", slot = "trail", cost = 45, detail = "Faixa de luz cor de fogo."},
	{id = "rastro-nevoa", label = "Rastro de Névoa", slot = "trail", cost = -1, detail = "Conquista ao terminar uma ranqueada passando por uma rota baixa."},
	{id = "kit-obsidiana", label = "Kit Obsidiana", slot = "kit", cost = 150, detail = "Escamas de Obsidiana, Chifres Coroa, Rastro de Brasas e Passo de Nuvem.", grants = {"obsidiana", "chifres-coroa", "rastro-brasa", "nuvem"}},
} :: {Item}

Catalog.byId = {} :: {[string]: Item}
Catalog.defaults = {} :: {[string]: string}
for _, item in Catalog.items do
	Catalog.byId[item.id] = item
	if item.cost == 0 then Catalog.defaults[item.slot] = item.id end
end

Catalog.palette = {} :: {[string]: {number}}
for _, color in Catalog.colors do Catalog.palette[color.id] = color.rgb end
Catalog.presetNames = {"Faísca", "Trovão", "Nimbo", "Pimenta", "Atlas", "Lume"}

return Catalog
