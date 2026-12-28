-- Wtaxi. Copyright (C) 2026 Toasteedo. License: GNU GPL version 3, see LICENSE.
-- Events, saved settings and the few game calls the rest of the addon shares.
local ADDON, ns = ...

ns.frame = CreateFrame("Frame")
local handlers = {}

function ns.On(event, handler)
	if not handlers[event] then
		handlers[event] = {}
		ns.frame:RegisterEvent(event)
	end
	table.insert(handlers[event], handler)
end

ns.frame:SetScript("OnEvent", function(_, event, ...)
	for _, handler in ipairs(handlers[event]) do handler(...) end
end)

function ns.Print(text) print("|cfff2b33dWtaxi|r " .. text) end

-- Inside instances this client hands addons "secret" text that errors when read.
function ns.Readable(...)
	for i = 1, select("#", ...) do
		local value = select(i, ...)
		if type(value) ~= "string" or (issecretvalue and issecretvalue(value)) then return false end
	end
	return true
end

-- Forever names are "First Surname", but the game also writes "First-Surname", "First Surname-Realm"
-- or just "First". Same() compares across all of those.
function ns.Short(name) return (name:gsub("%-.*$", "")) end
function ns.First(name) return name:match("^[^%s%-]+") or name end

local function parts(name)
	local first, last = name:lower():match("^([^%s%-]+)[%s%-]*([^%s%-]*)")
	return first, last ~= "" and last or nil
end
function ns.Same(a, b)
	local first, last = parts(a)
	local otherFirst, otherLast = parts(b)
	return first == otherFirst and (last == otherLast or not last or not otherLast)
end

-- "First Surname" for a unit, or nil when there is nobody or the game keeps the name secret
function ns.UnitFull(unit)
	local first, last = UnitName(unit)
	if not ns.Readable(first) then return end
	return ns.Readable(last) and last ~= "" and first .. " " .. last or first
end

local function personKey(name) return (ns.Short(name):lower()) end
function ns.Mark(name, mark)
	WtaxiDB.people[personKey(name)] = mark
	ns.Print(ns.Short(name) .. (mark == "favourite" and " is a favorite. They go to the top of the board."
		or mark == "blocked" and " is blocked. To undo it: /wtaxi unblock " .. ns.Short(name) or " has no mark any more."))
	ns.Changed()
end
function ns.MarkOf(name) return WtaxiDB.people[personKey(name)] end

function ns.Send(text, kind, target)
	if ns.demo then return ns.Print("Demo, not sent: " .. text) end
	local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
	send(text, kind, nil, target)
end

function ns.Ping()
	if WtaxiDB.sound and SOUNDKIT and SOUNDKIT.READY_CHECK then PlaySound(SOUNDKIT.READY_CHECK) end
end

-- Screen refresh, at most once per frame however many things changed.
local pending
function ns.Changed()
	if pending then return end
	pending = true
	C_Timer.After(0, function()
		pending = nil
		if ns.Refresh then ns.Refresh() end
	end)
end

local function copy(value)
	if type(value) ~= "table" then return value end
	local t = {}
	for k, v in pairs(value) do t[k] = copy(v) end
	return t
end

ns.On("ADDON_LOADED", function(name)
	if name ~= ADDON then return end
	if not WtaxiDB and WliftDB then
		WtaxiDB, ns.carriedOver = copy(WliftDB), true
		WtaxiDB.shift = nil
	end
	ns.firstRun = not WtaxiDB
	WtaxiDB = WtaxiDB or {}
	WtaxiDB.watch = WtaxiDB.watch or {} -- place -> true
	WtaxiDB.people = WtaxiDB.people or {} -- lower-case name -> "favourite" or "blocked"
	WtaxiDB.limit = WtaxiDB.limit or 5 -- most people waiting before Wuber riders see me as full
	WtaxiDB.total = WtaxiDB.total or 0
	if WtaxiDB.sound == nil then WtaxiDB.sound = true end
	WtaxiDB.price = WtaxiDB.price or 10000
end)

-- Wtaxi was called Wlift up to 0.6.0. If that folder is still there, its settings are copied once and it is switched off.
function ns.OldNameLoaded() return C_AddOns ~= nil and C_AddOns.IsAddOnLoaded("Wlift") end

ns.On("PLAYER_LOGIN", function()
	if not ns.OldNameLoaded() then return end
	local off = pcall(C_AddOns.DisableAddOn, "Wlift")
	ns.Print((ns.carriedOver and "Your Wlift settings are copied over. " or "")
		.. (off and "The old Wlift is switched off: type /reload now, then delete its folder when you next close the game."
			or "The old Wlift is still running. Close the game and delete its folder."))
end)

ns.On("PLAYER_LOGIN", function()
	local _, class = UnitClass("player")
	ns.isWarlock = class == "WARLOCK"
	ns.me = ns.UnitFull("player") or ""
	if ns.firstRun then ns.Print("Type /wtaxi to open the departures board, or /wtaxi help for the rest.") end
	if AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
		AddonCompartmentFrame:RegisterAddon({
			text = "Wtaxi", icon = "Interface\\AddOns\\Wtaxi\\Icon", notCheckable = true, func = function() ns.Toggle() end,
		})
	end
end)

SLASH_WTAXI1, SLASH_WTAXI2 = "/wtaxi", "/wlift" -- the old name still works
SlashCmdList.WTAXI = function(text)
	text = text:lower():match("^%s*(.-)%s*$")
	if text == "sound" then
		WtaxiDB.sound = not WtaxiDB.sound
		ns.Print("Sound is " .. (WtaxiDB.sound and "on." or "off."))
	elseif text == "reset" then
		WtaxiDB.point = nil
		ns.Place()
	elseif text == "calm" then
		WtaxiDB.calm = not WtaxiDB.calm or nil
		ns.Print(WtaxiDB.calm and "Portals and lights are off." or "Portals and lights are on.")
	elseif text == "add" then
		local name = ns.UnitFull("target")
		if name and ns.isWarlock then ns.AddCustomer(name, "Added by you") else ns.Print("Target the customer first. This one is for Warlocks.") end
	elseif text:match("^unblock ") then
		ns.Mark(text:match("^unblock (.+)$"), nil)
	elseif text == "demo" then
		ns.Demo()
	elseif text == "help" then
		ns.Print("/wtaxi opens the board. /wtaxi sound, /wtaxi reset (window position), /wtaxi demo (example rows), /wtaxi calm (lights off or on), /wtaxi add (puts your target in the queue), /wtaxi unblock Name.")
	else
		ns.Toggle()
	end
end

-- Example rows through the real parser. Nothing is sent or invited until the next /reload.
function ns.Demo()
	ns.demo = true
	ns.HearOffer("WTS summons UBRS 3g, LBRS 3g, BRD 2g /w me", "Mordrane")
	ns.HearOffer("Summons to Stranglethorn 1g, 2 clickers ready", "Vexley")
	ns.HearOffer("WTS summ ZF / Tanaris 1g50s", "Hollowmere")
	ns.HearOffer("selling summons to Winterspring", "Nyxbane")
	ns.HearOffer("cheap summons Kara 75s", "Tamsin")
	ns.HearOffer("WTS summon Strat 2g", "Grimwick")
	if ns.isWarlock then
		ns.AddCustomer("Garrick", "summon pls")
		ns.AddCustomer("Ellowyn", "can i get a summ?")
		ns.AddCustomer("Brakthar", "123")
	end
	if not ns.IsOpen() then ns.Toggle() end
	ns.Print("Demo rows added. Nothing is sent until you /reload.")
end
