-- Usage: luajit tests/lua/test_gear.lua
-- Stubs the game's UI with the behavior gear.lua relies on.
local boxes
local created

local function setup(room_x)
  boxes = {}
  created = {}
  G = {
    STAGES = { RUN = 1, MAIN_MENU = 2 },
    STAGE = 1,
    ROOM = { T = { x = room_x or 1.47, y = 1.1 } },
    UIT = { ROOT = 1, C = 2, R = 3, T = 4, O = 5 },
    C = { BLACK = {}, CLEAR = {}, UI = { TEXT_LIGHT = {} } },
    ASSET_ATLAS = {},
    FUNCS = {},
    HUD = {},
  }
  UIBox = function()
    local box = { T = { x = 0, y = 0, w = 1, h = 1 } }
    function box:remove() self.REMOVED = true end
    function box:hard_set_T(x, y, w, h) self.T = { x = x, y = y, w = w, h = h } end
    boxes[#boxes + 1] = box
    return box
  end
  create_toggle = function(args) created[#created + 1] = args; return {} end
  create_option_cycle = function(args) created[#created + 1] = args; return {} end
  SMODS = { Atlas = function() end }
  MQOL = { settings = dofile("src/settings.lua") }
  MQOL.settings._save = function() end
  MQOL.settings.init({})
  MQOL.i18n = dofile("src/i18n.lua")
  local gear = dofile("src/gear.lua")
  gear.init({ config = {} })
  return gear
end

local function live_boxes()
  local n = 0
  for _, box in ipairs(boxes) do
    if not box.REMOVED then n = n + 1 end
  end
  return n
end

local tests = {}

function tests.gear_appears_during_a_run()
  local gear = setup()
  gear.refresh()
  assert(live_boxes() == 1)
end

function tests.gear_returns_after_a_run_restart_removes_it()
  local gear = setup()
  gear.refresh()
  -- Game:delete_run removes stage objects, and the stage stays RUN through a restart.
  boxes[1]:remove()
  gear.refresh()
  assert(live_boxes() == 1, "gear did not come back")
end

function tests.gear_waits_for_the_new_run_to_be_set_up()
  -- delete_run and start_run are separate events with frames between them. A box made in that
  -- gap exists but is never drawn.
  local gear = setup()
  gear.refresh()
  boxes[1]:remove()
  G.HUD = nil
  gear.refresh()
  assert(live_boxes() == 0, "created during the restart gap")
  G.HUD = {}
  gear.refresh()
  assert(live_boxes() == 1, "should come back once the run is set up")
end

function tests.no_gear_before_the_first_hud()
  local gear = setup()
  G.HUD = nil
  gear.refresh()
  assert(live_boxes() == 0)
end

function tests.open_menu_returns_after_a_run_restart()
  local gear = setup()
  gear.refresh()
  G.FUNCS.mqol_gear()
  gear.refresh()
  assert(live_boxes() == 2)
  for _, box in ipairs(boxes) do box:remove() end
  gear.refresh()
  assert(live_boxes() == 2, "gear and menu should both return")
end

function tests.gear_goes_away_outside_a_run()
  local gear = setup()
  gear.refresh()
  G.STAGE = G.STAGES.MAIN_MENU
  gear.refresh()
  assert(live_boxes() == 0)
end

function tests.menu_toggles()
  local gear = setup()
  gear.refresh()
  G.FUNCS.mqol_gear()
  gear.refresh()
  assert(live_boxes() == 2)
  G.FUNCS.mqol_gear()
  gear.refresh()
  assert(live_boxes() == 1)
end

function tests.controls_stay_clickable_on_wide_windows()
  -- The cursor check gives up more than 2 units left of the room.
  local gear = setup(5.05)
  gear.refresh()
  G.FUNCS.mqol_gear()
  gear.refresh()
  assert(boxes[1].T.x >= -1.5, "gear x " .. boxes[1].T.x)
  assert(boxes[2].T.x >= -1.5, "menu x " .. boxes[2].T.x)
end

function tests.normal_window_keeps_the_corner_position()
  local gear = setup(1.0)
  gear.refresh()
  assert(math.abs(boxes[1].T.x - (0.35 - 1.0)) < 1e-9)
end

function tests.mode_callback_sets_the_mode()
  local gear = setup()
  gear.refresh()
  G.FUNCS.mqol_mode({ to_key = 2 })
  assert(MQOL.settings.mode() == "money")
  G.FUNCS.mqol_mode({ to_key = 1 })
  assert(MQOL.settings.mode() == "win")
  G.FUNCS.mqol_mode({ to_key = 3 })
  assert(MQOL.settings.mode() == "classic")
end

local function labels()
  local out = {}
  for _, args in ipairs(created) do out[#out + 1] = tostring(args.label) end
  return table.concat(out, "|")
end

function tests.language_callback_sets_the_language()
  local gear = setup()
  gear.refresh()
  G.FUNCS.mqol_language({ to_key = 2 })
  assert(MQOL.settings.language() == "es")
  G.FUNCS.mqol_language({ to_key = 3 })
  assert(MQOL.settings.language() == "en")
  G.FUNCS.mqol_language({ to_key = 1 })
  assert(MQOL.settings.language() == "auto")
  G.FUNCS.mqol_language({ to_key = 9 })
  assert(MQOL.settings.language() == "auto", "unknown option must be ignored")
  G.FUNCS.mqol_language(nil)
end

function tests.menu_has_a_language_selector()
  local gear = setup()
  MQOL.settings.set_language("en")
  gear.refresh()
  G.FUNCS.mqol_gear()
  gear.refresh()
  local selector
  for _, args in ipairs(created) do if args.label == "Language" then selector = args end end
  assert(selector, "no language selector: " .. labels())
  assert(selector.options[1] == "Auto" and selector.options[2] == "Español" and selector.options[3] == "English")
  assert(selector.current_option == 2 or selector.current_option == 3, "current option should match the setting")
  assert(selector.opt_callback == "mqol_language")
end

function tests.menu_labels_follow_the_language()
  local gear = setup()
  MQOL.settings.set_language("en")
  gear.refresh()
  G.FUNCS.mqol_gear()
  gear.refresh()
  assert(labels():find("Blind Planner", 1, true), labels())
  created = {}
  MQOL.settings.set_language("es")
  gear.refresh()
  assert(labels():find("Planificador Ciegas", 1, true), labels())
  assert(labels():find("Idioma", 1, true), labels())
end

function tests.changing_the_language_rebuilds_the_open_menu()
  local gear = setup()
  MQOL.settings.set_language("en")
  gear.refresh()
  G.FUNCS.mqol_gear()
  gear.refresh()
  assert(live_boxes() == 2)
  local before = #boxes
  MQOL.settings.set_language("es")
  gear.refresh()
  assert(#boxes == before + 1 and live_boxes() == 2, "the menu should be rebuilt once, and the old one removed")
  gear.refresh()
  assert(#boxes == before + 1, "no rebuilding when nothing changed")
end

local failed, names = 0, {}
for name in pairs(tests) do names[#names + 1] = name end
table.sort(names)
for _, name in ipairs(names) do
  local ok, err = pcall(tests[name])
  if not ok then failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
assert(failed == 0, failed .. " failed")
print("test_gear: ok (" .. #names .. ")")
