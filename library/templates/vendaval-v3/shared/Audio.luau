--!strict
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")
local Audio = {}

-- Set only IDs owned by or explicitly shared with the staging experience.
local owned = {
	checkpoint = "", start = "", victory = "", fire = "", ice = "", storm = "", wind = "",
	wings = "", roar = "", launch = "", landing = "", music = "",
}
local fallback = {
	checkpoint = "rbxasset://sounds/volume_slider.ogg",
	start = "rbxasset://sounds/action_jump.mp3",
	launch = "rbxasset://sounds/action_jump.mp3",
	landing = "rbxasset://sounds/action_jump_land.mp3",
	roar = "rbxasset://sounds/impact_explosion_03.mp3",
	victory = "rbxasset://sounds/electronicpingshort.wav",
	fire = "rbxasset://sounds/impact_explosion_03.mp3",
	ice = "rbxasset://sounds/impact_water.mp3",
	storm = "rbxasset://sounds/impact_explosion_03.mp3",
	wind = "rbxasset://sounds/action_falling.ogg",
}

local function source(key: string): string?
	local configured = owned[key]
	if configured and string.match(configured, "^rbxassetid://%d+$") then return configured end
	return fallback[key]
end

local function create(key: string, volume: number, loops: boolean): Sound?
	local id = source(key)
	if not id then return nil end
	local sound = Instance.new("Sound")
	sound.Name = "V3_" .. key
	sound.SoundId = id
	sound.Volume = volume
	sound.Looped = loops
	sound.Parent = SoundService
	sound:Play()
	return sound
end

function Audio.pulse(key: string, volume: number?, speed: number?)
	local sound = create(key, volume or 0.35, false)
	if not sound then return end
	sound.PlaybackSpeed = speed or 1
	sound.Ended:Once(function() sound:Destroy() end)
	Debris:AddItem(sound, 10)
end

function Audio.loop(key: string, volume: number): Sound?
	return create(key, volume, true)
end

return Audio
