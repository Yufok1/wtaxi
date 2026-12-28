-- Wtaxi. Copyright (C) 2026 Toasteedo. License: GNU GPL version 3, see LICENSE.
-- The window: one wide board with two views, Departures (find a summon) and My queue (sell them).
local _, ns = ...

local WIDTH, HEIGHT = 740, 420
local ROWS, ROW_H, ROWS_TOP, TILES = 9, 29, 84, 17
local X = { flap = 20, second = 324, third = 494, fourth = 556, button = 616 }

local C = {
	back = { 0.075, 0.065, 0.055 }, band = { 0.11, 0.095, 0.08 }, line = { 0.24, 0.205, 0.16 },
	text = { 0.93, 0.89, 0.8 }, dim = { 0.62, 0.57, 0.49 }, amber = { 0.96, 0.75, 0.32 },
	go = { 0.56, 0.83, 0.34 }, goBack = { 0.16, 0.24, 0.1 }, goHover = { 0.23, 0.35, 0.14 },
	plain = { 0.17, 0.15, 0.125 }, plainHover = { 0.25, 0.22, 0.18 },
}
local BODY, HEAD = "Fonts\\ARIALN.TTF", "Fonts\\FRIZQT__.TTF"

local win, rows, secure = nil, {}, nil
ns.rows = rows
local view, offset = "board", 0

local function fill(parent, color, layer)
	local texture = parent:CreateTexture(nil, layer or "BACKGROUND")
	texture:SetColorTexture(unpack(color))
	return texture
end

local function label(parent, size, color, font)
	local text = parent:CreateFontString(nil, "ARTWORK")
	text:SetFont(font or BODY, size, "")
	text:SetTextColor(unpack(color))
	text:SetJustifyH("LEFT")
	text:SetWordWrap(false)
	return text
end

local function tip(frame, build)
	frame:SetScript("OnEnter", function(self)
		if self.hover then self.hover(true) end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		if build(self) then GameTooltip:Show() else GameTooltip:Hide() end
	end)
	frame:SetScript("OnLeave", function(self)
		if self.hover then self.hover(false) end
		GameTooltip:Hide()
	end)
end

-- kind "go" is the green one: the click that gets somebody moving
local function paint(button, text, kind)
	button.kind = kind
	button.label:SetText(text)
	button.label:SetTextColor(unpack(kind == "go" and C.go or kind == "off" and C.dim or C.text))
	button.back:SetColorTexture(unpack(kind == "go" and C.goBack or C.plain))
	button.back:SetShown(kind ~= "off")
end

local function button(parent, w, h, help, onClick, template)
	local b = CreateFrame("Button", template and "WtaxiSummonButton" or nil, parent, template)
	b:SetSize(w, h)
	b.back = fill(b, C.plain)
	b.back:SetAllPoints()
	b.label = label(b, 13, C.text)
	b.label:SetPoint("CENTER")
	b.hover = function(over)
		if b.kind == "go" then
			b.back:SetColorTexture(unpack(over and C.goHover or C.goBack))
		elseif b.kind ~= "off" then
			b.back:SetColorTexture(unpack(over and C.plainHover or C.plain))
		end
	end
	tip(b, function()
		GameTooltip:SetText(type(help) == "function" and help() or help, 1, 1, 1, 1, true)
		return true
	end)
	if onClick then b:SetScript("OnClick", onClick) end
	return b
end

function ns.Label(parent, size) return label(parent, size, C.text) end
ns.Paint, ns.Button = paint, button

local function input(parent, w, h, hint)
	local box = CreateFrame("EditBox", nil, parent)
	box:SetSize(w, h)
	box:SetAutoFocus(false)
	box:SetFont(BODY, 14, "")
	box:SetTextColor(unpack(C.text))
	box:SetTextInsets(8, 8, 0, 0)
	fill(box, C.plain):SetAllPoints()
	box.hint = label(box, 14, C.dim)
	box.hint:SetPoint("LEFT", 8, 0)
	box.hint:SetText(hint)
	box:SetScript("OnEscapePressed", box.ClearFocus)
	box:SetScript("OnEnterPressed", box.ClearFocus)
	return box
end

local function ago(time)
	local minutes = math.floor((GetTime() - time) / 60)
	return minutes < 1 and "now" or minutes .. "m"
end

function ns.IsOpen() return win and win:IsShown() end

function ns.Place()
	if not win then return end
	win:ClearAllPoints()
	local p = WtaxiDB.point
	if p then win:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else win:SetPoint("CENTER", 0, 60) end
end

-- A fresh screen: every letter flips in, top row first.
local visit = 0 -- counts fresh looks at a screen
local function flipIn()
	visit = visit + 1
	for i, row in ipairs(rows) do row.flap:Replay((i - 1) * 0.05) end
end

local function setView(name)
	if view ~= name then
		ns.StopShow()
		flipIn()
	end
	view, offset = name, 0
	ns.Changed()
end

-- The summon button is a protected button, and it would lock the whole window in combat.
-- So it leaves the window as combat starts (no summoning then anyway) and comes back after.
local function detach()
	if not secure then return end
	secure:Hide()
	secure:ClearAllPoints()
	secure:SetParent(UIParent)
end
-- The event comes just before the lock itself, so the addon keeps its own flag.
ns.fighting = InCombatLockdown()
ns.On("PLAYER_REGEN_DISABLED", function()
	ns.fighting = true
	detach()
	ns.StopShow()
	ns.Changed()
end)
ns.On("PLAYER_REGEN_ENABLED", function() ns.fighting = false ns.Changed() end)

local RITUAL, SHARD = 698, 6265
local function ritualKnown()
	if IsPlayerSpell then return IsPlayerSpell(RITUAL) end
	return C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(RITUAL)
end

-- Nil when the next click can summon; otherwise what is missing.
local function whyNot()
	if ns.fighting then return "You're in combat" end
	if not ritualKnown() then return "Learn Ritual of Summoning first" end
	if ns.helpers < 2 then return "helpers" end
	if not ns.selected then
		return GetNumGroupMembers() >= 5 and not IsInRaid() and "Your group is full" or "Nobody in your group to summon yet"
	end
end

local function refreshSummon()
	local why = whyNot()
	win.find:SetShown(why == "helpers")
	if why == "helpers" then
		local wait, count = ns.LookWait(), 2 - ns.helpers
		paint(win.find, wait > 0 and "POSTED, AGAIN IN " .. wait .. "s" or count == 1 and "FIND 1 HELPER" or "FIND 2 HELPERS",
			(wait > 0 or not win.channel) and "off" or "go")
	end
	win.why:SetText(why ~= "helpers" and why or "")
	if ns.fighting or InCombatLockdown() then return end
	if why or view ~= "queue" then return detach() end
	secure:SetParent(win)
	secure:ClearAllPoints()
	secure:SetPoint("BOTTOMRIGHT", -20, 12)
	secure:SetFrameLevel(win:GetFrameLevel() + 10)
	secure:SetAttribute("type", "macro")
	secure:SetAttribute("macrotext", "/target [@" .. ns.selected.unit .. "]\n/cast " .. C_Spell.GetSpellName(RITUAL))
	paint(secure, "SUMMON " .. ns.First(ns.selected.name):upper(), "go")
	secure:Show()
end

local STATE = { waiting = "Waiting", invited = "Invited", group = "In group", here = "Here", paid = "Paid", left = "Left group",
	asking = "Asking in chat", offered = "Offer sent", helper = "Can click" }

-- A name too long for the tiles goes by our shorter one, if we have it.
local function fits(place) return #place > TILES and ns.PlaceOf(place) or place end

-- My own Wuber listing. The button says how it stands, and opens My queue.
local function showMine(row, mine)
	row.flap:SetText(fits(mine.dest))
	row.second:SetWidth(160)
	row.second:SetText("YOU")
	row.third:SetText(ns.Money(mine.price))
	row.third:SetTextColor(unpack(mine.live and C.text or C.dim))
	row.fourth:SetText(mine.heard and ago(mine.heard) or "")
	paint(row.button, mine.status, mine.live and "go" or "plain")
	row.button:SetWidth(104)
	row.button:Show()
	row.remove:Hide()
	row.mark:Show()
end

local function showOffer(row, offer)
	row.flap:SetText(fits(offer.label or offer.place))
	row.second:SetWidth(160)
	row.second:SetText(ns.Short(offer.seller) .. (offer.portal and ", portal" or offer.wuber and ", Wuber" or ""))
	row.third:SetText(offer.price and ns.Money(offer.price) or "not said")
	row.third:SetTextColor(unpack(offer.price and C.text or C.dim))
	row.fourth:SetText(offer.wuber and "live" or ago(offer.heard))
	local asked = ns.Asked(offer)
	paint(row.button, asked and "ASKED" or "ASK", asked and "off" or "go")
	row.button:SetWidth(104)
	row.button:Show()
	row.remove:Hide()
	row.mark:SetShown(ns.MarkOf(offer.seller) == "favourite")
end

local function showCustomer(row, customer)
	row.flap:SetText(ns.Short(customer.name))
	row.second:SetText(customer.text)
	row.second:SetWidth(160)
	local status = STATE[customer.state]
	if customer.state == "paid" then
		status = customer.paid and "Paid " .. ns.Money(customer.paid) or "Settled"
	elseif customer.state == "here" then
		status = "Owes " .. ns.Money(customer.price - (customer.paid or 0))
	elseif customer.by then
		status = status .. " " .. math.max(0, math.ceil(customer.by - GetTime())) .. "s"
	end
	row.third:SetText(status)
	row.third:SetTextColor(unpack(customer.state == "paid" and C.go or C.text))
	row.fourth:SetText("")
	row.button:SetWidth(80)
	local waiting, inGroup = customer.state == "waiting", customer.state == "group"
	if waiting then
		paint(row.button, "INVITE", "go")
	elseif inGroup then
		paint(row.button, ns.selected == customer and "NEXT UP" or "PICK", ns.selected == customer and "off" or "plain")
	elseif customer.state == "asking" then
		paint(row.button, "OFFER", "go")
	elseif customer.state == "helper" then
		paint(row.button, "INVITE", "go")
	elseif customer.state == "here" then
		paint(row.button, "SETTLED", "plain")
	else
		paint(row.button, "RE-INVITE", "plain")
	end
	row.button:SetShown(customer.state ~= "paid" and customer.state ~= "offered")
	row.remove:Show()
	row.mark:SetShown(ns.selected == customer)
end

local HEADS = {
	board = { "TO", "WHO", "PRICE", "HEARD" },
	queue = { "CUSTOMER", "THEY SAID", "STATUS", "" },
}

function ns.Refresh()
	if not ns.IsOpen() then return end
	local board = view == "board"
	local list = board and ns.Offers(win.search:GetText()) or {}
	local mine = board and ns.MyListing()
	if mine and win.search:GetText() == "" then table.insert(list, 1, mine) end
	if not board then
		for _, lead in ipairs(ns.leads) do if lead.state == "helper" then list[#list + 1] = lead end end
		for _, customer in ipairs(ns.queue) do list[#list + 1] = customer end
		for _, lead in ipairs(ns.leads) do if lead.state ~= "helper" then list[#list + 1] = lead end end
	end
	local fit = board and ROWS or ROWS - 2
	offset = math.max(0, math.min(offset, #list - fit))
	for i, row in ipairs(rows) do
		local item = i <= fit and list[i + offset]
		row:SetShown(i <= fit)
		row.item = item or nil
		row.content:SetShown(item and true or false)
		if not item then
			row.flap:SetText("")
			row.mark:Hide()
		elseif item.me then
			showMine(row, item)
		elseif board then
			showOffer(row, item)
		else
			showCustomer(row, item)
		end
	end

	for i, head in ipairs(HEADS[view]) do win.heads[i]:SetText(head) end
	win.search:SetShown(board)
	local place = board and ns.PlaceOf(win.search:GetText())
	win.watch:SetShown(place and true or false)
	if place then paint(win.watch, WtaxiDB.watch[place] and "WATCHING" or "WATCH", WtaxiDB.watch[place] and "go" or "plain") end
	win.queueBits:SetShown(not board)
	win.why:SetShown(not board)
	for name, tab in pairs(win.tabs) do
		tab.on:SetShown(view == name)
		tab.label:SetTextColor(unpack(view == name and C.amber or C.dim))
	end
	win.queueTab:SetShown(ns.isWarlock)
	win.queueTab.label:SetText(#ns.queue > 0 and "My queue  " .. #ns.queue or "My queue")

	local empty = ""
	if #list == 0 then
		if board then
			empty = win.search:GetText() == "" and ns.AskingWuber() and "Asking Wuber..."
				or win.search:GetText() ~= "" and "No summons there right now. Clear the search to see them all."
				or "Listening. Summon ads from chat land here as people post them."
		else
			empty = ns.onDuty and "Nobody yet. People who whisper you or ask in chat for a summon to here show up in this list."
				or "You're off duty. Go on duty and whispers asking for a summon land here."
		end
	end
	win.empty:SetText(empty)

	win.count:SetText(#list > fit and ("%d to %d of %d"):format(offset + 1, math.min(offset + fit, #list), #list) or "")
	win.count:SetShown(board)
	if board then
		local watching = {}
		for place in pairs(WtaxiDB.watch) do watching[#watching + 1] = place end
		table.sort(watching)
		win.foot:SetText(#watching > 0 and "Watching for " .. table.concat(watching, ", ") or "Asking sends one whisper.")
		win.foot:SetPoint("BOTTOMLEFT", 20, 20)
		win.foot:SetWidth(WIDTH - 180) -- the count has the right-hand end
	else
		win.foot:SetText(("Helpers %d of 2    Shards %s    Earned %s"):format(math.min(ns.helpers or 0, 2),
			C_Item and C_Item.GetItemCount and C_Item.GetItemCount(SHARD) or "?", ns.Money(ns.earned)))
		win.foot:SetPoint("BOTTOMLEFT", 20, 105) -- its own line, so a good day's earnings never meet the message below
		win.foot:SetWidth(WIDTH - 160)
		win.wuber:SetShown(ns.HasWuber())
		local down = ns.WuberDown()
		paint(win.wuber, down and "CONNECTING" or WtaxiDB.wuber and "WUBER ON" or "WUBER OFF", WtaxiDB.wuber and not down and "go" or "plain")
		if not win.price:HasFocus() then win.price:SetText(ns.Money(WtaxiDB.price)) end
		local paused = ns.onDuty and WtaxiDB.wuber and ns.HasWuber() and ns.PausedWhy()
		paint(win.duty, paused and "PAUSED" or ns.onDuty and "ON DUTY" or "OFF DUTY", ns.onDuty and not paused and "go" or "plain")
		paint(win.limit, "MAX " .. WtaxiDB.limit, "plain")
		if not win.ad:HasFocus() then win.ad:SetText(ns.AdText()) end
		local channels = ns.Channels()
		win.channel = nil
		for _, channel in ipairs(channels) do
			if channel.name == WtaxiDB.channel then win.channel = channel end
		end
		win.channel = win.channel or channels[1]
		paint(win.channelButton, win.channel and win.channel.name or "No channel", "plain")
		local wait = ns.PostWait()
		paint(win.post, wait > 0 and wait .. "s" or "POST TO CHAT", (wait > 0 or not win.channel) and "off" or "go")
	end
	refreshSummon()
end

local function tab(x, text, name)
	local b = CreateFrame("Button", nil, win)
	b:SetSize(112, 54)
	b:SetPoint("TOPLEFT", x, 0)
	b.label = label(b, 16, C.dim)
	b.label:SetPoint("CENTER")
	b.label:SetText(text)
	b.on = fill(b, C.amber)
	b.on:SetPoint("BOTTOMLEFT", 8, 0)
	b.on:SetSize(96, 2)
	b:SetScript("OnClick", function() setView(name) end)
	return b
end

local function buildRow(i)
	local row = CreateFrame("Frame", nil, win)
	row:SetPoint("TOPLEFT", 0, -ROWS_TOP - (i - 1) * ROW_H)
	row:SetSize(WIDTH, ROW_H)
	row:EnableMouse(true)
	row.over = fill(row, C.band)
	row.over:SetAllPoints()
	row.over:Hide()
	row.hover = function(over) row.over:SetShown(over and row.item ~= nil) end
	tip(row, function()
		if not row.item then return end
		GameTooltip:SetText(row.item.me and "Your listing" or row.item.seller or row.item.name, unpack(C.amber))
		GameTooltip:AddLine(row.item.text, 1, 1, 1, true)
		if row.item.me then return true end
		GameTooltip:AddLine("Right-click: favorite. Shift and right-click: block.", unpack(C.dim))
		return true
	end)
	row:SetScript("OnMouseUp", function(_, mouseButton)
		if mouseButton ~= "RightButton" or not row.item or row.item.me then return end
		local name = row.item.seller or row.item.name
		if IsShiftKeyDown() then
			if row.item.state then
				ns.DropRide(row.item, "blocked")
				ns.DropLead(row.item.name)
				ns.RemoveCustomer(row.item)
			end
			ns.Mark(name, "blocked")
		else
			ns.Mark(name, ns.MarkOf(name) ~= "favourite" and "favourite" or nil)
		end
	end)
	row.mark = fill(row, C.amber, "ARTWORK")
	row.mark:SetPoint("LEFT", 8, 0)
	row.mark:SetSize(3, 23)
	row.flap = ns.CreateFlap(row, TILES)
	row.flap:SetPoint("LEFT", X.flap, 0)
	row.content = CreateFrame("Frame", nil, row)
	row.content:SetAllPoints()
	for _, column in ipairs({ { "second", 160 }, { "third", 62 }, { "fourth", 50 } }) do
		local text = label(row.content, 15, C.text)
		text:SetPoint("LEFT", X[column[1]], 0)
		text:SetWidth(column[2])
		row[column[1]] = text
	end
	row.third:SetWidth(110)
	row.fourth:SetTextColor(unpack(C.dim))
	row.button = button(row.content, 80, 21, function()
		if row.item and row.item.me then return row.item.text end
		if view == "board" then return "Whisper them to ask for this summon" end
		local state = row.item and row.item.state
		return state == "group" and "Summon this person next" or state == "here" and "Mark them paid, however they paid you"
			or state == "asking" and "Whisper them your price once" or "Invite them to your group"
	end, function()
		local item = row.item
		if item.me then
			setView("queue")
		elseif view == "board" then
			ns.Ask(item)
			ns.Ripple(i)
		elseif item.state == "group" then
			ns.selected = item
			ns.Changed()
		elseif item.state == "asking" then
			ns.Offer(item)
			ns.Ripple(i)
		elseif item.state == "helper" then
			ns.SendInvite(item.name)
			ns.Ripple(i)
		elseif item.state == "here" then
			ns.Settle(item)
		else
			ns.Invite(item)
			ns.Ripple(i)
		end
	end)
	row.button:SetPoint("LEFT", X.button, 0)
	row.remove = button(row.content, 21, 21, "Take them off the list", function()
		ns.DropRide(row.item)
		ns.DropLead(row.item.name)
		ns.RemoveCustomer(row.item)
	end)
	row.remove:SetPoint("LEFT", X.button + 83, 0)
	paint(row.remove, "x", "plain")
	return row
end

local function build()
	win = CreateFrame("Frame", "WtaxiFrame", UIParent)
	win:Hide()
	win:SetSize(WIDTH, HEIGHT)
	win:SetFrameStrata("HIGH")
	win:SetClampedToScreen(true)
	win:SetMovable(true)
	win:EnableMouse(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", function()
		win:StopMovingOrSizing()
		local point, _, relative, x, y = win:GetPoint()
		WtaxiDB.point = { point, relative, x, y }
	end)
	win:EnableMouseWheel(true)
	win:SetScript("OnMouseWheel", function(_, delta)
		offset = offset - delta
		ns.StopShow()
		ns.Refresh()
	end)
	table.insert(UISpecialFrames, "WtaxiFrame") -- Escape closes it

	local edge = fill(win, C.line)
	edge:SetPoint("TOPLEFT", -1, 1)
	edge:SetPoint("BOTTOMRIGHT", 1, -1)
	fill(win, C.back, "BORDER"):SetAllPoints()
	local band = fill(win, C.band, "ARTWORK")
	band:SetPoint("TOPLEFT")
	band:SetSize(WIDTH, 54)

	local title = label(win, 22, C.text, HEAD)
	title:SetDrawLayer("OVERLAY")
	title:SetPoint("LEFT", win, "TOPLEFT", 20, -27)
	title:SetText("Wtaxi")
	win.boardTab = tab(104, "Departures", "board")
	win.queueTab = tab(220, "My queue", "queue")
	win.tabs = { board = win.boardTab, queue = win.queueTab }

	win.search = input(win, 240, 26, "Where to?")
	win.search:SetPoint("TOPRIGHT", -56, -14)
	win.search:SetScript("OnTextChanged", function(self)
		self.hint:SetShown(self:GetText() == "")
		offset = 0
		ns.Changed()
	end)
	win.watch = button(win.search, 72, 20, "Get told when somebody sells this place, even with the board shut", function()
		ns.ToggleWatch(ns.PlaceOf(win.search:GetText()))
	end)
	win.watch:SetPoint("RIGHT", -3, 0)
	local close = button(win, 26, 26, "Close", function() win:Hide() end)
	close:SetPoint("TOPRIGHT", -20, -14)
	paint(close, "x", "plain")

	win.heads = {}
	for i, x in ipairs({ X.flap, X.second, X.third, X.fourth }) do
		win.heads[i] = label(win, 12, C.dim)
		win.heads[i]:SetPoint("TOPLEFT", x, -64)
	end
	for i = 1, ROWS do rows[i] = buildRow(i) end

	win.empty = label(win, 15, C.text)
	win.empty:SetPoint("LEFT", win, "TOPLEFT", X.second, -ROWS_TOP - ROW_H / 2)
	win.empty:SetWidth(WIDTH - X.second - 20)
	win.empty:SetWordWrap(true)

	local rule = fill(win, C.line, "ARTWORK")
	rule:SetPoint("BOTTOMLEFT", 20, 53)
	rule:SetSize(WIDTH - 40, 1)
	win.foot = label(win, 14, C.dim)
	win.count = label(win, 14, C.dim)
	win.count:SetPoint("BOTTOMRIGHT", -20, 20)

	-- the Warlock's extras
	local bits = CreateFrame("Frame", nil, win)
	bits:SetAllPoints()
	win.queueBits = bits
	win.price = input(bits, 72, 26, "")
	win.price:SetPoint("BOTTOMLEFT", 20, 66)
	win.price:SetScript("OnEditFocusLost", function(self)
		local before = WtaxiDB.price
		WtaxiDB.price = ns.ParsePrice(self:GetText()) or before
		if WtaxiDB.price ~= before then ns.TellFloor() end
		ns.WuberNews()
		ns.Changed()
	end)
	tip(win.price, function()
		GameTooltip:SetText("Your price, like 2g or 1g 50s", 1, 1, 1, 1, true)
		if ns.WuberPriceNote() then GameTooltip:AddLine(ns.WuberPriceNote(), 1, 1, 1, true) end
		return true
	end)
	win.ad = input(bits, 362, 26, "")
	win.ad:SetPoint("BOTTOMLEFT", 98, 66)
	win.ad:SetMaxLetters(255)
	win.ad:SetScript("OnTextChanged", function(self, byPlayer)
		if byPlayer then WtaxiDB.ad = self:GetText() ~= "" and self:GetText() or nil end
	end)
	win.ad:SetScript("OnEditFocusLost", function()
		ns.TidyAd()
		ns.Changed()
	end)
	tip(win.ad, function()
		GameTooltip:SetText("Your ad for chat. Nobody sees it until you post it." .. (ns.HasWuber()
			and " Wuber riders don't get this text: they see your place and price." or "") .. " Empty the box to have it written for you.",
			1, 1, 1, 1, true)
		return true
	end)
	win.channelButton = button(bits, 124, 26, "Which channel your ad goes to. Click for the next one.", function()
		local channels = ns.Channels()
		for i, channel in ipairs(channels) do
			if win.channel and channel.id == win.channel.id then
				WtaxiDB.channel = channels[i % #channels + 1].name
				break
			end
		end
		ns.Changed()
	end)
	win.channelButton:SetPoint("BOTTOMLEFT", 466, 66)
	win.channelButton.label:SetWidth(116)
	win.channelButton.label:SetJustifyH("CENTER")
	win.post = button(bits, 124, 26, "Post your ad in chat once. You can post again after a minute.", function()
		win.ad:ClearFocus()
		ns.Post(win.ad:GetText(), win.channel)
	end)
	win.post:SetPoint("BOTTOMLEFT", 596, 66)
	win.limit = button(bits, 104, 20, "Most people waiting before Wuber stops sending you more. Click to change it.", function()
		local sizes = { 1, 2, 3, 5, 8, 12 }
		local pick = sizes[1]
		for i = #sizes, 1, -1 do
			if sizes[i] > WtaxiDB.limit then pick = sizes[i] end
		end
		WtaxiDB.limit = pick
		ns.WatchPause()
		ns.Changed()
	end)
	win.limit:SetPoint("BOTTOMRIGHT", -20, 102)
	win.duty = button(bits, 100, 30, function()
		local why = ns.onDuty and ns.PausedWhy()
		return why and "Wuber bookings are paused because you're " .. why .. ". They start again by themselves."
			or "On duty, whispers and chat requests for a summon show up here"
	end, function()
		ns.onDuty = not ns.onDuty
		if not ns.onDuty then ns.CloseWuber() end
		ns.WuberNews()
		ns.Changed()
	end)
	win.duty:SetPoint("BOTTOMLEFT", 20, 12)
	win.wuber = button(bits, 110, 30, function()
		return ns.WuberDown() and "Wuber isn't connected to its network, so riders can't see you yet. It keeps trying."
			or "Lets people book you through Wuber and puts them in this queue. "
			.. "Riders are told yes straight away while you're on duty. Wuber's own driver screen is off while this is on."
	end, function()
		ns.SwitchWuber(not WtaxiDB.wuber)
		ns.TellFloor()
	end)
	win.wuber:SetPoint("BOTTOMLEFT", 126, 12)
	win.find = button(bits, 220, 30, "Posts one message asking for clickers in the channel picked above. People who answer show up in this list.",
		function() ns.LookForHelpers(2 - ns.helpers, win.channel) end)
	win.find:SetPoint("BOTTOMRIGHT", -20, 12)
	win.why = label(win, 14, C.text)
	win.why:SetPoint("BOTTOMRIGHT", -20, 20)
	win.why:SetWidth(WIDTH - 272) -- up to the Wuber button
	win.why:SetJustifyH("RIGHT")

	secure = button(UIParent, 220, 30, "Target them and start the ritual. Your two helpers click the portal.", nil,
		"SecureActionButtonTemplate")
	secure:RegisterForClicks("LeftButtonUp")
	secure:SetAttribute("useOnKeyDown", false)
	secure:Hide()

	win:SetScript("OnShow", function()
		flipIn()
		ns.WakeShow()
		ns.UpdateGroup()
	end)
	ns.Place()
end

-- Once a second: arrivals while there is a queue, and the ages on an open board.
ns.On("PLAYER_LOGIN", function()
	C_Timer.NewTicker(1, function()
		if ns.IsOpen() then
			ns.WakeShow()
			if view == "board" then ns.AskWuber(visit) end
		end
		ns.WatchPause()
		ns.TidyLeads()
		if not ns.IsOpen() then ns.WuberOffers() end -- keeps the place alerts going
		if #ns.queue > 0 then ns.UpdateGroup() elseif ns.IsOpen() then ns.Changed() end
	end)
end)

function ns.Toggle()
	if not win then
		if InCombatLockdown() then return ns.Print("I'll open once you're out of combat.") end
		build()
	end
	win:SetShown(not win:IsShown())
end
