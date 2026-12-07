--!strict
local AssetService = game:GetService("AssetService")
local Collection = require(script.Parent.Collection)

local WingsArt = {}

export type WingsRig = {
	model: Model,
	pose: (animMode: string, phase: number, speedFrac: number?, baseCF: CFrame?) -> (),
	setWind: (rate: number) -> (),
	setVisible: (visible: boolean) -> (),
	destroy: () -> (),
}

type SegmentTemplate = {
	part: MeshPart,
	pivotOffset: Vector3, -- Vector from joint origin (0,0,0) to MeshPart bbox center
}

type PairTemplate = {
	arch: string,
	left: {root: SegmentTemplate, mid: SegmentTemplate, tip: SegmentTemplate},
	right: {root: SegmentTemplate, mid: SegmentTemplate, tip: SegmentTemplate},
}

local cache: {[string]: PairTemplate} = {}
local failed: {[string]: string} = {}

local ROOT_C0_L = CFrame.new(-0.34, 0.22, 0.14)
local ROOT_C0_R = CFrame.new(0.34, 0.22, 0.14)
local MID_C0_L = CFrame.new(-1.32, 0.34, 0.18)
local MID_C0_R = CFrame.new(1.32, 0.34, 0.18)
local TIP_C0_L = CFrame.new(-1.58, 0.18, 0.16)
local TIP_C0_R = CFrame.new(1.58, 0.18, 0.16)

local function resolveColors(styleKey: string, paletteKey: string?): (string, Color3, Color3, Enum.Material, number)
	local wingDef = Collection.wings[2]
	for _, w in Collection.wings do
		if w.key == styleKey then wingDef = w; break end
	end
	local primary = wingDef.primary
	local trim = wingDef.trim
	if paletteKey and paletteKey ~= "default" then
		for _, p in Collection.wingPalettes do
			if p.key == paletteKey and p.primary and p.trim then
				primary = p.primary
				trim = p.trim
				break
			end
		end
	end
	local arch = wingDef.arch or "draconic"
	local mat = if arch == "feathered" then Enum.Material.SmoothPlastic else Enum.Material.Leather
	local trans = wingDef.membraneTransparency or 0
	return arch, primary, trim, mat, trans
end

local function makeBuilder(signX: number)
	local editable = assert(AssetService:CreateEditableMesh(), "Memória de malha de asas indisponível")
	local minV = Vector3.new(1e9, 1e9, 1e9)
	local maxV = Vector3.new(-1e9, -1e9, -1e9)
	local colorIds: {[string]: number} = {}

	local function cId(col: Color3): number
		local r, g, b = math.round(col.R * 255), math.round(col.G * 255), math.round(col.B * 255)
		local k = r .. "_" .. g .. "_" .. b
		if not colorIds[k] then
			colorIds[k] = editable:AddColor(Color3.fromRGB(r, g, b), 1)
		end
		return colorIds[k]
	end

	local function vert(v: Vector3)
		local mv = Vector3.new(v.X * signX, v.Y, v.Z)
		minV = Vector3.new(math.min(minV.X, mv.X), math.min(minV.Y, mv.Y), math.min(minV.Z, mv.Z))
		maxV = Vector3.new(math.max(maxV.X, mv.X), math.max(maxV.Y, mv.Y), math.max(maxV.Z, mv.Z))
		return editable:AddVertex(mv)
	end

	local function tri(v1: Vector3, v2: Vector3, v3: Vector3, col: Color3)
		local a, b, c = vert(v1), vert(v2), vert(v3)
		local cid = cId(col)
		local f = if signX > 0 then editable:AddTriangle(a, b, c) else editable:AddTriangle(a, c, b)
		editable:SetFaceColors(f, {cid, cid, cid})
	end

	local function quad(v1: Vector3, v2: Vector3, v3: Vector3, v4: Vector3, col: Color3)
		tri(v1, v2, v3, col)
		tri(v1, v3, v4, col)
	end

	local function rib(p0: Vector3, p1: Vector3, r0: number, r1: number, col: Color3)
		local t0 = p0 + Vector3.new(0, r0, 0)
		local b0 = p0 + Vector3.new(0, -r0, 0)
		local f0 = p0 + Vector3.new(0, 0, -r0)
		local k0 = p0 + Vector3.new(0, 0, r0)
		local t1 = p1 + Vector3.new(0, r1, 0)
		local b1 = p1 + Vector3.new(0, -r1, 0)
		local f1 = p1 + Vector3.new(0, 0, -r1)
		local k1 = p1 + Vector3.new(0, 0, r1)
		quad(t0, f0, f1, t1, col)
		quad(f0, b0, b1, f1, col)
		quad(b0, k0, k1, b1, col)
		quad(k0, t0, t1, k1, col)
	end

	local function blade(base: Vector3, tip: Vector3, widthBase: number, camber: number, colBase: Color3, colTip: Color3)
		local dir = (tip - base)
		local perp = Vector3.new(-dir.Z, 0.25, dir.X)
		if perp.Magnitude < 0.01 then perp = Vector3.zAxis else perp = perp.Unit end
		local mid = base:Lerp(tip, 0.54) + Vector3.new(0, camber, 0)
		local bL = base - perp * (widthBase * 0.46)
		local bR = base + perp * (widthBase * 0.54)
		local mL = mid - perp * (widthBase * 0.42)
		local mR = mid + perp * (widthBase * 0.52)
		quad(bL, bR, mR, mL, colBase)
		tri(mL, mR, tip, colTip)
		local spineMid = mid + Vector3.new(0, 0.045, 0)
		tri(base, bR, spineMid, colBase:Lerp(Color3.new(1, 1, 1), 0.14))
		tri(spineMid, tip, mR, colTip:Lerp(Color3.new(1, 1, 1), 0.1))
	end

	local function finish(mat: Enum.Material, trans: number): SegmentTemplate
		local center = (minV + maxV) * 0.5
		local status, content = AssetService:CreateDataModelContentAsync(Content.fromObject(editable))
		editable:Destroy()
		assert(status == Enum.CreateContentResult.Success, "Falha ao converter malha da asa: " .. tostring(status))
		local part = AssetService:CreateMeshPartAsync(content, {CollisionFidelity = Enum.CollisionFidelity.Box})
		part.Material = mat
		part.Transparency = trans
		part.Color = Color3.new(1, 1, 1)
		part.DoubleSided = true
		part.CastShadow = true
		part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
		return {part = part, pivotOffset = center}
	end

	return {tri = tri, quad = quad, rib = rib, blade = blade, finish = finish}
end

local function buildSegment(arch: string, seg: string, signX: number, primary: Color3, trim: Color3, mat: Enum.Material, trans: number): SegmentTemplate
	local b = makeBuilder(signX)
	local hi = primary:Lerp(Color3.new(1, 1, 1), 0.18)
	local lo = primary:Lerp(Color3.new(0, 0, 0), 0.22)
	local boneHi = trim:Lerp(Color3.new(1, 1, 1), 0.15)
	if arch == "feathered" then
		if seg == "root" then
			b.rib(Vector3.new(0, 0, 0), Vector3.new(1.34, 0.36, 0.18), 0.11, 0.085, boneHi)
			for i = 0, 4 do
				local t = i / 4
				local p0 = Vector3.new(0.14 + t * 1.12, 0.06 + t * 0.28, 0.08 + t * 0.1)
				local p1 = Vector3.new(0.08 + t * 1.25, -0.78 + t * 0.14, 0.56 + (1 - t) * 0.28)
				b.blade(p0, p1, 0.42, 0.09, hi, primary)
			end
		elseif seg == "mid" then
			b.rib(Vector3.new(0, 0, 0), Vector3.new(1.58, 0.18, 0.16), 0.085, 0.065, trim)
			for i = 0, 5 do
				local t = i / 5
				local p0 = Vector3.new(0.08 + t * 1.44, 0.02 + t * 0.16, 0.04 + t * 0.12)
				local p1 = Vector3.new(0.16 + t * 1.56, -0.96 - t * 0.12, 0.84 + t * 0.18)
				b.blade(p0, p1, 0.44, 0.11, primary, lo)
			end
		else
			b.rib(Vector3.new(0, 0, 0), Vector3.new(1.42, -0.14, 0.34), 0.06, 0.03, trim)
			for i = 0, 5 do
				local t = i / 5
				local rootAt = Vector3.new(0.08 + t * 0.92, -0.02 - t * 0.08, 0.05 + t * 0.22)
				local tipAt = Vector3.new(1.05 + t * 1.32, -0.72 + (0.5 - t) * 0.34, 0.58 + (1 - t) * 0.72)
				b.blade(rootAt, tipAt, 0.36, 0.08, hi, lo)
			end
		end
	else
		-- Draconic wing with curved arched bone spars, dorsal thumb claw & scalloped curved membrane
		if seg == "root" then
			local j0, j1 = Vector3.new(0, 0, 0), Vector3.new(1.34, 0.36, 0.18)
			b.rib(j0, j1, 0.12, 0.09, trim)
			b.rib(Vector3.new(0.24, -0.08, 0.08), Vector3.new(0.18, -0.92, 0.74), 0.055, 0.025, boneHi)
			local m0, m1 = Vector3.new(0.08, -0.02, 0.04), Vector3.new(1.32, 0.32, 0.18)
			local c0 = Vector3.new(0.68, 0.18, 0.22)
			local e0, eM, e1 = Vector3.new(0.12, -0.92, 0.78), Vector3.new(0.72, -0.78, 0.62), Vector3.new(1.26, -0.82, 0.78)
			b.quad(m0, c0, eM, e0, primary)
			b.quad(c0, m1, e1, eM, lo)
		elseif seg == "mid" then
			local j0, j1 = Vector3.new(0, 0, 0), Vector3.new(1.58, 0.18, 0.16)
			b.rib(j0, j1, 0.095, 0.075, trim)
			b.rib(j1, Vector3.new(1.66, 0.44, -0.08), 0.07, 0.02, boneHi) -- curved wing claw
			b.rib(Vector3.new(0.78, 0.08, 0.09), Vector3.new(0.74, -0.98, 0.92), 0.045, 0.02, trim)
			local c0 = Vector3.new(0.78, 0.14, 0.20)
			local b0, bM, b1 = Vector3.new(0.02, -0.96, 0.78), Vector3.new(0.74, -0.98, 0.92), Vector3.new(1.48, -0.94, 0.94)
			b.quad(Vector3.zero, c0, bM, b0, primary)
			b.quad(c0, j1, b1, bM, lo)
		else
			local j0, j1 = Vector3.new(0, 0, 0), Vector3.new(1.88, -0.14, 0.42)
			b.rib(j0, j1, 0.075, 0.025, trim)
			local strutA = Vector3.new(1.42, -0.68, 0.88)
			local strutB = Vector3.new(0.92, -0.96, 1.04)
			b.rib(Vector3.new(0.18, 0, 0.08), strutB, 0.045, 0.016, trim)
			b.rib(Vector3.new(0.75, -0.04, 0.2), strutA, 0.04, 0.015, trim)
			local b0 = Vector3.new(0.02, -1.04, 0.86)
			local cA = Vector3.new(0.68, -0.02, 0.24)
			b.quad(Vector3.zero, cA, strutB, b0, primary)
			b.quad(cA, Vector3.new(1.32, -0.08, 0.34), strutA, strutB, hi)
			b.tri(Vector3.new(1.32, -0.08, 0.34), j1, strutA, lo)
		end
	end
	return b.finish(mat, trans)
end

local function getPairTemplate(styleKey: string, paletteKey: string?): (PairTemplate?, string?)
	local arch, primary, trim, mat, trans = resolveColors(styleKey, paletteKey)
	local pHex = primary:ToHex()
	local tHex = trim:ToHex()
	local key = string.format("%s:%s:%s:%.2f", arch, pHex, tHex, trans)
	if cache[key] then return cache[key], nil end
	if failed[key] then return nil, failed[key] end
	local ok, result = pcall(function(): PairTemplate
		return {
			arch = arch,
			left = {
				root = buildSegment(arch, "root", -1, primary, trim, mat, trans),
				mid = buildSegment(arch, "mid", -1, primary, trim, mat, trans),
				tip = buildSegment(arch, "tip", -1, primary, trim, mat, trans),
			},
			right = {
				root = buildSegment(arch, "root", 1, primary, trim, mat, trans),
				mid = buildSegment(arch, "mid", 1, primary, trim, mat, trans),
				tip = buildSegment(arch, "tip", 1, primary, trim, mat, trans),
			},
		}
	end)
	if ok then
		cache[key] = result
		return result, nil
	end
	failed[key] = tostring(result)
	return nil, failed[key]
end

local function targetJointAngles(animMode: string, phase: number, speedFrac: number): (CFrame, CFrame, CFrame)
	local s = math.clamp(speedFrac, 0, 1)
	if animMode == "rest" then
		local breathe = math.sin(phase * 1.9) * 0.04
		return CFrame.Angles(0.08, -0.96, -0.34 + breathe),
			CFrame.Angles(0, -0.62, 0.42),
			CFrame.Angles(0, -0.44, 0.32)
	elseif animMode == "climb" then
		local r = math.sin(phase) * 0.56
		local m = math.sin(phase - 0.55) * 0.48
		local t = math.sin(phase - 1.1) * 0.62
		return CFrame.Angles(-0.12, -0.18, r + 0.14),
			CFrame.Angles(0, -0.12, m - 0.06),
			CFrame.Angles(0, -0.14, t)
	elseif animMode == "dive" then
		local flutter = math.sin(phase * 1.8) * 0.04
		return CFrame.Angles(0.24, -0.78, -0.16 + flutter),
			CFrame.Angles(0, -0.52, -0.14),
			CFrame.Angles(0, -0.48, -0.18)
	elseif animMode == "land" then
		local flare = math.sin(phase * 1.4) * 0.14
		return CFrame.Angles(-0.34, 0.18, 0.32 + flare),
			CFrame.Angles(-0.1, 0.08, 0.22 + flare),
			CFrame.Angles(0, 0.05, 0.16)
	end
	-- "glide": sweeping extension with subtle tip wave scaled by speed
	local wave = math.sin(phase * 0.85) * (0.06 + 0.08 * s)
	return CFrame.Angles(-0.04, -0.22 - 0.12 * s, 0.12 + wave * 0.4),
		CFrame.Angles(0, -0.10, -0.06 + wave * 0.7),
		CFrame.Angles(0, -0.12 - 0.08 * s, -0.08 + wave * 1.2)
end

local function mirrorAngle(cf: CFrame): CFrame
	local rx, ry, rz = cf:ToEulerAnglesXYZ()
	return CFrame.Angles(rx, -ry, -rz)
end

function WingsArt.create(parent: Instance, styleKey: string, paletteKey: string?, attachTorso: BasePart?, scaleArg: number?): (WingsRig?, string?)
	if styleKey == "none" then return nil, "Sem asas" end
	local tpl, err = getPairTemplate(styleKey, paletteKey)
	if not tpl then
		warn("Asas 3D V3 indisponíveis: " .. styleKey .. " · " .. tostring(err))
		return nil, err
	end
	local scale = scaleArg or 1
	local model = Instance.new("Model")
	model.Name = "ConclavePlayerWings"
	model:SetAttribute("V3WingStyle", styleKey)
	model:SetAttribute("V3WingPalette", paletteKey or "default")
	model:SetAttribute("V3WingArch", tpl.arch)

	local rigged = attachTorso ~= nil
	local hub = Instance.new("Part")
	hub.Name = "WingHub"
	hub.Size = Vector3.new(0.45, 0.65, 0.24) * scale
	hub.Color = Color3.fromRGB(48, 52, 66)
	hub.Material = Enum.Material.Metal
	hub.Massless = true
	hub.Anchored = not rigged
	hub.CanCollide, hub.CanTouch, hub.CanQuery = false, false, false
	hub.Parent = model

	if attachTorso then
		hub.CFrame = attachTorso.CFrame * CFrame.new(0, 0.18 * scale, 0.56 * scale)
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1, weld.Parent = attachTorso, hub, hub
	end

	local function spawnSeg(name: string, segTpl: SegmentTemplate): (MeshPart, Vector3)
		local part = segTpl.part:Clone()
		part.Name = name
		if scale ~= 1 then part.Size = segTpl.part.Size * scale end
		part.Massless = true
		part.Anchored = not rigged
		part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
		part.Parent = model
		return part, segTpl.pivotOffset * scale
	end

	local rootL, offRL = spawnSeg("WingRootL", tpl.left.root)
	local midL, offML = spawnSeg("WingMidL", tpl.left.mid)
	local tipL, offTL = spawnSeg("WingTipL", tpl.left.tip)
	local rootR, offRR = spawnSeg("WingRootR", tpl.right.root)
	local midR, offMR = spawnSeg("WingMidR", tpl.right.mid)
	local tipR, offTR = spawnSeg("WingTipR", tpl.right.tip)

	local joints: {rootL: Motor6D, midL: Motor6D, tipL: Motor6D, rootR: Motor6D, midR: Motor6D, tipR: Motor6D}? = nil
	if rigged then
		local function link(name: string, p0: BasePart, p1: BasePart, c0: CFrame, pivotOff: Vector3): Motor6D
			local m = Instance.new("Motor6D")
			m.Name = name
			m.Part0, m.Part1 = p0, p1
			m.C0 = c0
			m.C1 = CFrame.new(-pivotOff)
			m.Parent = p0
			return m
		end
		joints = {
			rootL = link("WingRootLJoint", hub, rootL, CFrame.new(ROOT_C0_L.Position * scale), offRL),
			midL = link("WingMidLJoint", rootL, midL, CFrame.new(MID_C0_L.Position * scale - offRL), offML),
			tipL = link("WingTipLJoint", midL, tipL, CFrame.new(TIP_C0_L.Position * scale - offML), offTL),
			rootR = link("WingRootRJoint", hub, rootR, CFrame.new(ROOT_C0_R.Position * scale), offRR),
			midR = link("WingMidRJoint", rootR, midR, CFrame.new(MID_C0_R.Position * scale - offRR), offMR),
			tipR = link("WingTipRJoint", midR, tipR, CFrame.new(TIP_C0_R.Position * scale - offMR), offTR),
		}
	end

	local trails: {Trail} = {}
	local _, primaryColor, trimColor = resolveColors(styleKey, paletteKey)
	for _, tipSpec in {{part = tipL, off = offTL, dir = -1}, {part = tipR, off = offTR, dir = 1}} do
		local a, b = Instance.new("Attachment"), Instance.new("Attachment")
		a.Position = Vector3.new(tipSpec.dir * 1.45 * scale, 0, 0.35 * scale) - tipSpec.off
		b.Position = Vector3.new(tipSpec.dir * 1.65 * scale, -0.25 * scale, 0.55 * scale) - tipSpec.off
		a.Parent, b.Parent = tipSpec.part, tipSpec.part
		local tr = Instance.new("Trail")
		tr.Attachment0, tr.Attachment1 = a, b
		tr.Color = ColorSequence.new(trimColor, primaryColor)
		tr.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.52), NumberSequenceKeypoint.new(1, 1)})
		tr.Lifetime = 0.28
		tr.MinLength = 0.14
		tr.LightEmission = 0.35
		tr.Enabled = false
		tr.Parent = tipSpec.part
		table.insert(trails, tr)
	end

	model.Parent = parent

	local curRoot, curMid, curTip = CFrame.identity, CFrame.identity, CFrame.identity
	local initialized = false

	local function pose(animMode: string, phase: number, speedFrac: number?, baseCF: CFrame?)
		local tRoot, tMid, tTip = targetJointAngles(animMode, phase, speedFrac or 0)
		if not initialized then
			initialized = true
			curRoot, curMid, curTip = tRoot, tMid, tTip
		else
			curRoot = curRoot:Lerp(tRoot, 0.24)
			curMid = curMid:Lerp(tMid, 0.26)
			curTip = curTip:Lerp(tTip, 0.28)
		end
		if joints then
			joints.rootL.Transform = curRoot
			joints.midL.Transform = curMid
			joints.tipL.Transform = curTip
			joints.rootR.Transform = mirrorAngle(curRoot)
			joints.midR.Transform = mirrorAngle(curMid)
			joints.tipR.Transform = mirrorAngle(curTip)
		elseif baseCF then
			hub.CFrame = baseCF
			local jRL = baseCF * CFrame.new(ROOT_C0_L.Position * scale) * curRoot
			local jML = jRL * CFrame.new(MID_C0_L.Position * scale) * curMid
			local jTL = jML * CFrame.new(TIP_C0_L.Position * scale) * curTip
			rootL.CFrame = jRL * CFrame.new(offRL)
			midL.CFrame = jML * CFrame.new(offML)
			tipL.CFrame = jTL * CFrame.new(offTL)

			local jRR = baseCF * CFrame.new(ROOT_C0_R.Position * scale) * mirrorAngle(curRoot)
			local jMR = jRR * CFrame.new(MID_C0_R.Position * scale) * mirrorAngle(curMid)
			local jTR = jMR * CFrame.new(TIP_C0_R.Position * scale) * mirrorAngle(curTip)
			rootR.CFrame = jRR * CFrame.new(offRR)
			midR.CFrame = jMR * CFrame.new(offMR)
			tipR.CFrame = jTR * CFrame.new(offTR)
		end
	end

	local function setWind(rate: number)
		local on = rate > 0.08
		for _, tr in trails do
			tr.Enabled = on
			tr.Lifetime = 0.18 + math.clamp(rate, 0, 1) * 0.22
		end
	end

	local function setVisible(visible: boolean)
		local alpha = if visible then 0 else 1
		for _, desc in model:GetDescendants() do
			if desc:IsA("BasePart") then desc.LocalTransparencyModifier = alpha end
		end
	end

	local function destroy()
		model:Destroy()
	end

	pose("rest", 0, 0, if rigged then nil else CFrame.identity)
	return {model = model, pose = pose, setWind = setWind, setVisible = setVisible, destroy = destroy}, nil
end

return WingsArt
