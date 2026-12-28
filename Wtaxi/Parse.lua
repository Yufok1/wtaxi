-- Wtaxi. Copyright (C) 2026 Toasteedo. License: GNU GPL version 3, see LICENSE.
-- Turns a line of chat into summon offers. Plain functions, no game calls.
local _, ns = ...

-- Drops colour codes and links (keeping a link's words), lower-cases, and splits into words.
-- A decimal point inside a number survives, so "1.5g" stays one word.
function ns.Words(text)
	text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", "")
	text = text:gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", " "):gsub("|A.-|a", " ")
	-- "IF" is Ironforge only when shouted; "if" is just a word
	text = text:gsub("%f[%w]IF%f[%W]", "ironforge")
	text = text:lower():gsub("(%d)[%.,](%d)", "%1\1%2"):gsub("[%p%c]", function(c)
		return c == "\1" and "\1" or " "
	end):gsub("\1", ".")
	local words = {}
	for word in text:gmatch("%S+") do words[#words + 1] = word end
	return words
end

local COIN = { g = 10000, gold = 10000, s = 100, silver = 100 }

-- "2g" "50s" "1g50s" "1g50" or "2 gold" at words[i]: copper, and how many words it used
local function priceAt(words, i)
	local word, following = words[i], words[i + 1]
	local gold, silver = word:match("^(%d+)g(%d+)s?$")
	if gold then return gold * 10000 + silver * 100, 1 end
	local amount, unit = word:match("^(%d+%.?%d*)(%a+)$")
	if amount and COIN[unit] then
		local copper, used = tonumber(amount) * COIN[unit], 1
		local extra = COIN[unit] == 10000 and following and following:match("^(%d+)s$")
		if extra then copper, used = copper + extra * 100, 2 end
		return math.floor(copper + 0.5), used
	end
	if word:match("^%d+%.?%d*$") and (following == "gold" or following == "silver" or following == "g") then
		return math.floor(tonumber(word) * COIN[following] + 0.5), 2
	end
end

-- What somebody typed in a price box: "2g", "1g 50s", or a bare number of gold.
function ns.ParsePrice(text)
	local words = ns.Words(text)
	if not words[1] then return end
	local price = priceAt(words, 1) or (tonumber(words[1]) and math.floor(tonumber(words[1]) * 10000 + 0.5))
	return price and price > 0 and price or nil
end

-- Places and prices in the order they were written.
local function scan(words)
	local found, i = {}, 1
	while i <= #words do
		local step
		for size = math.min(ns.ALIAS_WORDS, #words - i + 1), 1, -1 do
			local place = ns.ALIAS[table.concat(words, " ", i, i + size - 1)]
			if place then
				found[#found + 1] = { place = place }
				step = size
				break
			end
		end
		if not step then
			local price, used = priceAt(words, i)
			if price and price > 0 then
				found[#found + 1] = { price = price }
				step = used
			end
		end
		i = i + (step or 1)
	end
	return found
end

local SUMMON = { summon = true, summons = true, summoning = true, summ = true, summs = true, sum = true, sums = true }
local PORTAL = { portal = true, portals = true, port = true, ports = true }
local WANTS = { lf = true, need = true, needs = true, buying = true, anyone = true, any = true, looking = true, want = true }
local SELLS = { wts = true, selling = true, sell = true, offering = true, cheap = true, available = true }

local function has(words, set)
	for _, word in ipairs(words) do
		if set[word] then return true end
	end
	return false
end

-- A list of { place, price, portal } (price may be nil), or nil when the line is no offer.
-- portal: a Mage selling a portal rather than a Warlock selling a summon.
function ns.ParseOffer(text)
	local words = ns.Words(text)
	local portal = not has(words, SUMMON)
	if portal and not has(words, PORTAL) then return end
	local sells = has(words, SELLS)
	local found = scan(words)
	local anyPrice
	for _, item in ipairs(found) do anyPrice = anyPrice or item.price end
	if has(words, { wtb = true }) or not (sells or anyPrice) then return end
	-- "need a summon", "anyone selling summons?"
	if has(words, WANTS) and (not sells or (text:find("?", 1, true) and not anyPrice)) then return end

	local offers, seen = {}, {}
	for i, item in ipairs(found) do
		if item.place and not seen[item.place] then
			seen[item.place] = true
			local price
			for j = i + 1, #found do -- "BRD 2g", or the shared price in "BRD, UBRS 2g"
				if found[j].price then price = found[j].price break end
			end
			for j = i - 1, 1, -1 do -- "2g summons to BRD"
				if price then break end
				price = found[j].price
			end
			offers[#offers + 1] = { place = item.place, price = price, portal = portal }
		end
	end
	return #offers > 0 and offers or nil
end

-- Somebody in public chat who wants a summon: { place, price }, either may be nil. Otherwise nil.
-- The summon has to come right after the wanting, or "need tank, can summon" would count.
local WANTING = { wtb = true, lf = true, need = true, buying = true, want = true, looking = true, anyone = true, pay = true, paying = true }
local GROUPS = { tank = true, healer = true, heals = true, heal = true, dps = true, lfm = true, clicker = true, clickers = true,
	helper = true, helpers = true, lock = true, warlock = true, group = true }
local REACH = 3
function ns.ParseBuyer(text)
	local words = ns.Words(text)
	local wanted, near
	for i, word in ipairs(words) do
		if GROUPS[word] or word:match("^lf%d+m?$") or word == "wts" then return end
		if WANTING[word] then wanted = i end
		if SUMMON[word] and wanted and i - wanted <= REACH then near = true end
	end
	if not near then return end
	local buyer = {}
	for _, item in ipairs(scan(words)) do
		buyer.place, buyer.price = buyer.place or item.place, buyer.price or item.price
	end
	return buyer
end

-- Somebody offering to click portals, in public chat or in answer to our post.
local CLICK = { click = true, clicker = true, clickers = true, clicking = true }
function ns.IsHelper(text, answering)
	local words = ns.Words(text)
	if has(words, { no = true, ["not"] = true, wts = true }) then return false end
	if answering then
		return has(words, CLICK) or has(words, { help = true, helper = true }) or not has(words, SUMMON) and ns.IsYes(text)
	end
	return has(words, CLICK) and has(words, { can = true, available = true, ill = true, offering = true, lfw = true, free = true, work = true })
		and not has(words, { need = true, lfm = true, lf1 = true, lf2 = true, lf1m = true, lf2m = true, who = true, anyone = true, someone = true })
end

local YES = { yes = true, yeah = true, yep = true, ok = true, okay = true, sure = true, pls = true, please = true, ty = true, y = true }
-- An answer to an offer we whispered
function ns.IsYes(text)
	local words = ns.Words(text)
	return not has(words, { no = true, nah = true, nvm = true, ["not"] = true }) and (has(words, YES) or ns.IsRequest(text))
end

local ASKS = { inv = true, invite = true, ["123"] = true, lift = true, port = true }

-- Is this whisper someone asking a Warlock for a summon?
function ns.IsRequest(text)
	local words = ns.Words(text)
	return has(words, SUMMON) or has(words, ASKS)
end

function ns.Money(copper)
	local gold, silver = math.floor(copper / 10000), math.floor(copper % 10000 / 100)
	if gold == 0 then return silver .. "s" end
	return silver > 0 and (gold .. "g " .. silver .. "s") or (gold .. "g")
end
