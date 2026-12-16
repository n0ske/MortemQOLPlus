-- Turns the live state into the panel's lines. Every field is a string, empty when unused.

local M = {}

local function T(key, ...)
	return MQOL.i18n.t(key, ...)
end

local function blank()
	return {
		hand = "",
		score = "",
		range = "",
		percent = "",
		tactic = "",
		selection = "",
		gain = "",
		status = "",
		money = "",
		warning = "",
	}
end

local function money_line(format, best)
	local line = format.money(best.money_expected)
	if best.money_floor ~= best.money_ceiling then
		line = line .. " (" .. format.money(best.money_floor) .. T("panel.money_to") .. format.money(best.money_ceiling) .. ")"
	end
	return line
end

local function gain_line(format, result, mode)
	local key = result.order_exact == false and "panel.reorder_best" or "panel.reorder"
	if mode == "money" and format.positive(result.gain_money) then
		local money = format.money(result.gain_money)
		return T(key, (money:gsub("^%+", "")))
	end
	if format.positive(result.gain) then return T(key, format.score(result.gain)) end
	return ""
end

local function status_line(state, mismatches)
	local parts = {}
	if state.status == "calculating" then parts[#parts + 1] = T("panel.calculating") end
	if mismatches > 0 then
		parts[#parts + 1] = T(mismatches == 1 and "panel.mismatch_one" or "panel.mismatch_many", mismatches)
	end
	local tags = state.result and state.result.approximate
	if tags and #tags > 0 then parts[#parts + 1] = T("panel.approximate") end
	return table.concat(parts, " | ")
end

-- Whether the panel is offering a joker order, and so needs numbers on the jokers.
function M.show_joker_badges(result, mode)
	if not result then return false end
	local format = MQOL.format
	return format.positive(result.gain) or (mode == "money" and format.positive(result.gain_money))
end

local function tactic_line(state, mode)
	if mode == "classic" then return "" end
	if mode == "money" and state.discard and state.discard.money_gain and state.discard.reason then
		return state.discard.reason
	end
	if state.consumable and state.consumable.summary then
		if state.consumable.wins_blind then
			return state.consumable.summary .. T("panel.wins")
		end
		return state.consumable.summary
	end
	if state.discard and state.discard.reason then
		return state.discard.reason
	end
	if state.plan and state.plan.summary then
		return state.plan.summary
	end
	return ""
end

function M.build(state, mode, mismatches)
	local format = MQOL.format
	local text = blank()
	if state.status == "unavailable" then
		text.status = T("panel.unavailable")
		return text
	end
	local result = state.result
	local best = result and result.best
	if best then
		text.hand = result.blocked and T("panel.blocked") or format.hand_name(best.hand)
		text.score = format.score(best.expected)
		local range = format.range(best.floor, best.ceiling)
		text.range = range and T("panel.range", range) or ""
		text.percent = T("panel.percent", format.percent(best.blind_pct))
		if mode == "money" then
			text.money = money_line(format, best)
		end
	elseif state.status == "ready" then
		text.hand = T("panel.no_play")
	end

	text.tactic = tactic_line(state, mode)

	if mode ~= "classic" then
		if state.plan and state.plan.warning and state.plan.warning ~= "" then
			text.warning = state.plan.warning
		elseif mode == "money" and result and result.blind_warning then
			text.warning = T("panel.blind_warning")
		end
	end

	if state.selection then
		local score = format.score(state.selection.expected)
		if mode == "money" then
			text.selection = T("panel.selected", format.money(state.selection.money_expected) .. ", " .. score)
		else
			text.selection = T("panel.selected", score)
		end
	end

	if result then text.gain = gain_line(format, result, mode) end
	text.status = status_line(state, mismatches)
	return text
end

-- Compact Balatro-Preview-style readout for the selected cards in Calc Only mode.
function M.preview(state)
	local format = MQOL.format
	local label = T("preview.label")
	local sel = state and state.selection
	if not state or state.status == "unavailable" or not sel then
		return { label = label, score = T("preview.none"), beats_blind = false }
	end

	local score_str
	if sel.legal == false then
		score_str = "0"
	else
		local range = format.range(sel.floor, sel.ceiling)
		score_str = range or format.score(sel.expected)
	end

	local beats_blind = false
	local snap = state.snapshot
	local exact = not (sel.approximate and #sel.approximate > 0)
	if sel.legal ~= false and exact and snap and snap.blind and snap.round then
		local to_num = MQOL.planner and MQOL.planner.to_number or function(x, fb) return type(x) == "number" and x or (fb or 0) end
		local target = to_num(snap.blind.target, 0)
		local chips = to_num(snap.round.chips, 0)
		local sure = to_num(sel.floor, to_num(sel.expected, 0))
		beats_blind = target > 0 and (chips + sure) >= target
	end

	return { label = label, score = score_str, beats_blind = beats_blind }
end

return M