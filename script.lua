local LP = game:GetService("Players").LocalPlayer
local places = {LP:FindFirstChild("PlayerGui"), LP:FindFirstChild("PlayerScripts"), LP:FindFirstChild("Backpack"),
    LP.Character, game:GetService("ReplicatedStorage"), game:GetService("ReplicatedFirst")}
local words = {"camera", "aim", "recoil", "weapon", "gun", "firstperson", "fpp", "viewmodel"}
local found = 0
for _, root in ipairs(places) do
    if root then
        for _, d in ipairs(root:GetDescendants()) do
            if d:IsA("LocalScript") or d:IsA("ModuleScript") then
                local n = d.Name:lower()
                for _, w in ipairs(words) do
                    if n:find(w, 1, true) then
                        found += 1
                        print(d.ClassName, "|", d:GetFullName())
                        break
                    end
                end
            end
        end
    end
end
print("kabuuan:", found)
