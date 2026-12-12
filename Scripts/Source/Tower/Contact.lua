local Actor = require("Engine").Actor
local Contact = {}

function Contact.IsTouchPage(page)
    return page and (page.trigger == "touch" or page.trigger == "contact")
end

function Contact.IsJumping(actor)
    local route = actor.route or actor.patrol
    return route and route.from and route.groundTranslation ~= nil
end

-- XP trigger 1 belongs to player movement; trigger 2 can also start on the event's move.
function Contact.AcceptsOwnMovement(actor)
    return not actor.page or actor.page.trigger ~= "touch"
end

function Contact.HasArrivalEvent(actor)
    if not actor.profile then return Actor.HasBlueprintEvent(actor, "onOverlap") end
    return Contact.IsTouchPage(actor.page) and not Contact.IsJumping(actor)
        and Actor.HasBlueprintEvent(actor, "onPage" .. actor.pageIndex)
end

function Contact.TerrainPassable(map, pos, overlaps)
    -- Game_Map.passable? checks tile events before the three terrain layers.
    for _, actor in ipairs(overlaps or map:getOverlapsAt(pos.x, pos.y, map:getPlayer())) do
        if actor.page and actor.page.terrainPassable ~= nil and actor:getMapCell() == pos then
            return actor.page.terrainPassable
        end
    end
    local tilemap = map:getTilemap()
    local layers = tilemap:getLayerNameList()
    for i = #layers, 1, -1 do
        local layer = tilemap:getLayer(layers[i])
        if layer:getVisible() and layer:hasContent(pos) then
            for direction = 0, 3 do
                if layer:isDirectionPassable(pos, direction) then return true end
            end
            return false
        end
    end
    return true
end

return Contact
