-- Wtaxi. Copyright (C) 2026 Toasteedo. License: GNU GPL version 3, see LICENSE.
-- The board as a picture. Each letter tile is two halves, so nine rows make a screen 17 wide and 18 tall.
-- It paints a portal when a summon lands, sends out a ripple when you ask, and glows under the mouse.
-- Never in combat, and never while /wtaxi calm is on.
local _, ns = ...

local FRAME = 1 / 30
local PORTAL_OPEN, PORTAL_FLASH, PORTAL_END = 0.35, 2.5, 5
local sin, cos, atan2, sqrt, min, max, exp = math.sin, math.cos, math.atan2, math.sqrt, math.min, math.max, math.exp

local ripples = {}
local portal -- { time, name, told }
local mouse = { x = 0, y = 0, power = 0 }
local clock = CreateFrame("Frame")
clock:Hide()

local function allowed()
	return ns.IsOpen() and not ns.fighting and not WtaxiDB.calm
end

local function smooth(from, to, x)
	x = max(0, min(1, (x - from) / (to - from)))
	return x * x * (3 - 2 * x)
end

-- the portal's colour at a spot, x and y from its middle
local function portalColor(x, y, t)
	local grow = smooth(0, PORTAL_OPEN + 0.5, t)
	local r = sqrt((x / 128) ^ 2 + (y / 112) ^ 2) / max(grow, 0.01)
	local swirl = 0.5 + 0.5 * sin(3 * atan2(y, x) + 7 * r - 6.5 * t)
	local body = 1 - smooth(0.85, 1.08, r)
	local rim = exp(-((r - 0.92) / 0.1) ^ 2) * grow
	local core = exp(-(r / 0.3) ^ 2)
	local light = body * (0.18 + 0.75 * swirl * swirl)
	-- the flash: a ring that leaves the middle as they arrive
	local since = t - PORTAL_FLASH
	local flash = since > 0 and exp(-(((sqrt(x * x + y * y) - since * 420) / 45) ^ 2)) * 0.6 or 0
	local fade = 1 - smooth(PORTAL_FLASH, PORTAL_FLASH + 0.9, t)
	return (light * 0.48 + rim * 0.62 + core * 0.7) * fade + flash,
		(light * 0.16 + rim * 0.4 + core * 0.55) * fade + flash * 0.85,
		(light * 0.85 + rim * 0.95 + core * 0.8) * fade + flash * 0.6
end

local function glow(x, y, now)
	local r, g, b = 0, 0, 0
	for _, ripple in ipairs(ripples) do
		local age = now - ripple.start
		local away = sqrt((x - ripple.x) ^ 2 + (y - ripple.y) ^ 2)
		local light = exp(-((away - age * 380) / 34) ^ 2) * (1 - age / ripple.life) * 0.55
		r, g, b = r + light * ripple.r, g + light * ripple.g, b + light * ripple.b
	end
	if mouse.power > 0.01 then
		local light = exp(-((x - mouse.x) ^ 2 + (y - mouse.y) ^ 2) / 2600) * mouse.power * 0.3
		r, g, b = r + light, g + light * 0.72, b + light * 0.3
	end
	return r, g, b
end

local TOP, BOTTOM = { 0.205, 0.18, 0.15 }, { 0.165, 0.145, 0.12 }
local function paintHalf(texture, base, dark, r, g, b)
	local mark = math.floor(dark * 20) + math.floor(r * 60) * 100 + math.floor(g * 60) * 10000 + math.floor(b * 60) * 1000000
	if texture.mark == mark then return end -- nothing you could see has changed
	texture.mark = mark
	texture:SetColorTexture(min(1, base[1] * dark + r), min(1, base[2] * dark + g), min(1, base[3] * dark + b))
end

local function rowCount()
	local count = 0
	for _, row in ipairs(ns.rows) do if row:IsShown() then count = count + 1 end end
	return count
end

local function paint(now)
	local middle = (rowCount() + 1) / 2
	for i, row in ipairs(ns.rows) do
		if row:IsShown() then
			for k, tile in ipairs(row.flap.tiles) do
				local x, y = (k - 9) * 17, (middle - i) * 29
				for half = 1, 2 do
					local spot = y + (half == 1 and 6 or -6)
					local r, g, b, dark
					if portal then
						r, g, b = portalColor(x, spot, portal.time)
						dark = 0.45 + 0.55 * smooth(PORTAL_FLASH + 0.6, PORTAL_FLASH + 1.6, portal.time)
					else
						r, g, b = glow(x, spot, now)
						dark = 1
					end
					paintHalf(half == 1 and tile.top or tile.bottom, half == 1 and TOP or BOTTOM, dark, r, g, b)
				end
			end
		end
	end
end

local function centred(text)
	return (" "):rep(math.floor((17 - #text) / 2)) .. text
end

local function endPortal()
	if not portal then return end
	portal = nil
	for _, row in ipairs(ns.rows) do row.flap:Release() end
end

function ns.StopShow()
	endPortal()
	wipe(ripples)
	mouse.power = 0
	if ns.rows[1] then paint(GetTime()) end
	clock:Hide()
end

-- Somebody came through.
function ns.Landed(name)
	if not allowed() then return end
	endPortal()
	portal = { time = 0, name = ns.First(name):upper():sub(1, 17) }
	for _, row in ipairs(ns.rows) do row.flap:Hold("") end
	clock:Show()
end

-- A ring of light from row i. Green goes with the green buttons.
function ns.Ripple(i)
	if not allowed() then return end
	ripples[#ripples + 1] = { x = 150, y = ((rowCount() + 1) / 2 - i) * 29, start = GetTime(), life = 1.1, r = 0.55, g = 0.95, b = 0.3 }
	clock:Show()
end

function ns.WakeShow()
	if allowed() then clock:Show() end
end

local function followMouse(elapsed)
	local first = ns.rows[1].flap
	local left, top = first:GetLeft(), first:GetTop()
	local over
	if left and top then
		local scale = first:GetEffectiveScale()
		local x, y = GetCursorPosition()
		x, y = x / scale - left - 8 * 17 - 8, (rowCount() - 1) / 2 * 29 + (y / scale - top) + 11
		over = x > -160 and x < 440 and y > -140 and y < 140
		if over then
			local ease = mouse.power > 0.05 and min(1, elapsed * 14) or 1 -- the light trails a little behind the hand
			mouse.x, mouse.y = mouse.x + (x - mouse.x) * ease, mouse.y + (y - mouse.y) * ease
		end
	end
	mouse.power = max(0, min(1, mouse.power + (over and elapsed * 5 or -elapsed * 3)))
	return over
end

local waited = 0
clock:SetScript("OnUpdate", function(self, elapsed)
	waited = waited + elapsed
	if waited < FRAME then return end
	elapsed, waited = waited, 0
	if not allowed() then return ns.StopShow() end
	local now = GetTime()
	for i = #ripples, 1, -1 do
		if now - ripples[i].start > ripples[i].life then table.remove(ripples, i) end
	end
	local over = followMouse(elapsed)
	if portal then
		portal.time = portal.time + elapsed
		if not portal.told and portal.time > PORTAL_FLASH + 0.15 then
			portal.told = true
			local middle = math.ceil(rowCount() / 2)
			ns.rows[middle - 1].flap:Hold(centred(portal.name))
			ns.rows[middle + 1].flap:Hold(centred("HAS LANDED"))
		end
		if portal.time > PORTAL_END then endPortal() end
	end
	paint(now)
	if not portal and not over and mouse.power == 0 and #ripples == 0 then self:Hide() end
end)

-- The strip: one line of the board on its own at the top of the screen, for news while the window is shut.
local strip
local function buildStrip()
	strip = CreateFrame("Frame", "WtaxiStrip", UIParent)
	strip:SetSize(560, 47)
	strip:SetPoint("TOP", 0, -120)
	strip:SetFrameStrata("HIGH")
	strip:Hide()
	local back = strip:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(0.075, 0.065, 0.055)
	strip.flap = ns.CreateFlap(strip, 17)
	strip.flap:SetPoint("LEFT", 12, 0)
	strip.note = ns.Label(strip, 14)
	strip.note:SetPoint("LEFT", 312, 0)
	strip.button = ns.Button(strip, 72, 25, "Whisper them to ask for this one", function()
		ns.Ask(strip.offer)
		strip:Hide()
	end)
	strip.button:SetPoint("RIGHT", -12, 0)
end

function ns.Strip(text, note, offer)
	if ns.fighting then return end
	if not strip then buildStrip() end
	strip.offer = offer
	strip.note:SetWidth(offer and 156 or 236)
	strip.note:SetText(note)
	strip.button:SetShown(offer ~= nil)
	if offer then ns.Paint(strip.button, "ASK", "go") end
	strip.flap:Replay(0)
	strip.flap:SetText(text)
	strip:Show()
	local turn = {}
	strip.turn = turn
	C_Timer.After(offer and 15 or 8, function()
		if strip.turn == turn then strip:Hide() end
	end)
end

-- Being summoned yourself: the strip welcomes you when you come out the other side.
local called
ns.On("CONFIRM_SUMMON", function() called = GetTime() end)
ns.On("CANCEL_SUMMON", function() called = nil end)
ns.On("ZONE_CHANGED_NEW_AREA", function()
	if not called or GetTime() - called > 150 then return end
	called = nil
	if not WtaxiDB.calm then ns.Strip((ns.Here() or ""):sub(1, 17), "You've arrived.") end
end)
