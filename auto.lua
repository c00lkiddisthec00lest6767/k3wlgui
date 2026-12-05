--[[
	auto.lua — detects which game you're in (no GUI, detection only).

	Uses the experience's real name from Roblox (MarketplaceService), so it
	doesn't depend on hard-coded place IDs that can change.
	Result is printed to the Output and returned as a string:
	"99 Nights", "Jailbreak", "Fling Things and People", "Blade Ball",
	"MM2", or "Unknown".
]]

local MarketplaceService = game:GetService("MarketplaceService")

-- Keywords to look for in the game's name (lowercase). First match wins.
local GAMES = {
	{ name = "99 Nights",               keywords = { "99 nights" } },
	{ name = "Jailbreak",               keywords = { "jailbreak" } },
	{ name = "Fling Things and People", keywords = { "fling things and people" } },
	{ name = "Blade Ball",              keywords = { "blade ball" } },
	{ name = "MM2",                     keywords = { "murder mystery 2", "mm2" } },
}

local function getGameName()
	local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, game.PlaceId)
	if ok and type(info) == "table" and type(info.Name) == "string" then
		return info.Name
	end
	return nil
end

local function detectGame()
	local rawName = getGameName()
	if not rawName then
		return "Unknown", nil
	end
	-- Strip emojis/brackets like "[UPDATE] 🔥" so the match is clean.
	local cleaned = rawName:lower():gsub("[^%w%s]", " "):gsub("%s+", " ")
	for _, entry in ipairs(GAMES) do
		for _, keyword in ipairs(entry.keywords) do
			if cleaned:find(keyword, 1, true) then
				return entry.name, rawName
			end
		end
	end
	return "Unknown", rawName
end

local detected, rawName = detectGame()
print(("[auto] Detected: %s  (game name: %s, PlaceId: %d)"):format(
	detected, rawName or "couldn't load", game.PlaceId))

return detected
