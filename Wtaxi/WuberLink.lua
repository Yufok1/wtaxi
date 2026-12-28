-- Wtaxi. Copyright (C) 2026 Toasteedo. License: GNU GPL version 3, see LICENSE.
-- Takes bookings from people who use the Wuber addon, through the public WuberAPI that Wuber
-- offers to other driver addons. Without Wuber installed, none of this does anything.
local _, ns = ...

local WAIT_EACH = 90 -- a rough number of seconds per customer, for the wait riders are shown

function ns.HasWuber()
	return type(WuberAPI) == "table" and type(WuberAPI.SetDriver) == "function" and (WuberAPI.version or 0) >= 2
end

local driver = { name = "Wtaxi" }
local attached = false

-- Wuber lists nobody below 50 silver, whatever price it is given.
local FLOOR = 5000
function ns.WuberPriceNote()
	if attached and WtaxiDB.price < FLOOR then
		return ("Wuber's lowest price is %s, so Wuber riders see and pay %s. Everyone else still gets %s."):format(ns.Money(FLOOR),
			ns.Money(FLOOR), ns.Money(WtaxiDB.price))
	end
end
function ns.TellFloor()
	if ns.WuberPriceNote() then ns.Print(ns.WuberPriceNote()) end
end

-- On duty with Wuber on, but Wuber isn't on its own network: riders can't see me.
function ns.WuberDown()
	return attached and ns.onDuty and WuberAPI.IsOnNetwork ~= nil and not WuberAPI.IsOnNetwork()
end

-- Riders may book at a price they saw a few minutes ago, so a raise doesn't turn them away.
local GRACE = 6 * 60
local prices = {} -- copper -> when it was last on offer
local function fair(price)
	for offered, at in pairs(prices) do
		if GetTime() - at > GRACE then prices[offered] = nil
		elseif price >= offered then return true end
	end
	return price >= WtaxiDB.price
end

-- Why I can't take a booking this minute, or nil. It clears by itself.
function ns.PausedWhy()
	if ns.fighting then return "in combat" end
	if UnitIsDeadOrGhost("player") then return "dead" end
	if IsInInstance() then return "in an instance" end
	local away = UnitIsAFK("player")
	if not (issecretvalue and issecretvalue(away)) and away then return "away" end
end

-- Everyone open on Wuber but me: name, dest, price, heard
function ns.WuberDrivers()
	local list = {}
	if not ns.HasWuber() or type(WuberAPI.Drivers) ~= "function" then return list end
	for _, other in ipairs(WuberAPI.Drivers() or {}) do
		if other.state == "open" and ns.Readable(other.name, other.dest) and other.dest ~= "" and type(other.price) == "number"
			and not ns.Same(other.name, ns.me) then
			list[#list + 1] = { name = other.name, dest = other.dest, price = other.price, heard = tonumber(other.heard) or GetTime() }
		end
	end
	return list
end

-- Wuber only listens for drivers while its own window is open and for two minutes after, so a
-- fresh login knows nobody. When the player looks at Departures, its window is opened by its own
-- command and hidden in the same frame: never drawn, but Wuber joins its channel and asks.
local LISTENS, RETRY = 120, 300
local askedAt, askedFor
function ns.AskWuber(visit)
	local command = type(SlashCmdList) == "table" and SlashCmdList.WUBER
	if type(command) ~= "function" or not ns.HasWuber() or attached and ns.onDuty or ns.demo or InCombatLockdown() then return end
	if type(WuberAPI.IsOnNetwork) ~= "function" or WuberAPI.IsOnNetwork() then return end
	if WuberFrame and WuberFrame:IsShown() then return end
	-- once for each look at the board, and again only if nobody is left on it
	local since = askedAt and GetTime() - askedAt or math.huge
	if since < LISTENS or askedFor == visit and (since < RETRY or #ns.WuberDrivers() > 0) then return end
	askedAt, askedFor = GetTime(), visit
	pcall(command, "")
	if WuberFrame and WuberFrame:IsShown() then WuberFrame:Hide() end
end

-- Just asked, and the answers may still be on their way.
function ns.AskingWuber() return askedAt ~= nil and GetTime() - askedAt < 20 end

-- What riders see of me. Nothing at all while I'm off duty.
local given -- the town I last told Wuber
function driver.beacon()
	if not ns.onDuty or ns.demo then return end
	given = ns.Town()
	prices[WtaxiDB.price] = GetTime()
	local waiting = ns.Waiting()
	local state = ns.PausedWhy() and "paused" or waiting >= WtaxiDB.limit and "busy" or "open"
	-- the town by name; where there is none, Wuber works out the place itself
	return { dest = given, price = WtaxiDB.price, state = state, queue = waiting, team = math.min((ns.helpers or 0) + 1, 3) }
end

-- Why this rider can't have a ride, in the words Wuber knows, or nil
local function refusal(name, dest, price)
	if not ns.onDuty or ns.demo then return "closed" end
	if ns.MarkOf(name) == "blocked" then return "blocked" end
	if ns.PausedWhy() then return "busy" end
	if ns.ServesPlace(dest) == false then return "closed" end -- they booked a place I've since left
	if ns.Waiting(name) >= WtaxiDB.limit then return "full" end
	if price and not fair(price) then return "price" end
end

local function checkPlace(name, dest)
	if ns.ServesPlace(dest) == nil then
		ns.Print(ns.Short(name) .. " booked " .. (ns.Readable(dest) and dest or "?") .. ". Check that's where you are.")
	end
end

-- Asking Wuber for a ride also whispers "WTB summon to Ratchet for 1g" from the same click. So a rider who was just
-- answered isn't answered again for the whisper, and one turned down as full can't come in by chat while it stays full.
local KEEP = 10 * 60
local booked, full = {}, {} -- name -> when
local function lately(list, name, within)
	for other, at in pairs(list) do
		if GetTime() - at > KEEP then list[other] = nil
		elseif GetTime() - at < within and ns.Same(other, name) then return true end
	end
	return false
end

function ns.TurnedAway(name) return lately(full, name, KEEP) and ns.Waiting(name) >= WtaxiDB.limit end

function driver.onRequest(ride)
	booked[ride.buyer] = GetTime()
	local why = refusal(ride.buyer, ride.dest, ride.price)
	if why then
		if why == "full" then full[ride.buyer] = GetTime() end
		return WuberAPI.Decline(ride.id, ride.buyer, why)
	end
	WuberAPI.Accept(ride.id, ride.buyer, (ns.Waiting(ride.buyer) + 1) * WAIT_EACH, ride.price)
	checkPlace(ride.buyer, ride.dest)
	ns.AddCustomer(ride.buyer, "Booked on Wuber, " .. ns.Money(ride.price), { id = ride.id, buyer = ride.buyer, price = ride.price })
end

-- Wuber's whisper with no booking beside it: a trial account, which can only whisper. Held to the same rules.
function ns.HearWuberWhisper(text, sender)
	if not attached or not ns.onDuty or not ns.Readable(text, sender) then return false end
	local dest, price = text:match("^WTB summon to (.-) for (.+)$")
	if not dest then return false end
	C_Timer.After(2, function()
		if lately(booked, sender, 30) then return end
		local copper = ns.ParsePrice(price)
		local why = refusal(sender, dest, copper)
		if why then
			if why == "full" then full[sender] = GetTime() end
			return
		end
		checkPlace(sender, dest)
		local customer = ns.AddCustomer(sender, text)
		if customer and copper and not customer.ride then customer.price = copper end
	end)
	return true
end

function driver.onCancel(id)
	for _, customer in ipairs(ns.queue) do
		if customer.ride and customer.ride.id == id then
			customer.ride = nil
			if customer.state == "here" then
				ns.Print(("%s ended their Wuber booking and still owes %s."):format(ns.Short(customer.name),
					ns.Money(customer.price - (customer.paid or 0))))
				return ns.Changed()
			elseif customer.summoned then
				ns.Print(ns.Short(customer.name) .. " cancelled on Wuber, but the summon has begun.")
				return ns.Changed()
			end
			ns.Print(ns.Short(customer.name) .. " cancelled their Wuber booking.")
			return ns.RemoveCustomer(customer)
		end
	end
end

-- My own listing as it came back from Wuber's channel: the very message riders get. Wuber never shows drivers their own.
local heard
local CURRENT = 6 * 60 -- seconds: Wuber repeats a listing that hasn't changed about every five minutes
local function hearMine(text)
	if text:match("^X~") then heard = nil return ns.Changed() end
	local dest, price, state = text:match("^D~%d+~([^~]*)~[^~]*~[^~]*~[^~]*~(%d+)~[^~]*~(%a+)")
	if not dest then return end
	-- Wuber sends its newest towns as their zone, beside my position, and riders' Wuber works the town out from that
	local town = given and ns.TownZone(given) == ns.PlaceKey(dest) and given
	heard = { dest = dest, town = town, price = tonumber(price), state = state, at = GetTime() }
	ns.Changed()
end

-- For the board: { dest, price, status, heard, text }, or nil when there is nothing to show.
function ns.MyListing()
	if not ns.isWarlock or ns.demo or not ns.HasWuber() or not (ns.onDuty or WtaxiDB.wuber) then return end
	local mine = { me = true, dest = ns.Here() or "?", price = attached and math.max(WtaxiDB.price, FLOOR) or WtaxiDB.price }
	if not ns.onDuty then
		mine.status, mine.text = "OFF DUTY", "You're off duty, so Wuber riders can't see you. Go on duty in My queue."
	elseif not attached then
		mine.status, mine.text = "WUBER OFF", "Wuber riders can't see you. Turn Wuber on in My queue."
	elseif ns.WuberDown() then
		mine.status, mine.text = "CONNECTING", "Wuber isn't connected to its network yet, so riders can't see you. It keeps trying."
	elseif not heard or GetTime() - heard.at > CURRENT then
		mine.status, mine.text = "SENDING", "Your listing hasn't been confirmed yet. This says LIVE once it has gone out to Wuber riders."
	else
		mine.dest, mine.price, mine.heard = heard.dest, heard.price, heard.at
		mine.status = heard.state == "open" and "LIVE" or heard.state == "busy" and "FULL" or "PAUSED"
		mine.live = mine.status == "LIVE"
		mine.text = (mine.live and "This is what Wuber riders see." or mine.status == "FULL" and "Riders see you, but your queue is full."
			or "Riders see you as paused" .. (ns.PausedWhy() and " because you're " .. ns.PausedWhy() or "") .. ".")
			.. (heard.town and (" Wuber sends %s as %s, with your exact spot."):format(heard.town, heard.dest) or "")
			.. " Wuber doesn't show you your own listing, so look here."
	end
	mine.text = mine.text .. " It is your place and price. The ad text only goes to chat."
	return mine
end

-- Wuber forgets its bookings on a /reload and after half an hour, and then doesn't pass a cancel on.
-- The rider's message still reaches this game, so it is read here. Only from the rider who made the booking.
ns.On("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
	if prefix ~= "WUBER" or not ns.Readable(text, sender) then return end
	if channel == "CHANNEL" then
		if attached and ns.me ~= "" and ns.Same(sender, ns.me) then hearMine(text) end
		return
	end
	local id = text:match("^C~%d+~(%w+)")
	if not id then return end
	for _, customer in ipairs(ns.queue) do
		if customer.ride and customer.ride.id == id and ns.Same(customer.name, sender) then return driver.onCancel(id) end
	end
end)

function driver.onRating(_, buyer, stars)
	ns.Print(ns.Short(buyer) .. " rated you " .. stars .. " out of 5 on Wuber.")
end

-- How the ride is going: invited, summoning, failed, arrived, paid
function ns.TellRider(customer, stage)
	local ride = customer.ride
	if not ride or not ns.HasWuber() then return end
	WuberAPI.Status(ride.id, ride.buyer, stage)
	if stage == "paid" then customer.ride = nil end
end

-- Everyone still waiting hears their place in line: when it changes, and once a minute so they know I'm still here.
local AGAIN = 60
function ns.TellPlaces()
	if not ns.HasWuber() then return end
	local place = 0
	for _, customer in ipairs(ns.queue) do
		if customer.state == "waiting" then
			place = place + 1
			local ride, now = customer.ride, GetTime()
			if ride and (ride.place ~= place or now - ride.toldAt >= AGAIN or ride.toldAt > now)
				and WuberAPI.Queue(ride.id, ride.buyer, place, place * WAIT_EACH) then
				ride.place, ride.toldAt = place, now
			end
		end
	end
end

-- Somebody is off the list, so their booking ends too. Reasons are Wuber's: busy, closed, blocked, invite, hold...
function ns.DropRide(customer, reason)
	if customer.ride and ns.HasWuber() then WuberAPI.Decline(customer.ride.id, customer.ride.buyer, reason or "busy") end
	customer.ride = nil
end

-- Off duty: Wuber riders still in line are told I'm closed. Anyone invited or in the group stays.
function ns.CloseWuber()
	local told = 0
	for i = #ns.queue, 1, -1 do
		local customer = ns.queue[i]
		if customer.ride and customer.state == "waiting" then
			ns.DropRide(customer, "closed")
			ns.RemoveCustomer(customer)
			told = told + 1
		end
	end
	if told > 0 then ns.Print(told == 1 and "1 Wuber rider was told you're closed." or told .. " Wuber riders were told you're closed.") end
end

-- My price or duty changed
function ns.WuberNews()
	if attached then WuberAPI.Beacon() end
end

-- Pausing, resuming, filling up and emptying all change what riders see, so they are told at once.
local shown, downAt, downSaid
local PATIENCE = 30 -- seconds Wuber may take to connect before it's worth a line in chat
function ns.WatchPause()
	local down = ns.WuberDown()
	downAt = down and (downAt or GetTime()) or nil
	if down and not downSaid and GetTime() - downAt >= PATIENCE then
		downSaid = true
		ns.Print("Wuber isn't connected to its network, so its riders can't see you yet. It keeps trying.")
	elseif not down and downSaid then
		downSaid = nil
		if ns.onDuty and attached then ns.Print("Connected to Wuber's network. Its riders can see you.") end
	end
	local state = (ns.onDuty and (ns.PausedWhy() or ns.Waiting() >= WtaxiDB.limit and "full" or "open") or "off") .. (down and " down" or "") .. (ns.Here() or "")
	if state ~= shown then
		shown = state
		ns.WuberNews()
		ns.Changed()
	end
end

function ns.SwitchWuber(on)
	if not ns.HasWuber() then return end
	if on and not attached and WuberAPI.Driving() == "provider" then
		ns.Print("Another addon is already taking Wuber bookings. Turn that off first.")
		on = false
	end
	WtaxiDB.wuber = on
	if on ~= attached then
		if not on then
			for _, customer in ipairs(ns.queue) do ns.DropRide(customer, "closed") end
		end
		attached = on
		WuberAPI.SetDriver(on and driver or nil)
		WuberAPI.Beacon()
	end
	ns.Changed()
end

ns.On("PLAYER_LOGIN", function()
	-- while the old Wlift is still loaded it holds the Wuber bookings; ours start after the /reload
	if ns.isWarlock and WtaxiDB.wuber and not ns.OldNameLoaded() then ns.SwitchWuber(true) end
end)

local RITUAL, SHARD = 698, 6265
local casting, before -- who the open portal is for, and the Soul Shards I had before the cast
local function shards() return C_Item and C_Item.GetItemCount and C_Item.GetItemCount(SHARD) end
local function mine(unit, spell) return unit == "player" and not (issecretvalue and issecretvalue(spell)) and spell == RITUAL end

ns.On("UNIT_SPELLCAST_START", function(unit, _, spell)
	if mine(unit, spell) then before = shards() end
end)
ns.On("UNIT_SPELLCAST_CHANNEL_START", function(unit, _, spell)
	if not mine(unit, spell) or not ns.selected then return end
	casting = ns.selected
	casting.summoned = true
	ns.TellRider(casting, "summoning")
end)
-- A finished summon uses up a Soul Shard. If they're all still there, it didn't go through.
ns.On("UNIT_SPELLCAST_CHANNEL_STOP", function(unit, _, spell)
	if not mine(unit, spell) or not casting then return end
	local customer, had = casting, before
	casting, before = nil, nil
	C_Timer.After(2, function()
		if casting == customer or customer.state ~= "group" or not had or shards() ~= had then return end
		customer.summoned = nil
		ns.Print("The summon for " .. ns.Short(customer.name) .. " didn't go through.")
		ns.TellRider(customer, "failed")
	end)
end)
