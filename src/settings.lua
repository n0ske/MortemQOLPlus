-- The player's choices, kept in the mod's saved config.

local M = {}

local MODES = { win = true, money = true, classic = true }

-- "auto" follows the game's own language.
local LANGUAGES = { auto = true, es = true, en = true }

local DEFAULTS = {
	assist = true,
	planner = true,
	discard = true,
	consumables = true,
	safe_money = true,
}

local config = nil
local owner = nil

function M._save()
	-- This takes the mod, not its config, and reports failure only through its return value.
	if owner then SMODS.save_mod_config(owner) end
end

local function save()
	pcall(M._save)
end

local function bool_option(key)
	if config == nil then return DEFAULTS[key] end
	return config[key] ~= false
end

local function set_bool_option(key, on)
	if config == nil or type(on) ~= "boolean" then return end
	config[key] = on
	save()
end

function M.init(saved, mod)
	config = saved or {}
	owner = mod

	if type(config.assist) ~= "boolean" then
		-- v1.0 called this show_panel.
		config.assist = config.show_panel ~= false
	end
	config.show_panel = nil

	-- Migrate v1.1 "score" mode to "win" (Ganar Ya).
	if config.mode == "score" then
		config.mode = "win"
	end
	if not MODES[config.mode] then
		config.mode = "win"
	end

	if not LANGUAGES[config.language] then
		config.language = "auto"
	end

	for key, default_val in pairs(DEFAULTS) do
		if type(config[key]) ~= "boolean" then
			config[key] = default_val
		end
	end
end

function M.assist()
	return bool_option("assist")
end

function M.set_assist(on)
	set_bool_option("assist", on)
end

function M.mode()
	return config and config.mode or "win"
end

function M.set_mode(mode)
	if config == nil or not MODES[mode] then return end
	config.mode = mode
	save()
end

function M.language()
	return config and config.language or "auto"
end

function M.set_language(language)
	if config == nil or not LANGUAGES[language] then return end
	config.language = language
	save()
end

function M.planner()
	return bool_option("planner")
end

function M.set_planner(on)
	set_bool_option("planner", on)
end

function M.discard()
	return bool_option("discard")
end

function M.set_discard(on)
	set_bool_option("discard", on)
end

function M.consumables()
	return bool_option("consumables")
end

function M.set_consumables(on)
	set_bool_option("consumables", on)
end

function M.safe_money()
	return bool_option("safe_money")
end

function M.set_safe_money(on)
	set_bool_option("safe_money", on)
end

-- Effective state helpers used by the tactical modules and UI.
function M.is_classic()
	return M.mode() == "classic"
end

function M.planner_enabled()
	return M.assist() and not M.is_classic() and M.planner()
end

function M.discard_enabled()
	return M.assist() and not M.is_classic() and M.discard()
end

function M.consumables_enabled()
	return M.assist() and not M.is_classic() and M.consumables()
end

function M.safe_money_enabled()
	return M.assist() and M.mode() == "money" and M.safe_money()
end

-- The native DLL only accepts "score" or "money" as objective.
function M.engine_objective()
	return M.mode() == "money" and "money" or "score"
end

function M.options()
	return { objective = M.engine_objective(), discards = false, seeded = false }
end

return M
