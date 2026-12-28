-- Wtaxi. Copyright (C) 2026 Toasteedo. License: GNU GPL version 3, see LICENSE.
-- The departures board: summon offers heard in chat, newest first.
local _, ns = ...

local KEEP = 15 * 60 -- seconds an ad stays up after it was last heard
local offers = {} -- "seller\nplace" -> offer

function ns.HearOffer(text, sender)
	local list = ns.ParseOffer(text)
	if not list or ns.MarkOf(sender) == "blocked" then return end
	local before = {}
	-- A seller's new ad replaces the old one: a place they dropped is no longer on sale.
	for key, offer in pairs(offers) do
		if offer.seller == sender then before[offer.place], offers[key] = true, nil end
	end
	for _, offer in ipairs(list) do
		offers[sender .. "\n" .. offer.place] = {
			seller = sender, place = offer.place, price = offer.price, portal = offer.portal, text = text, heard = GetTime(),
		}
		if WtaxiDB.watch[offer.place] and not before[offer.place] then ns.Spotted(offers[sender .. "\n" .. offer.place]) end
	end
	ns.Changed()
end

-- Somebody is selling a place the player is watching for.
function ns.Spotted(offer)
	ns.Print(("%s has a %s to %s, %s."):format(ns.Short(offer.seller), offer.portal and "portal" or "summon", offer.place,
		offer.price and ns.Money(offer.price) or "price not said"))
	ns.Ping()
	if not ns.IsOpen() then
		ns.Strip(offer.place, ns.Short(offer.seller) .. (offer.price and ", " .. ns.Money(offer.price) or ""), offer)
	end
end

function ns.PlaceOf(text) return ns.ALIAS[table.concat(ns.Words(text), " ")] end

function ns.ToggleWatch(place)
	WtaxiDB.watch[place] = not WtaxiDB.watch[place] or nil
	ns.Print(WtaxiDB.watch[place] and "Watching for " .. place .. ". You'll hear about it, even with the board shut."
		or "No longer watching for " .. place .. ".")
	ns.Changed()
end

local asked = {} -- seller -> { place, time }

function ns.Asked(offer)
	local ask = asked[offer.seller]
	return ask and ask.place == offer.place and GetTime() - ask.time < 60
end

function ns.Ask(offer)
	if ns.Asked(offer) then return end
	asked[offer.seller] = { place = offer.place, time = GetTime(), price = offer.price }
	ns.Send("Hi! Could I get a " .. (offer.portal and "portal" or "summon") .. " to " .. (offer.label or offer.place) .. " please?", "WHISPER", offer.seller)
	ns.Changed()
end

-- Trading with somebody I asked: a reminder of the price they had advertised.
ns.On("TRADE_SHOW", function()
	local name = ns.UnitFull("NPC")
	for seller, ask in pairs(asked) do
		if name and ns.Same(seller, name) and ask.price and GetTime() - ask.time < 1800 then
			ns.Print(("%s advertised %s at %s."):format(ns.Short(seller), ask.place, ns.Money(ask.price)))
		end
	end
end)

-- Warlocks open for business on Wuber. A copy a second or two old is fine.
local wuber, wuberAt = {}, -10
function ns.WuberOffers()
	if GetTime() - wuberAt < 1.5 then return wuber end
	wuberAt = GetTime()
	local known, first = {}, not ns.wuberHeard
	for _, offer in ipairs(wuber) do known[offer.seller .. "\n" .. offer.place] = true end
	wuber = {}
	for _, driver in ipairs(ns.WuberDrivers()) do
		local offer = {
			seller = driver.name, place = ns.PlaceOf(driver.dest) or driver.dest, label = driver.dest, price = driver.price,
			heard = driver.heard, wuber = true,
			text = "Listed on Wuber. Asking here sends them a whisper. To book it in Wuber instead, type /wuber.",
		}
		wuber[#wuber + 1] = offer
		if WtaxiDB.watch[offer.place] and not first and not known[offer.seller .. "\n" .. offer.place]
			and ns.MarkOf(offer.seller) ~= "blocked" then ns.Spotted(offer) end
	end
	ns.wuberHeard = true
	return wuber
end

function ns.Offers(filter)
	local list, now = {}, GetTime()
	local words = filter and table.concat(ns.Words(filter), " ") or ""
	local place = ns.ALIAS[words]
	local function matches(offer)
		return words == "" or offer.place == place
			or table.concat(ns.Words(offer.label or offer.place), " "):find(words, 1, true)
			or offer.seller:lower():find(words, 1, true)
	end
	local live = ns.WuberOffers()
	for key, offer in pairs(offers) do
		local double -- the same Warlock and place on Wuber is the fresher word
		for _, other in ipairs(live) do
			if other.place == offer.place and ns.Same(other.seller, offer.seller) then double = true end
		end
		if now - offer.heard > KEEP or ns.MarkOf(offer.seller) == "blocked" then
			offers[key] = nil
		elseif not double and matches(offer) then
			list[#list + 1] = offer
		end
	end
	for _, offer in ipairs(live) do
		if ns.MarkOf(offer.seller) ~= "blocked" and matches(offer) then list[#list + 1] = offer end
	end
	table.sort(list, function(a, b)
		local liked, other = ns.MarkOf(a.seller) == "favourite", ns.MarkOf(b.seller) == "favourite"
		if liked ~= other then return liked end
		-- Wuber listings sit between new and older chat ads, cheapest first
		local ageA, ageB = a.wuber and 90 or now - a.heard, b.wuber and 90 or now - b.heard
		if ageA ~= ageB then return ageA < ageB end
		if a.wuber and b.wuber and a.price ~= b.price then return a.price < b.price end
		if a.seller ~= b.seller then return a.seller < b.seller end
		return a.place < b.place
	end)
	return list
end

local function heard(text, sender)
	if ns.Readable(text, sender) and not ns.Same(sender, ns.me) then
		ns.HearOffer(text, sender)
		if not ns.HearHelper(text, sender) then ns.HearBuyer(text, sender) end
	end
end
for _, event in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_YELL", "CHAT_MSG_SAY", "CHAT_MSG_GUILD" }) do
	ns.On(event, heard)
end
