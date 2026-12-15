local cam = workspace.CurrentCamera
local n = 0
for _, d in ipairs(workspace:GetDescendants()) do
    if d:IsA("Humanoid") and d.Parent:IsA("Model") then
        local m = d.Parent
        local ok, dist = pcall(function() return math.floor((m:GetPivot().Position - cam.CFrame.Position).Magnitude) end)
        if ok and dist < 150 then
            n += 1
            print("HUMANOID:", m.Name, "|", m:GetFullName(), "| dist:", dist, "| hp:", d.Health)
        end
    end
end
print("may Humanoid sa loob ng 150 studs:", n)
