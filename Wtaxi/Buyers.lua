-- Wtaxi. Copyright (C) 2026 Toasteedo. License: GNU GPL version 3, see LICENSE.
-- People asking for a summon in public chat, shown under the queue while on duty.
-- Nobody is whispered until the Warlock clicks OFFER, and then once.
local _, ns = ...

local KEEP = 5 * 60 -- how long a request stays up
local REPLY = 10 * 60 -- how long an answer to our offer counts, and before we may offer again
local leads, offered = {}, {} -- offered: name -> when
ns.leads = leads

local function here()
	return ns.PlaceOf(GetRealZoneText() or "")
end

-- A place we aren't at is no use to them. Dungeons count from the zone their door is in.
local function reachable(place)
	if not place then return true end
	local mine = here()
	if place == mine then return true end
	for _, zone in ipairs(ns.DOORS[place] or {}) do
		if zone == mine then return true end
	end
	return false
end

function ns.PlaceKey(text) return (table.concat(ns.Words(text or ""), " "):gsub("^the ", "")) end
function ns.TownZone(town) return ns.TOWNS[ns.PlaceKey(town)] end

-- Is this place where I'm standing? true, false, or nil when I can't tell (a place or a language I don't know).
function ns.ServesPlace(dest)
	local key = ns.PlaceKey
	local want, zone, town = key(dest), key(GetRealZoneText()), key(ns.Town() or GetSubZoneText())
	if want == zone or want == town then return true end
	local mine = here()
	if ns.TOWNS[want] and (mine or ns.TOWNS[town]) then
		if ns.TOWNS[town] then return false end -- I'm in another town
		return ns.TOWNS[want] == zone
	end
	local place = ns.PlaceOf(dest)
	if place and mine then return reachable(place) end
end

function ns.DropLead(name)
	for i = #leads, 1, -1 do
		if ns.Same(leads[i].name, name) then table.remove(leads, i) end
	end
end

function ns.WasOffered(name)
	for other, at in pairs(offered) do
		if GetTime() - at > REPLY then offered[other] = nil
		elseif ns.Same(other, name) then return true end
	end
	return false
end

function ns.TidyLeads()
	for i = #leads, 1, -1 do
		if GetTime() - leads[i].heard > KEEP then table.remove(leads, i) end
	end
end

function ns.HearBuyer(text, sender)
	if not ns.onDuty or not ns.isWarlock or ns.MarkOf(sender) == "blocked" then return end
	local buyer = ns.ParseBuyer(text)
	if not buyer or not reachable(buyer.place) then return end
	for _, customer in ipairs(ns.queue) do
		if ns.Same(customer.name, sender) then return end
	end
	local new = true
	for _, lead in ipairs(leads) do
		if ns.Same(lead.name, sender) then new = false end
	end
	ns.DropLead(sender)
	leads[#leads + 1] = { name = sender, text = text, heard = GetTime(), state = ns.WasOffered(sender) and "offered" or "asking" }
	if new then ns.Ping() end
	ns.Changed()
end

function ns.Offer(lead)
	if lead.state ~= "asking" then return end
	lead.state, lead.heard = "offered", GetTime()
	offered[lead.name] = GetTime()
	ns.Send(("Hi! I can summon you to %s for %s. Whisper me inv if you'd like it."):format(ns.Here() or "me",
		ns.Money(WtaxiDB.price)), "WHISPER", lead.name)
	ns.Changed()
end

-- Helpers: the ritual needs two people beside the Warlock to click the portal.
local LOOK = 10 * 60 -- how long answers to our post count
local GAP = 60
local lookedAt

function ns.LookWait() return lookedAt and math.max(0, math.ceil(GAP - (GetTime() - lookedAt))) or 0 end

function ns.LookForHelpers(count, channel)
	if ns.LookWait() > 0 or not channel then return end
	lookedAt = GetTime()
	ns.Send(("LF %d %s for summons in %s. Whisper me click for an invite."):format(count, count == 1 and "clicker" or "clickers",
		ns.Here() or "?"), "CHANNEL", channel.id)
	ns.Changed()
end

-- True when the line was somebody offering to click.
function ns.HearHelper(text, sender, whispered)
	if not ns.isWarlock or not ns.Readable(text, sender) or ns.MarkOf(sender) == "blocked" then return false end
	local looking = lookedAt and GetTime() - lookedAt < LOOK
	if whispered then
		if not looking or ns.WasOffered(sender) or not ns.IsHelper(text, true) then return false end
	elseif not (looking or ns.onDuty) or (ns.helpers or 0) >= 2 or not ns.IsHelper(text) then
		return false
	end
	ns.DropLead(sender)
	table.insert(leads, 1, { name = sender, text = text, heard = GetTime(), state = "helper" })
	ns.Ping()
	ns.Changed()
	return true
end
