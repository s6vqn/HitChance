-- ==== export ====

local genv = (type(getgenv) == "function" and getgenv()) or _G
genv.DZ_METHODS = {
    config = CONFIG,
    unload = unload,
    team = TEAM,
    resolve_team = resolve_team,
    dump_team = dump_team,
    toggle_menu = function()
        if ui_window then ui_window:SetVisible(not ui_window.Toggle) end
    end,
}

print("[DZ] DZ METHODS loaded - Insert = hide/show menu (change in MISC > Keybinds)")
pcall(resolve_team)

]====]

start()
