--!strict
local Players = game:GetService("Players")
local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "CityHud"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local card = Instance.new("Frame")
card.Position = UDim2.new(0, 12, 0, 12)
card.Size = UDim2.new(0.86, 0, 0, 116)
card.BackgroundColor3 = Color3.fromRGB(23, 27, 43)
card.Parent = gui
local maxWidth = Instance.new("UISizeConstraint")
maxWidth.MaxSize = Vector2.new(355, 116)
maxWidth.Parent = card
local corner = Instance.new("UICorner")
corner.Parent = card

local function label(y: number, h: number, size: number, color: Color3): TextLabel
	local item = Instance.new("TextLabel")
	item.Position = UDim2.new(0, 12, 0, y)
	item.Size = UDim2.new(1, -24, 0, h)
	item.BackgroundTransparency = 1
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.TextColor3 = color
	item.TextWrapped = true
	item.TextSize = size
	item.Font = Enum.Font.GothamMedium
	item.Parent = card
	return item
end

label(8, 24, 18, Color3.fromRGB(231, 231, 252)).Text = "Animal Evolution City"
local stats = label(35, 20, 14, Color3.fromRGB(137, 240, 213))
local inventory = label(57, 25, 13, Color3.fromRGB(210, 205, 255))
local status = label(84, 26, 12, Color3.fromRGB(192, 200, 227))

local styles = { solar = "Coroa Solar", mint = "Tiara Menta", orbit = "Halo Órbita" }
local function render()
	stats.Text = string.format("Moedas %d   XP %d   Evolução %d   Jardim aos 6 XP", player:GetAttribute("CityCoins") or 0, player:GetAttribute("CityXP") or 0, player:GetAttribute("CityStage") or 1)
	local owned = {}
	for _, key in {"solar", "mint", "orbit"} do
		if player:GetAttribute("CityOwns_" .. key) then
			table.insert(owned, styles[key] .. (if player:GetAttribute("CityEquipped") == key then " ✓" else ""))
		end
	end
	inventory.Text = "Acessórios: " .. (if #owned == 0 then "nenhum" else table.concat(owned, " · "))
	status.Text = tostring(player:GetAttribute("CityStatus") or "Carregando progresso")
end

for _, attribute in {"CityCoins", "CityXP", "CityStage", "CityEquipped", "CityStatus", "CityOwns_solar", "CityOwns_mint", "CityOwns_orbit"} do
	player:GetAttributeChangedSignal(attribute):Connect(render)
end
render()
