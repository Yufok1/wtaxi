-- Wtaxi. Copyright (C) 2026 Toasteedo. License: GNU GPL version 3, see LICENSE.
-- The Warlock's side: who asked, where they have got to, and what they paid.
local _, ns = ...

local queue = {} -- in the order they asked
ns.queue, ns.earned, ns.helpers = queue, 0, 0

local function find(name)
	for i, customer in ipairs(queue) do
		if ns.Same(customer.name, name) then return customer, i end
	end
end

function ns.AddCustomer(name, text, ride)
	if ns.MarkOf(name) == "blocked" then return end
	local customer = find(name)
	if customer then
		customer.text = text
		if customer.state == "paid" then customer.state, customer.paid, customer.price, customer.summoned = "waiting", nil, nil, nil end -- back for another
	else
		customer = { name = name, text = text, state = "waiting" }
		queue[#queue + 1] = customer
		ns.DropLead(name)
		ns.Ping()
	end
	customer.ride = ride or customer.ride
	customer.price = ride and ride.price or customer.price or WtaxiDB.price
	ns.UpdateGroup()
	return customer
end

function ns.RemoveCustomer(customer)
	for i, other in ipairs(queue) do
		if other == customer then table.remove(queue, i) break end
	end
	if ns.selected == customer then ns.selected = nil end
	ns.UpdateGroup()
end

-- How many are still to be summoned, not counting this name
function ns.Waiting(besides)
	local count = 0
	for _, customer in ipairs(queue) do
		if customer.state ~= "paid" and customer.state ~= "here" and not (besides and ns.Same(customer.name, besides)) then count = count + 1 end
	end
	return count
end

local ANSWER = 120 -- seconds to take an invite
local AWAY = 60 -- seconds to come back after leaving the group: they may have been disconnected
local DONE = 60 -- seconds a paid customer stays on the list

-- Off the list, with word to their Wuber if they booked there
local function clear(customer, why, reason)
	ns.Print(ns.Short(customer.name) .. " " .. why)
	ns.DropRide(customer, reason)
	ns.RemoveCustomer(customer)
end

-- Sends a group invite, or says why it can't.
function ns.SendInvite(name)
	if GetNumGroupMembers() > 0 and not UnitIsGroupLeader("player") then
		return ns.Print("Only the group leader can invite.")
	elseif GetNumGroupMembers() >= 5 and not IsInRaid() then
		return ns.Print("Your group is full.")
	end
	local invite = C_PartyInfo and C_PartyInfo.InviteUnit or InviteUnit
	if not ns.demo then invite(name) end
	return true
end

function ns.Invite(customer)
	if not ns.SendInvite(customer.name) then return end
	customer.by = GetTime() + ANSWER
	customer.state = "invited"
	ns.TellRider(customer, "invited")
	ns.Changed()
end

-- unit -> name, for everyone in the group but me
local function groupUnits()
	local units, prefix, count = {}, "party", GetNumGroupMembers() - 1
	if IsInRaid() then prefix, count = "raid", GetNumGroupMembers() end
	for i = 1, count do
		local unit = prefix .. i
		local name = ns.UnitFull(unit)
		if name and not UnitIsUnit(unit, "player") then units[unit] = name end
	end
	return units
end

-- waiting -> invited -> group (joined, still far away) -> here -> paid
local settled = 0
function ns.UpdateGroup()
	if GetTime() < settled then return end -- just logged in: the group isn't readable yet
	local units, helpers = groupUnits(), 0
	for _, customer in ipairs(queue) do
		local unit
		for candidate, name in pairs(units) do
			if ns.Same(name, customer.name) then unit = candidate end
		end
		customer.unit = unit
		if customer.state ~= "paid" then
			if unit then
				local state = UnitIsVisible(unit) and "here" or "group"
				if state == "here" and customer.state == "group" then
					ns.TellRider(customer, "arrived")
					ns.Landed(customer.name)
				end
				customer.state, customer.by = state, nil
			elseif customer.state == "group" or customer.state == "here" then
				customer.was, customer.state, customer.by = customer.state, "left", GetTime() + AWAY
			end
		end
	end
	for i = #queue, 1, -1 do
		local customer = queue[i]
		if customer.by and GetTime() > customer.by then
			if customer.state == "invited" then
				clear(customer, "didn't answer the invite, so they're off the list.", "invite")
			elseif customer.state == "left" then
				clear(customer, customer.was == "here" and "left the group without paying in full." or "left the group before the summon.", "hold")
			elseif customer.state == "paid" then
				ns.RemoveCustomer(customer)
			end
		end
	end
	for unit, name in pairs(units) do
		ns.DropLead(name)
		if UnitIsVisible(unit) then helpers = helpers + 1 end
	end
	ns.helpers = helpers

	-- Keep the player's pick while it can be summoned; otherwise take the next in line.
	if not ns.selected or ns.selected.state ~= "group" then
		ns.selected = nil
		for _, customer in ipairs(queue) do
			if customer.state == "group" then ns.selected = customer break end
		end
	end
	ns.TellPlaces()
	ns.Changed()
end
ns.On("GROUP_ROSTER_UPDATE", ns.UpdateGroup)

-- The queue and being on duty survive a /reload, but not a real break.
local BREAK = 120
ns.On("PLAYER_LOGIN", function()
	settled = GetTime() + 3
	local saved = WtaxiDB.shift
	if ns.isWarlock and saved and time() - saved.at < BREAK then
		for _, customer in ipairs(saved.queue) do
			customer.price = customer.price or WtaxiDB.price
			queue[#queue + 1] = customer
		end
		ns.onDuty, ns.earned = saved.onDuty, saved.earned
	end
	WtaxiDB.shift = nil
	C_Timer.NewTicker(1, function()
		if ns.demo or not ns.isWarlock then return end
		WtaxiDB.shift = (ns.onDuty or #queue > 0) and { at = time(), queue = queue, onDuty = ns.onDuty, earned = ns.earned } or nil
	end)
end)

ns.On("CHAT_MSG_WHISPER", function(text, sender)
	if ns.HearWuberWhisper(text, sender) or ns.HearHelper(text, sender, true) then return end
	if ns.onDuty and ns.isWarlock and ns.Readable(text, sender) and (ns.IsRequest(text) or ns.WasOffered(sender) and ns.IsYes(text))
		and not ns.TurnedAway(sender) then
		ns.AddCustomer(sender, text)
	end
end)

-- Paid in full, or the Warlock says it's settled
function ns.Settle(customer)
	customer.state, customer.by = "paid", GetTime() + DONE
	ns.TellRider(customer, "paid")
	ns.Changed()
end

-- A turned-down invite: the game says so in a system line
local declined = ERR_DECLINE_GROUP_S and "^" .. ERR_DECLINE_GROUP_S:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0"):gsub("%%s", "(.+)") .. "$"
ns.On("CHAT_MSG_SYSTEM", function(text)
	local name = declined and ns.Readable(text) and text:match(declined)
	local customer = name and find(name)
	if customer and customer.state == "invited" then clear(customer, "turned down the invite, so they're off the list.", "invite") end
end)

-- Payment: remember the gold on their side of the trade, count it once the trade goes through.
local trade
ns.On("TRADE_SHOW", function()
	local name = ns.UnitFull("NPC")
	trade = name and { name = name, money = 0 } or nil
end)
local function readMoney()
	if trade and not trade.closed then trade.money = tonumber(GetTargetTradeMoney()) or 0 end
end
-- "Trade complete" can come after the window closes, when the money already reads as zero.
ns.On("TRADE_CLOSED", function() if trade then trade.closed = true end end)
ns.On("TRADE_MONEY_CHANGED", readMoney)
ns.On("TRADE_ACCEPT_UPDATE", function(_, theyAccepted)
	readMoney()
	if not trade or theyAccepted ~= 1 then return end
	local customer = find(trade.name)
	if not customer or customer.state == "paid" then return end
	local owed = customer.price - (customer.paid or 0)
	if trade.money < owed and trade.warned ~= trade.money then
		trade.warned = trade.money
		ns.Print(("Check the gold: %s put in %s and owes %s."):format(ns.Short(customer.name), ns.Money(trade.money), ns.Money(owed)))
	end
end)
ns.On("UI_INFO_MESSAGE", function(_, message)
	if not trade or not ns.Readable(message) or message ~= ERR_TRADE_COMPLETE then return end
	for _, customer in ipairs(queue) do
		if ns.Same(customer.name, trade.name) and trade.money > 0 and customer.state ~= "paid" then
			customer.paid = (customer.paid or 0) + trade.money
			ns.earned = ns.earned + trade.money
			WtaxiDB.total = WtaxiDB.total + trade.money
			if customer.paid >= customer.price then
				ns.Print(("%s paid you %s."):format(ns.Short(customer.name), ns.Money(trade.money)))
				ns.Settle(customer)
			else
				ns.Print(("%s paid %s of %s, so %s is still owed."):format(ns.Short(customer.name), ns.Money(customer.paid),
					ns.Money(customer.price), ns.Money(customer.price - customer.paid)))
			end
		end
	end
	trade = nil
	ns.UpdateGroup()
end)

-- The ad. Posting is always one click, one message. Until the player writes their own, it follows the place and price.
function ns.AdText()
	return WtaxiDB.ad or ("WTS summons to " .. (ns.Here() or "?") .. ", " .. ns.Money(WtaxiDB.price) .. ". Whisper me!")
end

-- A saved ad that is only our own wording goes back to following me. anyPrice: also when it names an old price.
function ns.TidyAd(anyPrice)
	local place, price = (WtaxiDB.ad or ""):match("^%s*WTS summons to ([^,]+), ([^,]-)%. Whisper me!%s*$")
	if place and (place == "?" or ns.PlaceOf(place) or place == ns.Here() or place == GetRealZoneText())
		and (anyPrice or ns.ParsePrice(price) == WtaxiDB.price) then WtaxiDB.ad = nil end
end
ns.On("PLAYER_LOGIN", function() ns.TidyAd(true) end)

function ns.Channels()
	local list, raw = {}, { GetChannelList() } -- id, name, disabled, repeated
	for i = 1, #raw, 3 do
		if not raw[i + 2] then list[#list + 1] = { id = raw[i], name = raw[i + 1] } end
	end
	return list
end

local POST_GAP = 60
function ns.PostWait() return ns.posted and math.max(0, math.ceil(POST_GAP - (GetTime() - ns.posted))) or 0 end

function ns.Post(text, channel)
	if ns.PostWait() > 0 or not channel or text == "" then return end
	ns.posted = GetTime()
	ns.Send(text, "CHANNEL", channel.id)
	ns.Changed()
end
