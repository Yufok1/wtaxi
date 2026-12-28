-- Wtaxi. Copyright (C) 2026 Toasteedo. License: GNU GPL version 3, see LICENSE.
-- One line of split-flap letters, like an old station board. The letters flip when a screen is fresh
-- (Replay, then SetText). Every other change, such as scrolling or a new ad, is simply there.
local _, ns = ...

local TILE_W, TILE_H, HALF, GAP = 16, 23, 11, 1
local ORDER = " ABCDEFGHIJKLMNOPQRSTUVWXYZ"
local FAST, SLOW = 0.05, 0.12 -- seconds for one flip: quick at first, slower as it settles

local flipping = {}
local clock = CreateFrame("Frame")
clock:Hide()

-- The letter that shows with some flips still to go: the ones before it in the alphabet, as on a real board.
local function letterBefore(want, left)
	local at = want ~= "" and ORDER:find(want, 1, true)
	if left == 0 or not at then return want end
	local letter = ORDER:sub((at - 1 - left) % #ORDER + 1, (at - 1 - left) % #ORDER + 1)
	return letter == " " and "" or letter
end

local function rest(tile)
	tile.left = nil
	tile.leaf:Hide()
	tile.letter:SetText(tile.want)
end

local function nextFlip(tile)
	tile.left = tile.left - 1
	tile.at = 0
	tile.long = FAST + (SLOW - FAST) * (1 - tile.left / tile.flips) ^ 2
	tile.letter:SetText(letterBefore(tile.want, tile.left))
	tile.leaf:Show()
end

-- The leaf falls: it uncovers the top half of the new letter, then drops over the bottom half and is gone.
local function moveLeaf(tile)
	local fall = tile.at / tile.long
	local low = fall >= 0.5
	if tile.low ~= low then
		tile.low = low
		if low then tile.leaf:SetColorTexture(0.12, 0.105, 0.085) else tile.leaf:SetColorTexture(0.29, 0.255, 0.21) end
	end
	if low then
		tile.leaf:SetPoint("TOPLEFT", tile.x, -HALF - 1)
		tile.leaf:SetHeight(math.max(0.5, HALF * (2 - 2 * fall)))
	else
		tile.leaf:SetPoint("TOPLEFT", tile.x, -HALF * 2 * fall)
		tile.leaf:SetHeight(math.max(0.5, HALF * (1 - 2 * fall)))
	end
end

clock:SetScript("OnUpdate", function(self, elapsed)
	elapsed = math.min(elapsed, 0.05) -- a slow frame after loading shouldn't skip the whole thing
	for flap in pairs(flipping) do
		local busy
		for _, tile in ipairs(flap.tiles) do
			if tile.left then
				busy = true
				if tile.wait > 0 then
					tile.wait = tile.wait - elapsed
					if tile.wait <= 0 then nextFlip(tile) moveLeaf(tile) end
				else
					tile.at = tile.at + elapsed
					if tile.at < tile.long then
						moveLeaf(tile)
					elseif tile.left > 0 then
						nextFlip(tile)
						moveLeaf(tile)
					else
						rest(tile)
					end
				end
			end
		end
		if not busy then flipping[flap] = nil end
	end
	if not next(flipping) then self:Hide() end
end)

local function setText(flap, text)
	text = text:upper()
	if flap.held then flap.after = text return end
	if flap.text == text and not flap.fresh then return end
	local flip = flap.fresh and not WtaxiDB.calm
	flap.text = text
	local letters = {} -- whole characters, so accented names stay in one piece
	for letter in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do letters[#letters + 1] = letter end
	for i, tile in ipairs(flap.tiles) do
		tile.want = letters[i] ~= " " and letters[i] or ""
		if flip then
			tile.flips = tile.want == "" and 1 or 4 + i % 3
			tile.left, tile.wait = tile.flips, flap.fresh + 0.01 + i * 0.022
			tile.letter:SetText("")
			tile.leaf:Hide()
		else
			rest(tile)
		end
	end
	flap.fresh = nil
	flipping[flap] = flip or nil
	if flip then clock:Show() end
end

-- The next text flips in, starting after delay seconds.
local function replay(flap, delay)
	if not flap.held then flap.fresh = delay end
end

-- Shows this text and nothing else until Release; what the board wants meanwhile waits its turn.
local function hold(flap, text)
	local after = flap.held and flap.after or flap.text
	flap.held = nil
	if text ~= "" then flap.fresh = 0 end
	setText(flap, text)
	flap.held, flap.after = true, after
end

local function release(flap)
	if not flap.held then return end
	flap.held = nil
	setText(flap, flap.after or "")
end

function ns.CreateFlap(parent, count)
	local flap = CreateFrame("Frame", nil, parent)
	flap:SetSize(count * (TILE_W + GAP), TILE_H)
	flap.tiles = {}
	for i = 1, count do
		local x = (i - 1) * (TILE_W + GAP)
		local function piece(layer, y, h, ...)
			local texture = flap:CreateTexture(nil, layer)
			texture:SetPoint("TOPLEFT", x, y)
			texture:SetSize(TILE_W, h)
			texture:SetColorTexture(...)
			return texture
		end
		local letter = flap:CreateFontString(nil, "ARTWORK")
		letter:SetFont("Fonts\\ARIALN.TTF", 18, "")
		letter:SetPoint("CENTER", flap, "TOPLEFT", x + TILE_W / 2, -TILE_H / 2)
		letter:SetTextColor(0.96, 0.75, 0.32)
		flap.tiles[i] = {
			x = x, want = "", letter = letter,
			top = piece("BACKGROUND", 0, HALF, 0.205, 0.18, 0.15),
			bottom = piece("BACKGROUND", -HALF - 1, HALF, 0.165, 0.145, 0.12),
			leaf = piece("OVERLAY", 0, HALF, 0.29, 0.255, 0.21),
		}
		flap.tiles[i].leaf:Hide()
		piece("BORDER", 0, 1, 1, 0.95, 0.85, 0.09) -- light on the top edge
		piece("OVERLAY", -HALF, 1, 0.06, 0.05, 0.045, 0.55) -- the split
	end
	flap.SetText, flap.Hold, flap.Release, flap.Replay = setText, hold, release, replay
	return flap
end
